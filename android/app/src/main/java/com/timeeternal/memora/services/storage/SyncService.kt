package com.timeeternal.memora.services.storage

import com.timeeternal.memora.config.AppConfig
import com.timeeternal.memora.model.ContextRecommendation
import com.timeeternal.memora.model.ExtractedFields
import com.timeeternal.memora.model.LocationContext
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.model.MemoryLink
import com.timeeternal.memora.model.MemoryPrivacyConst
import com.timeeternal.memora.model.SpaceItem
import com.timeeternal.memora.services.network.BoundedSingleFlightCache
import com.timeeternal.memora.services.network.HttpClient
import com.timeeternal.memora.services.network.MemoraEndpoints
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File
import kotlin.math.roundToLong

@Serializable
private data class CreateSpaceBody(val name: String, val spaceType: String)

@Serializable
private data class JoinSpaceBody(val inviteCode: String)

@Serializable
private data class LinkMemoriesBody(
    val spaceId: String,
    val fromMemoryId: String,
    val toMemoryId: String,
    val relationType: String
)

@Serializable
private data class ContextRecBody(
    val latitude: Double? = null,
    val longitude: Double? = null,
    val businessDistrict: String? = null,
    val limit: Int = 3
)

@Serializable
private data class UpsertMemoryBody(
    val memoryId: String,
    val spaceId: String,
    val threadId: String? = null,
    val lifecycle: String,
    val expireArchiveAt: String? = null,
    val title: String,
    val userNote: String,
    val attachedUrl: String? = null,
    val location: LocationContext? = null,
    val aiFields: ExtractedFields? = null,
    val userFields: ExtractedFields? = null
)

@Serializable
private data class PresignUploadBody(
    val spaceId: String,
    val mimeType: String,
    val byteSize: Long,
    val sha256: String,
    val kind: String = "original"
)

@Serializable
private data class RegisterAssetBody(
    val memoryId: String,
    val spaceId: String,
    val sha256: String,
    val s3OriginalKey: String,
    val mimeType: String,
    val byteSize: Long,
    val ocrText: String
)

@Serializable
internal data class SpacesEnvelope(val spaces: List<SpaceItem> = emptyList())

@Serializable
internal data class SpaceEnvelope(val space: SpaceItem? = null)

@Serializable
internal data class LinkEnvelope(val link: MemoryLink? = null)

@Serializable
internal data class ContextRecommendationDto(
    val memoryId: String? = null,
    val triggerType: String? = null,
    val pushTitle: String? = null,
    val pushBody: String? = null,
    val title: String? = null
)

@Serializable
internal data class ContextRecommendationsEnvelope(
    val recommendations: List<ContextRecommendationDto> = emptyList()
)

@Serializable
internal data class PresignUploadSlot(
    val objectKey: String = "",
    val uploadUrl: String = ""
) {
    val isValid: Boolean get() = objectKey.isNotEmpty() && uploadUrl.isNotEmpty()
}

private const val SPACES_CACHE_TTL_MS = 30_000L
private const val RECOMMENDATIONS_CACHE_TTL_MS = 45_000L
private const val PRESIGN_UPLOAD_CACHE_TTL_MS = 240_000L

