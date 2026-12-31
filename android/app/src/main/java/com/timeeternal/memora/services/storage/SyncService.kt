package com.timeeternal.memora.services.storage

import com.timeeternal.memora.config.AppConfig
import com.timeeternal.memora.model.ContextRecommendation
import com.timeeternal.memora.model.ExtractedFields
import com.timeeternal.memora.model.LocationContext
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.model.MemoryLink
import com.timeeternal.memora.model.SpaceItem
import com.timeeternal.memora.services.network.HttpClient
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.File

@Serializable
private data class CreateSpaceBody(val name: String, val spaceType: String)

@Serializable
private data class JoinSpaceBody(val inviteCode: String)

@Serializable
private data class LinkMemoriesBody(val spaceId: String, val fromMemoryId: String, val toMemoryId: String, val relationType: String)

@Serializable
private data class ContextRecBody(val latitude: Double? = null, val longitude: Double? = null, val businessDistrict: String? = null, val limit: Int = 3)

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
private data class PresignUploadBody(val spaceId: String, val mimeType: String, val byteSize: Long, val sha256: String, val kind: String = "original")

@Serializable
private data class RegisterAssetBody(
    val memoryId: String, val spaceId: String, val sha256: String,
    val s3OriginalKey: String, val mimeType: String, val byteSize: Long, val ocrText: String
)

class SyncService private constructor(private val serverBaseUrl: String) {
    companion object {
        val instance: SyncService by lazy { SyncService(HttpClient.normalizeBaseUrl(AppConfig.SERVER_BASE_URL)) }
        private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    }

    suspend fun listSpaces(accessToken: String): List<SpaceItem> {
        if (!AppConfig.isServerConfigured()) return emptyList()
        val raw = HttpClient.requestText("$serverBaseUrl/v1/spaces", "GET", accessToken, errorPrefix = "LIST_SPACES_FAILED")
        val arr = json.parseToJsonElement(raw).jsonObject["spaces"]?.jsonArray ?: return emptyList()
        return arr.map { json.decodeFromString<SpaceItem>(it.toString()) }
    }

    suspend fun createSpace(accessToken: String, name: String, spaceType: String): SpaceItem {
        val raw = HttpClient.requestText(
            "$serverBaseUrl/v1/spaces", "POST", accessToken,
            bodyJson = json.encodeToString(CreateSpaceBody(name, spaceType)),
            expectedStatus = 201, errorPrefix = "CREATE_SPACE_FAILED"
        )
        val sp = json.parseToJsonElement(raw).jsonObject["space"] ?: throw IllegalStateException("CREATE_SPACE_INVALID_RESPONSE")
        return json.decodeFromString(sp.toString())
    }

    suspend fun joinSharedSpace(accessToken: String, inviteCode: String): SpaceItem {
        val raw = HttpClient.requestText(
            "$serverBaseUrl/v1/spaces/join", "POST", accessToken,
            bodyJson = json.encodeToString(JoinSpaceBody(inviteCode)),
            errorPrefix = "JOIN_SPACE_FAILED"
        )
        val sp = json.parseToJsonElement(raw).jsonObject["space"] ?: throw IllegalStateException("JOIN_SPACE_INVALID_RESPONSE")
        return json.decodeFromString(sp.toString())
    }

    suspend fun linkMemories(accessToken: String, spaceId: String, fromId: String, toId: String, relationType: String): MemoryLink {
        val raw = HttpClient.requestText(
            "$serverBaseUrl/v1/links", "POST", accessToken,
            bodyJson = json.encodeToString(LinkMemoriesBody(spaceId, fromId, toId, relationType)),
            expectedStatus = 201, errorPrefix = "LINK_MEMORIES_FAILED"
        )
        val link = json.parseToJsonElement(raw).jsonObject["link"] ?: throw IllegalStateException("LINK_MEMORIES_INVALID_RESPONSE")
        return json.decodeFromString(link.toString())
    }

