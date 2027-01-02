package com.timeeternal.memora.services.ai

import com.timeeternal.memora.model.ByokConfig
import com.timeeternal.memora.model.ExtractedFields
import com.timeeternal.memora.services.network.ApiTimeoutProfile
import com.timeeternal.memora.services.network.HttpClient
import com.timeeternal.memora.services.network.MemoraEndpoints
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

@Serializable
private data class ByokChatMessage(val role: String, val content: String)

@Serializable
private data class ByokChatBody(val model: String, val messages: List<ByokChatMessage>)

@Serializable
private data class FreeExtractBody(val ocrText: String, val userNote: String)

@Serializable
data class RecentMemoryHintPayload(
    val memoryId: String,
    val title: String,
    val category: String,
    val locationName: String? = null
)

@Serializable
private data class MotivationEnrichBody(
    val voiceText: String,
    val ocrText: String,
    val hasLocalPhoto: Boolean,
    val currentDistrict: String,
    val recentMemories: List<RecentMemoryHintPayload>
)

@Serializable
data class MotivationEnrichResponse(
    val title: String = "",
    val motivationTag: String = "",
    val motivationSummary: String = "",
    val entityName: String? = null,
    val category: String = "other",
    val matchedRecentMemoryId: String? = null,
    val merchantOrPlace: String? = null,
    val suggestedRemindHint: String? = null,
    val implicitTags: List<String> = emptyList(),
    val coverImageUrl: String? = null,
    val coverImageSource: String = "",
    val entitySnippet: String? = null,
    val model: String = ""
)

@Serializable
data class PoiCandidateItem(
    val name: String = "",
    val category: String = "",
    val distanceMeters: Int = 0,
    val score: Double = 0.0
)

@Serializable
data class ResolvedPoiResponse(
    val poiName: String = "",
    val poiCategory: String = "",
    val businessDistrict: String = "",
    val streetAddress: String = "",
    val isLandmark: Boolean = false,
    val nearbyCandidates: List<PoiCandidateItem> = emptyList(),
    val source: String = ""
)

@Serializable
data class RouteMemorySummaryPayload(
    val memoryId: String,
    val title: String,
    val userNote: String? = null,
    val category: String? = null,
    val locationName: String? = null,
    val capturedAt: String? = null,
    val urgencyBadge: String? = null
)

@Serializable
private data class RouteVoiceIntentBody(
    val voiceText: String,
    val memories: List<RouteMemorySummaryPayload>
)

@Serializable
data class RouteVoiceIntentResponse(
    val intent: String = "save",
    val confidence: Double = 0.0,
    val reason: String = "",
    val matchedMemoryIds: List<String> = emptyList(),
    val directAnswer: String? = null,
    val model: String = ""
)

@Serializable
private data class ResolvePoiBody(
    val latitude: Double,
    val longitude: Double,
    val rawAddress: String,
    val rawDistrict: String
)

@Serializable
private data class PhotoVisionBody(
    val imageBase64: String,
    val mimeType: String,
    val ocrText: String,
    val userNote: String,
    val locationName: String,
    val photoTakenLabel: String
)

@Serializable
data class PhotoVisionResponse(
    val title: String = "",
    val motivationTag: String = "",
    val motivationSummary: String = "",
    val sceneDesc: String = "",
    val category: String = "other",
    val merchantOrPlace: String? = null,
    val suggestedRemindHint: String? = null,
    val implicitTags: List<String> = emptyList(),
    val model: String = ""
)

private val SENSITIVE_PATTERNS = listOf(
    Regex("公民身份号码|居民身份证"),
    Regex("\\b\\d{17}[\\dXx]\\b"),
    Regex("银行卡号|CVV|安全码|付款码"),
    Regex("验证码[:：\\s]*\\d{4,6}")
)

private const val BYOK_SYSTEM_PROMPT =
    "你是拾忆 Memora 的结构化信息提取助手。仅根据 OCR 原文和用户备注输出合法 JSON，不编造无依据事实，不混淆原价/实付及拍摄日/有效期/预约日。字段: title, category, expiryDate, expiryYearConfirmed, bookingDeadline, actionConditions, merchantOrPlace, phoneNumber, pickupOrVoucherCode, amountPaid, implicitTags, suggestedRemindHint。"

/**
 * BYOK client-side direct AI enhancement + memora-server multimodal/semantic endpoints.
 * 1:1 parity with HarmonyOS ByokAiService.ets.
 */
class ByokAiService private constructor() {
    companion object {
        val instance: ByokAiService by lazy { ByokAiService() }
        private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

        fun isLikelySensitive(text: String): Boolean =
            SENSITIVE_PATTERNS.any { it.containsMatchIn(text) }

        private fun assertNotSensitive(ocrText: String, userNote: String) {
            if (isLikelySensitive(ocrText) || isLikelySensitive(userNote)) {
                throw IllegalStateException("SENSITIVE_CONTENT_BLOCKED_FROM_CLOUD")
            }
        }
    }