class SyncService private constructor(private val serverBaseUrl: String) {
    companion object {
        val instance: SyncService by lazy { SyncService(HttpClient.normalizeBaseUrl(AppConfig.SERVER_BASE_URL)) }
        private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

        internal fun decodeSpaces(raw: String): List<SpaceItem> =
            json.decodeFromString<SpacesEnvelope>(raw).spaces

        internal fun decodeSingleSpace(raw: String, errorCode: String): SpaceItem =
            json.decodeFromString<SpaceEnvelope>(raw).space ?: throw IllegalStateException(errorCode)

        internal fun decodeLink(raw: String, errorCode: String): MemoryLink =
            json.decodeFromString<LinkEnvelope>(raw).link ?: throw IllegalStateException(errorCode)

        internal fun decodeRecommendations(raw: String): List<ContextRecommendation> {
            val dtos = json.decodeFromString<ContextRecommendationsEnvelope>(raw).recommendations
            if (dtos.isEmpty()) return emptyList()
            return dtos.mapIndexed { index, dto ->
                val memId = dto.memoryId?.takeIf { it.isNotEmpty() } ?: "$index"
                val pushTitle = dto.pushTitle?.takeIf { it.isNotEmpty() } ?: "为你想起"
                val cardTitle = dto.title.orEmpty()
                ContextRecommendation(
                    id = "cloud_$memId",
                    triggerType = if (dto.triggerType == "geofence") "geofence" else "deadline",
                    bannerLabel = "$pushTitle · $cardTitle",
                    pushTitle = pushTitle,
                    pushBody = dto.pushBody.orEmpty(),
                    targetMemoryId = memId,
                    matchedCount = dtos.size
                )
            }
        }

        internal fun decodePresignSlot(raw: String): PresignUploadSlot? =
            runCatching { json.decodeFromString<PresignUploadSlot>(raw) }
                .getOrNull()
                ?.takeIf { it.isValid }

        internal fun buildRecommendationCacheKey(
            accessToken: String,
            latitude: Double?,
            longitude: Double?,
            businessDistrict: String?
        ): String {
            // Quantize coordinates to ~110m (3 decimal places) so slight GPS jitter hits cache
            val latGrid = latitude?.let { (it * 1000.0).roundToLong() } ?: -1L
            val lngGrid = longitude?.let { (it * 1000.0).roundToLong() } ?: -1L
            val tokenHash = accessToken.hashCode()
            return "$tokenHash|$latGrid|$lngGrid|${businessDistrict.orEmpty().trim()}"
        }
    }

    private val spacesCache = BoundedSingleFlightCache<Int, List<SpaceItem>>(
        maxEntries = 8,
        defaultTtlMs = SPACES_CACHE_TTL_MS
    )
    private val recommendationsCache = BoundedSingleFlightCache<String, List<ContextRecommendation>>(
        maxEntries = 32,
        defaultTtlMs = RECOMMENDATIONS_CACHE_TTL_MS
    )
    private val presignUploadCache = BoundedSingleFlightCache<String, PresignUploadSlot>(
        maxEntries = 64,
        defaultTtlMs = PRESIGN_UPLOAD_CACHE_TTL_MS
    )

    suspend fun invalidateAllCaches() {
        spacesCache.clear()
        recommendationsCache.clear()
        presignUploadCache.clear()
    }

    suspend fun listSpaces(accessToken: String): List<SpaceItem> {
        if (!AppConfig.isServerConfigured()) return emptyList()
        return spacesCache.getOrFetch(accessToken.hashCode()) {
            val raw = HttpClient.requestText(
                url = "$serverBaseUrl${MemoraEndpoints.SPACES}",
                method = "GET",
                accessToken = accessToken,
                errorPrefix = "LIST_SPACES_FAILED"
            )
            decodeSpaces(raw)
        }
    }

    suspend fun createSpace(accessToken: String, name: String, spaceType: String): SpaceItem {
        val raw = HttpClient.requestText(
            url = "$serverBaseUrl${MemoraEndpoints.SPACES}",
            method = "POST",
            accessToken = accessToken,
            bodyJson = json.encodeToString(CreateSpaceBody(name, spaceType)),
            expectedStatus = 201,
            errorPrefix = "CREATE_SPACE_FAILED"
        )
        val created = decodeSingleSpace(raw, "CREATE_SPACE_INVALID_RESPONSE")
        spacesCache.invalidate(accessToken.hashCode())
        return created
    }

    suspend fun joinSharedSpace(accessToken: String, inviteCode: String): SpaceItem {
        val raw = HttpClient.requestText(
            url = "$serverBaseUrl${MemoraEndpoints.SPACES_JOIN}",
            method = "POST",
            accessToken = accessToken,
            bodyJson = json.encodeToString(JoinSpaceBody(inviteCode)),
            errorPrefix = "JOIN_SPACE_FAILED"
        )
        val joined = decodeSingleSpace(raw, "JOIN_SPACE_INVALID_RESPONSE")
        spacesCache.invalidate(accessToken.hashCode())
        return joined
    }