    suspend fun fetchCloudContextRecommendations(
        accessToken: String,
        latitude: Double? = null,
        longitude: Double? = null,
        businessDistrict: String? = null
    ): List<ContextRecommendation> = runCatching {
        if (!AppConfig.isServerConfigured()) return@runCatching emptyList()
        val raw = HttpClient.requestText(
            "$serverBaseUrl/v1/recommendations/context", "POST", accessToken,
            bodyJson = json.encodeToString(ContextRecBody(latitude, longitude, businessDistrict, 3)),
            errorPrefix = "FETCH_CONTEXT_RECOMMENDATIONS_FAILED"
        )
        val arr = json.parseToJsonElement(raw).jsonObject["recommendations"]?.jsonArray ?: return@runCatching emptyList()
        arr.mapIndexed { i, el ->
            val obj = el.jsonObject
            val memId = obj["memoryId"]?.jsonPrimitive?.content ?: "$i"
            val pushTitle = obj["pushTitle"]?.jsonPrimitive?.content ?: "为你想起"
            val title = obj["title"]?.jsonPrimitive?.content.orEmpty()
            ContextRecommendation(
                id = "cloud_$memId",
                triggerType = if (obj["triggerType"]?.jsonPrimitive?.content == "geofence") "geofence" else "deadline",
                bannerLabel = "$pushTitle · $title",
                pushTitle = pushTitle,
                pushBody = obj["pushBody"]?.jsonPrimitive?.content.orEmpty(),
                targetMemoryId = memId,
                matchedCount = arr.size
            )
        }
    }.getOrDefault(emptyList())

    suspend fun syncMemoryAndImageToAws(
        accessToken: String,
        cloudSpaceId: String,
        card: MemoryCard,
        localFile: File?
    ) {
        if (card.privacy == "local_only" || !AppConfig.isServerConfigured()) return
        HttpClient.requestText(
            "$serverBaseUrl/v1/memories", "POST", accessToken,
            bodyJson = json.encodeToString(
                UpsertMemoryBody(
                    memoryId = card.memoryId, spaceId = cloudSpaceId, threadId = card.threadId,
                    lifecycle = card.lifecycle, expireArchiveAt = card.expireArchiveAt,
                    title = card.title, userNote = card.userNote, attachedUrl = card.attachedUrl,
                    location = card.location, aiFields = card.aiFields, userFields = card.userFields
                )
            ),
            errorPrefix = "UPSERT_MEMORY_FAILED"
        )
        if (localFile != null && localFile.exists() && localFile.length() > 0) {
            val presign = runCatching {
                val raw = HttpClient.requestText(
                    "$serverBaseUrl/v1/assets/presign-upload", "POST", accessToken,
                    bodyJson = json.encodeToString(PresignUploadBody(cloudSpaceId, "image/jpeg", localFile.length(), "mem_${card.memoryId}")),
                    errorPrefix = "PRESIGN_UPLOAD_FAILED"
                )
                val obj = json.parseToJsonElement(raw).jsonObject
                val key = obj["objectKey"]?.jsonPrimitive?.content.orEmpty()
                val url = obj["uploadUrl"]?.jsonPrimitive?.content.orEmpty()
                if (key.isNotEmpty() && url.isNotEmpty()) key to url else null
            }.getOrNull()

            if (presign != null && HttpClient.uploadFileToPresignedUrl(localFile, presign.second, "image/jpeg")) {
                HttpClient.requestText(
                    "$serverBaseUrl/v1/assets", "POST", accessToken,
                    bodyJson = json.encodeToString(
                        RegisterAssetBody(card.memoryId, cloudSpaceId, "mem_${card.memoryId}", presign.first, "image/jpeg", localFile.length(), card.ocrText)
                    ),
                    errorPrefix = "REGISTER_ASSET_FAILED"
                )
            }
        }
    }
}