    suspend fun enhanceDirectlyWithUserKey(
        config: ByokConfig,
        apiKey: String,
        ocrText: String,
        userNote: String
    ): ExtractedFields {
        val normalized = HttpClient.normalizeBaseUrl(config.baseUrl)
        if (!normalized.startsWith("https://")) throw IllegalArgumentException("BYOK_HTTPS_REQUIRED")
        assertNotSensitive(ocrText, userNote)

        val body = ByokChatBody(
            model = config.model,
            messages = listOf(
                ByokChatMessage("system", BYOK_SYSTEM_PROMPT),
                ByokChatMessage("user", "用户备注: ${userNote.ifEmpty { "(无)" }}\n\nOCR 原文:\n\"\"\"\n$ocrText\n\"\"\"")
            )
        )
        val rawResp = HttpClient.requestText(
            url = "$normalized${MemoraEndpoints.CHAT_COMPLETIONS}",
            method = "POST",
            accessToken = apiKey,
            extraHeaders = mapOf("X-Title" to "Memora Android"),
            bodyJson = json.encodeToString(body),
            errorPrefix = "BYOK_UPSTREAM_ERROR",
            timeoutProfile = ApiTimeoutProfile.BYOK_COMPLETION
        )
        val payload = json.parseToJsonElement(rawResp).jsonObject
        val choices = payload["choices"]?.jsonArray ?: throw IllegalStateException("BYOK_INVALID_RESPONSE")
        if (choices.isEmpty()) throw IllegalStateException("BYOK_INVALID_RESPONSE")
        val content = choices[0].jsonObject["message"]?.jsonObject?.get("content")?.jsonPrimitive?.content ?: "{}"
        val start = content.indexOf('{')
        val end = content.lastIndexOf('}')
        if (start < 0 || end <= start) throw IllegalStateException("BYOK_INVALID_JSON")
        val parsed = json.decodeFromString<ExtractedFields>(content.substring(start, end + 1))
        return parsed.copy(modelSource = "byok:${config.model}")
    }

    suspend fun enhanceViaPrototypeFreeChannel(
        serverBaseUrl: String,
        accessToken: String,
        ocrText: String,
        userNote: String
    ): ExtractedFields {
        assertNotSensitive(ocrText, userNote)
        val raw = HttpClient.requestText(
            url = "${HttpClient.normalizeBaseUrl(serverBaseUrl)}${MemoraEndpoints.AI_FREE_EXTRACT}",
            method = "POST",
            accessToken = accessToken.takeIf { it.isNotEmpty() },
            bodyJson = json.encodeToString(FreeExtractBody(ocrText, userNote)),
            errorPrefix = "FREE_CHANNEL_FAILED",
            timeoutProfile = ApiTimeoutProfile.STANDARD
        )
        val fieldsEl = json.parseToJsonElement(raw).jsonObject["fields"]
            ?: throw IllegalStateException("FREE_CHANNEL_INVALID_JSON")
        return json.decodeFromString(fieldsEl.toString())
    }

    suspend fun enrichMotivationViaServer(
        serverBaseUrl: String,
        accessToken: String,
        voiceText: String,
        ocrText: String,
        hasLocalPhoto: Boolean,
        currentDistrict: String,
        recentMemories: List<RecentMemoryHintPayload>
    ): MotivationEnrichResponse {
        assertNotSensitive(ocrText, voiceText)
        val body = MotivationEnrichBody(voiceText, ocrText, hasLocalPhoto, currentDistrict, recentMemories)
        val raw = HttpClient.requestText(
            url = "${HttpClient.normalizeBaseUrl(serverBaseUrl)}${MemoraEndpoints.AI_ENRICH_MOTIVATION}",
            method = "POST",
            accessToken = accessToken.takeIf { it.isNotEmpty() },
            bodyJson = json.encodeToString(body),
            errorPrefix = "MOTIVATION_ENRICH_FAILED",
            timeoutProfile = ApiTimeoutProfile.AI_ENRICH
        )
        return json.decodeFromString(raw)
    }

    suspend fun resolveScenicPoiViaServer(
        serverBaseUrl: String,
        latitude: Double,
        longitude: Double,
        rawAddress: String,
        rawDistrict: String
    ): ResolvedPoiResponse {
        val raw = HttpClient.requestText(
            url = "${HttpClient.normalizeBaseUrl(serverBaseUrl)}${MemoraEndpoints.GEO_RESOLVE_POI}",
            method = "POST",
            bodyJson = json.encodeToString(ResolvePoiBody(latitude, longitude, rawAddress, rawDistrict)),
            errorPrefix = "RESOLVE_POI_FAILED",
            timeoutProfile = ApiTimeoutProfile.FAST_REALTIME
        )
        return json.decodeFromString(raw)
    }

    suspend fun routeVoiceIntentViaServer(
        serverBaseUrl: String,
        voiceText: String,
        memories: List<RouteMemorySummaryPayload>
    ): RouteVoiceIntentResponse {
        val raw = HttpClient.requestText(
            url = "${HttpClient.normalizeBaseUrl(serverBaseUrl)}${MemoraEndpoints.AI_ROUTE_INTENT}",
            method = "POST",
            bodyJson = json.encodeToString(RouteVoiceIntentBody(voiceText, memories)),
            errorPrefix = "ROUTE_INTENT_FAILED",
            timeoutProfile = ApiTimeoutProfile.FAST_REALTIME
        )
        return json.decodeFromString(raw)
    }

    suspend fun analyzePhotoVisionViaServer(
        serverBaseUrl: String,
        imageBase64: String,
        ocrText: String,
        userNote: String,
        locationName: String,
        photoTakenLabel: String
    ): PhotoVisionResponse {
        assertNotSensitive(ocrText, userNote)
        val raw = HttpClient.requestText(
            url = "${HttpClient.normalizeBaseUrl(serverBaseUrl)}${MemoraEndpoints.AI_ANALYZE_PHOTO}",
            method = "POST",
            bodyJson = json.encodeToString(PhotoVisionBody(imageBase64, "image/jpeg", ocrText, userNote, locationName, photoTakenLabel)),
            errorPrefix = "PHOTO_VISION_FAILED",
            timeoutProfile = ApiTimeoutProfile.PHOTO_VISION
        )
        return json.decodeFromString(raw)
    }
}