    suspend fun linkMemories(
        accessToken: String,
        spaceId: String,
        fromId: String,
        toId: String,
        relationType: String
    ): MemoryLink {
        val raw = HttpClient.requestText(
            url = "$serverBaseUrl${MemoraEndpoints.LINKS}",
            method = "POST",
            accessToken = accessToken,
            bodyJson = json.encodeToString(LinkMemoriesBody(spaceId, fromId, toId, relationType)),
            expectedStatus = 201,
            errorPrefix = "LINK_MEMORIES_FAILED"
        )
        return decodeLink(raw, "LINK_MEMORIES_INVALID_RESPONSE")
    }

    suspend fun fetchCloudContextRecommendations(
        accessToken: String,
        latitude: Double? = null,
        longitude: Double? = null,
        businessDistrict: String? = null
    ): List<ContextRecommendation> = runCatching {
        if (!AppConfig.isServerConfigured()) return@runCatching emptyList()
        val cacheKey = buildRecommendationCacheKey(accessToken, latitude, longitude, businessDistrict)
        recommendationsCache.getOrFetch(cacheKey) {
            val raw = HttpClient.requestText(
                url = "$serverBaseUrl${MemoraEndpoints.RECOMMENDATIONS_CONTEXT}",
                method = "POST",
                accessToken = accessToken,
                bodyJson = json.encodeToString(ContextRecBody(latitude, longitude, businessDistrict, 3)),
                errorPrefix = "FETCH_CONTEXT_RECOMMENDATIONS_FAILED"
            )
            decodeRecommendations(raw)
        }
    }.getOrDefault(emptyList())

    suspend fun syncMemoryAndImageToAws(
        accessToken: String,
        cloudSpaceId: String,
        card: MemoryCard,
        localFile: File?
    ) {
        if (card.privacy == MemoryPrivacyConst.LOCAL_ONLY || !AppConfig.isServerConfigured()) return
        HttpClient.requestText(
            url = "$serverBaseUrl${MemoraEndpoints.MEMORIES}",
            method = "POST",
            accessToken = accessToken,
            bodyJson = json.encodeToString(
                UpsertMemoryBody(
                    memoryId = card.memoryId,
                    spaceId = cloudSpaceId,
                    threadId = card.threadId,
                    lifecycle = card.lifecycle,
                    expireArchiveAt = card.expireArchiveAt,
                    title = card.title,
                    userNote = card.userNote,
                    attachedUrl = card.attachedUrl,
                    location = card.location,
                    aiFields = card.aiFields,
                    userFields = card.userFields
                )
            ),
            errorPrefix = "UPSERT_MEMORY_FAILED"
        )
        if (localFile != null && localFile.exists() && localFile.length() > 0) {
            val byteSize = localFile.length()
            val assetDigestKey = "mem_${card.memoryId}"
            val presignCacheKey = "$cloudSpaceId|$assetDigestKey|$byteSize"
            val presign = runCatching {
                presignUploadCache.getOrFetch(presignCacheKey) {
                    val raw = HttpClient.requestText(
                        url = "$serverBaseUrl${MemoraEndpoints.ASSETS_PRESIGN_UPLOAD}",
                        method = "POST",
                        accessToken = accessToken,
                        bodyJson = json.encodeToString(
                            PresignUploadBody(cloudSpaceId, "image/jpeg", byteSize, assetDigestKey)
                        ),
                        errorPrefix = "PRESIGN_UPLOAD_FAILED"
                    )
                    decodePresignSlot(raw) ?: throw IllegalStateException("PRESIGN_UPLOAD_INVALID_RESPONSE")
                }
            }.getOrNull()

            if (presign != null && HttpClient.uploadFileToPresignedUrl(localFile, presign.uploadUrl, "image/jpeg")) {
                HttpClient.requestText(
                    url = "$serverBaseUrl${MemoraEndpoints.ASSETS}",
                    method = "POST",
                    accessToken = accessToken,
                    bodyJson = json.encodeToString(
                        RegisterAssetBody(
                            memoryId = card.memoryId,
                            spaceId = cloudSpaceId,
                            sha256 = assetDigestKey,
                            s3OriginalKey = presign.objectKey,
                            mimeType = "image/jpeg",
                            byteSize = byteSize,
                            ocrText = card.ocrText
                        )
                    ),
                    errorPrefix = "REGISTER_ASSET_FAILED"
                )
                // Consume single-use presigned PUT URL once successfully uploaded
                presignUploadCache.invalidate(presignCacheKey)
            }
        }
    }
}
