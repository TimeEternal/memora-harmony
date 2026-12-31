package com.timeeternal.memora.utils

import com.timeeternal.memora.model.CardVisualKindConst
import com.timeeternal.memora.model.LocationContext
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.model.MemoryCategoryConst
import java.util.Locale

object MemoryFormatters {
    fun formatDistance(meters: Int?, fallback: String = ""): String {
        if (meters == null) return fallback
        return if (meters >= 1000) {
            String.format(Locale.US, "%.1fkm", meters / 1000.0)
        } else {
            "${meters}m"
        }
    }

    fun hasCardPhoto(card: MemoryCard): Boolean =
        card.localImageUri.isNotEmpty() ||
            !card.remoteImageUrl.isNullOrEmpty() ||
            card.visualKind == CardVisualKindConst.PHOTO_FOOD ||
            card.visualKind == CardVisualKindConst.PHOTO_DESK

    fun getCardBadgeTitle(card: MemoryCard): String = when {
        card.privacy == "local_only" -> "私密"
        card.visualKind == CardVisualKindConst.VOUCHER ->
            if (card.aiFields?.amountPaid != null) card.heroHeadline.take(5) else "卡券"
        card.category == MemoryCategoryConst.PICKUP -> "取件"
        card.category == MemoryCategoryConst.NOTICE -> "改期"
        card.category == MemoryCategoryConst.PARKING -> "车位"
        card.category == MemoryCategoryConst.TICKET -> "票务"
        card.category == MemoryCategoryConst.MEDICAL -> "复查"
        card.category == MemoryCategoryConst.ORDER -> "订单"
        else -> "拾忆"
    }

    fun getCardBadgeSub(card: MemoryCard): String = when {
        card.privacy == "local_only" -> "本机"
        card.visualKind == CardVisualKindConst.VOUCHER -> "餐券"
        card.category == MemoryCategoryConst.PICKUP -> {
            val code = card.aiFields?.pickupOrVoucherCode.orEmpty()
            val tail = code.split('-').lastOrNull().orEmpty()
            tail.ifEmpty { "驿站" }
        }
        card.category == MemoryCategoryConst.NOTICE -> "通知"
        card.category == MemoryCategoryConst.PARKING -> (card.aiFields?.pickupOrVoucherCode ?: "停车").take(6)
        card.category == MemoryCategoryConst.TICKET -> "入场"
        card.category == MemoryCategoryConst.MEDICAL -> "医嘱"
        card.category == MemoryCategoryConst.ORDER -> "凭证"
        else -> ""
    }

    fun getLocationSourceLabel(location: LocationContext?): String {
        if (location?.isLandmark == true) return "景点 / 地标"
        return when (location?.source) {
            "photo_exif" -> "照片自带定位"
            "device_gps" -> "拍摄时定位"
            "manual" -> "手动标注"
            else -> "智能关联"
        }
    }
}
