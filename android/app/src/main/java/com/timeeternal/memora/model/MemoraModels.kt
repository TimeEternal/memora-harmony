package com.timeeternal.memora.model

import kotlinx.serialization.Serializable

object MemoryCategoryConst {
    const val COUPON = "coupon"
    const val DINING = "dining"
    const val NOTICE = "notice"
    const val ORDER = "order"
    const val PICKUP = "pickup"
    const val PARKING = "parking"
    const val TICKET = "ticket"
    const val MEDICAL = "medical"
    const val TRAVEL = "travel"
    const val RECIPE = "recipe"
    const val REFERENCE = "reference"
    const val OTHER = "other"

    val VALID_NON_OTHER = listOf(
        COUPON, DINING, NOTICE, ORDER, PICKUP, PARKING,
        TICKET, MEDICAL, TRAVEL, RECIPE, REFERENCE
    )
}

object CardVisualKindConst {
    const val PHOTO_FOOD = "photo_food"
    const val VOUCHER = "voucher"
    const val PHOTO_DESK = "photo_desk"
    const val NOTICE_STACK = "notice_stack"
    const val PICKUP_CODE = "pickup_code"
    const val PRIVATE_ID = "private_id"
}

@Serializable
data class SpaceItem(
    val spaceId: String = "",
    val ownerId: String = "me",
    val name: String = "",
    val spaceType: String = "personal",
    val memberCount: Int = 1,
    val inviteCode: String? = null,
    val syncVersion: Long = 1L
)

@Serializable
data class LocationContext(
    val locationName: String = "",
    val businessDistrict: String = "",
    val fullAddress: String? = null,
    val latitude: Double? = null,
    val longitude: Double? = null,
    val source: String? = null,
    val isLandmark: Boolean = false,
    val nearbyLandmarkNames: List<String>? = null,
    val photoTakenAt: String? = null,
    val geofenceRadiusMeters: Int = 500,
    val geofenceEnabled: Boolean = true,
    val distanceMeters: Int? = null
)

@Serializable
data class ExtractedFields(
    val title: String? = null,
    val category: String? = null,
    val expiryDate: String? = null,
    val expiryYearConfirmed: Boolean? = null,
    val bookingDeadline: String? = null,
    val eventAt: String? = null,
    val remindAt: String? = null,
    val expireArchiveAt: String? = null,
    val actionConditions: List<String>? = null,
    val merchantOrPlace: String? = null,
    val phoneNumber: String? = null,
    val pickupOrVoucherCode: String? = null,
    val amountPaid: String? = null,
    val implicitTags: List<String>? = null,
    val speculativeVisualTags: List<String>? = null,
    val suggestedRemindHint: String? = null,
    val modelSource: String? = null
)

@Serializable
data class MemoryCard(
    val memoryId: String,
    val spaceId: String,
    val spaceName: String,
    val isSharedSpace: Boolean = false,
    val threadId: String? = null,
    val threadCount: Int = 1,
    val previousNoticeSummary: String? = null,
    val privacy: String = "cloud",
    val lifecycle: String = "active",
    val category: String = MemoryCategoryConst.OTHER,
    val visualKind: String = CardVisualKindConst.VOUCHER,
    val heroHeight: Int = 138,
    val heroBgHex: String = "#F2F4F8",
    val heroAccentHex: String = "#141414",
    val heroHeadline: String = "",
    val heroSubline: String = "",
    val title: String = "",
    val motivationTag: String? = null,
    val userNote: String = "",
    val attachedUrl: String? = null,
    val localImageUri: String = "",
    val remoteImageUrl: String? = null,
    val imageSourceLabel: String? = null,
    val ocrText: String = "",
    val urgencyBadge: String? = null,
    val location: LocationContext? = null,
    val relatedMemoryIds: List<String>? = null,
    val aiFields: ExtractedFields? = null,
    val userFields: ExtractedFields? = null,
    val primaryActionLabel: String = "去导航",
    val secondaryActionLabel: String = "标记完成",
    val syncVersion: Long = 0L,
    val createdAtMs: Long? = null,
    val eventAt: String? = null,
    val remindAt: String? = null,
    val expireArchiveAt: String? = null,
    val eventTimeRaw: String? = null,
    val capturedAt: String? = null,
    val capturedTimeLabel: String? = null,
    val updatedAtLabel: String = "刚刚"
)

@Serializable
data class MemoryLink(
    val linkId: String = "",
    val spaceId: String = "",
    val fromMemoryId: String = "",
    val toMemoryId: String = "",
    val relationType: String = "same_topic",
    val source: String = "user",
    val confirmed: Boolean = true
)

@Serializable
data class ContextRecommendation(
    val id: String,
    val triggerType: String,
    val bannerLabel: String,
    val pushTitle: String,
    val pushBody: String,
    val targetMemoryId: String,
    val matchedCount: Int = 1
)

@Serializable
data class ByokConfig(
    val baseUrl: String = "https://api-inference.modelscope.cn/v1",
    val model: String = "Qwen/Qwen3.8-Flash-Next",
    val dailyLimit: Int = 50,
    val wifiOnly: Boolean = false
)

@Serializable
data class MemoryUsageStat(
    val opens: Int = 0,
    val lastUsedMs: Long = 0L
)

@Serializable
data class MemoryPipelineState(
    val todoMask: Int = 0,
    val failedMask: Int = 0,
    val retryAfterMs: Long = 0L,
    val baseVersion: Long = 0L
)

@Serializable
data class PersistedStoreData(
    val schemaVersion: Int = 1,
    val spaces: List<SpaceItem> = emptyList(),
    val memories: List<MemoryCard> = emptyList(),
    val usageStats: Map<String, MemoryUsageStat> = emptyMap(),
    val pipelineStates: Map<String, MemoryPipelineState> = emptyMap()
)
