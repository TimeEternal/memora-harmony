package com.timeeternal.memora.utils

import androidx.compose.runtime.Immutable
import androidx.compose.ui.graphics.Color
import com.timeeternal.memora.model.CardVisualKindConst
import com.timeeternal.memora.model.LocationContext
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.model.MemoryCategoryConst
import com.timeeternal.memora.model.MemoryLifecycleConst
import com.timeeternal.memora.model.MemoryPrivacyConst
import com.timeeternal.memora.theme.MemoraThemeTokens
import com.timeeternal.memora.theme.parseHexColor
import java.util.Locale

/**
 * Sealed hero rendering strategy for memory cards across Masonry Feed, Now Radar,
 * Shared Stream, and Ranked Recall sheets.
 */
@Immutable
sealed interface CardHeroModel {
    @Immutable
    data object Photo : CardHeroModel

    @Immutable
    data class CodeVoucher(
        val eyebrow: String,
        val headline: String,
        val subline: String
    ) : CardHeroModel

    @Immutable
    data class NoticeUpdate(
        val eyebrow: String,
        val headline: String,
        val subline: String
    ) : CardHeroModel

    @Immutable
    data class PrivateVault(
        val eyebrow: String,
        val headline: String,
        val subline: String
    ) : CardHeroModel

    @Immutable
    data class EditorialSummary(
        val eyebrow: String,
        val headline: String,
        val subline: String
    ) : CardHeroModel
}

/**
 * Pre-formatted, Compose-stable UI model for a [MemoryCard].
 * Eliminates per-frame hex color parsing, string replacement, and distance formatting during scroll,
 * while pairing color indicators with explicit symbols/labels for Deuteranopia accessibility.
 */
@Immutable
data class MemoryCardPresentation(
    val cacheKey: String,
    val hero: CardHeroModel,
    val hasPhoto: Boolean,
    val clampedHeroHeightDp: Int,
    val accentColor: Color,
    val bgTopColor: Color,
    val eyebrow: String,
    val isProminentCodeHero: Boolean,
    val locationPill: String?,
    val urgencyPill: String?,
    val relationOrThreadPill: String?,
    val spacePrefixSymbol: String,
    val spaceDisplayLabel: String,
    val badgeTitle: String,
    val badgeSub: String,
    val radarUrgentTag: String,
    val radarNearbyTag: String,
    val radarUrgentContext: String,
    val radarNearbyContext: String
)

object MemoryFormatters {
    private const val MAX_CACHE_SIZE = 256
    private const val DEFAULT_NEARBY_TAG = "📍 围栏已开"

    private val presentationCache = object : LinkedHashMap<String, MemoryCardPresentation>(64, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, MemoryCardPresentation>?): Boolean =
            size > MAX_CACHE_SIZE
    }

    @Synchronized
    fun clearCache() {
        presentationCache.clear()
    }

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
        card.privacy == MemoryPrivacyConst.LOCAL_ONLY -> "私密"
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
        card.privacy == MemoryPrivacyConst.LOCAL_ONLY -> "本机"
        card.visualKind == CardVisualKindConst.VOUCHER -> "餐券"
        card.category == MemoryCategoryConst.PICKUP -> {
            val code = card.aiFields?.pickupOrVoucherCode.orEmpty()
            val tail = code.substringAfterLast('-', "")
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

    fun resolvePresentation(card: MemoryCard): MemoryCardPresentation {
        val key = buildCacheKey(card)
        synchronized(presentationCache) {
            presentationCache[key]?.let { return it }
        }
        val computed = computePresentation(key, card)
        synchronized(presentationCache) {
            presentationCache[key] = computed
        }
        return computed
    }

    private fun buildCacheKey(card: MemoryCard): String {
        val dist = card.location?.distanceMeters ?: -1
        val relCount = card.relatedMemoryIds?.size ?: 0
        return "${card.memoryId}|${card.syncVersion}|$dist|${card.urgencyBadge.orEmpty()}|$relCount|${card.threadCount}"
    }

    private fun computePresentation(cacheKey: String, card: MemoryCard): MemoryCardPresentation {
        val photo = hasCardPhoto(card)
        val isPrivate = card.privacy == MemoryPrivacyConst.LOCAL_ONLY
        val isCodeOrVoucher = card.visualKind == CardVisualKindConst.VOUCHER ||
            card.visualKind == CardVisualKindConst.PICKUP_CODE
        val eyebrow = when {
            isPrivate -> "PRIVATE"
            card.visualKind == CardVisualKindConst.VOUCHER -> "VOUCHER"
            card.visualKind == CardVisualKindConst.PICKUP_CODE -> "PICKUP"
            card.visualKind == CardVisualKindConst.NOTICE_STACK -> "UPDATE"
            else -> card.category.uppercase(Locale.ROOT)
        }
        val hero = when {
            photo -> CardHeroModel.Photo
            isPrivate -> CardHeroModel.PrivateVault(eyebrow, card.heroHeadline, card.heroSubline)
            isCodeOrVoucher -> CardHeroModel.CodeVoucher(eyebrow, card.heroHeadline, card.heroSubline)
            card.visualKind == CardVisualKindConst.NOTICE_STACK ->
                CardHeroModel.NoticeUpdate(eyebrow, card.heroHeadline, card.heroSubline)
            else -> CardHeroModel.EditorialSummary(eyebrow, card.heroHeadline, card.heroSubline)
        }

        val loc = card.location
        val formattedDist = loc?.distanceMeters?.let { formatDistance(it) }
        val locationPill = if (loc != null) {
            val shortDistrict = loc.businessDistrict.removeSuffix("商圈").ifEmpty { loc.locationName }
            if (!formattedDist.isNullOrEmpty()) "📍 $shortDistrict $formattedDist" else "📍 $shortDistrict"
        } else null

        val rawUrgency = card.urgencyBadge?.takeIf { it.isNotEmpty() }
        val urgencyPill = rawUrgency?.let { badge ->
            if (badge.startsWith("⏰") || badge.startsWith("⚡")) badge else "⏰ $badge"
        }

        val relCount = card.relatedMemoryIds?.size ?: 0
        val relationOrThreadPill = when {
            relCount > 0 -> "关联$relCount"
            card.threadCount > 1 -> "${card.threadCount}张"
            else -> null
        }

        // Pair space status color with distinct prefix symbols so Deuteranopia users never rely on dot hue alone
        val (spacePrefixSymbol, spaceDisplayLabel) = when {
            isPrivate -> "🔒" to "仅存本机"
            card.isSharedSpace -> "◎" to card.spaceName
            else -> "•" to card.spaceName
        }

        val placeOrNote = loc?.locationName?.takeIf { it.isNotEmpty() } ?: card.userNote
        val radarUrgentContext = if (formattedDist != null) {
            if (placeOrNote.isNotEmpty()) "$formattedDist · $placeOrNote" else formattedDist
        } else placeOrNote

        val radarUrgentTag = urgencyPill ?: if (card.lifecycle == MemoryLifecycleConst.TEMP) "⚡ 临时卡片" else "⏰ 待处理"
        val radarNearbyTag = if (formattedDist != null) "📍 $formattedDist" else DEFAULT_NEARBY_TAG

        return MemoryCardPresentation(
            cacheKey = cacheKey,
            hero = hero,
            hasPhoto = photo,
            clampedHeroHeightDp = card.heroHeight.coerceIn(112, 220),
            accentColor = parseHexColor(card.heroAccentHex, MemoraThemeTokens.InkPrimary),
            bgTopColor = parseHexColor(card.heroBgHex, MemoraThemeTokens.BgSubtle),
            eyebrow = eyebrow,
            isProminentCodeHero = isCodeOrVoucher,
            locationPill = locationPill,
            urgencyPill = urgencyPill,
            relationOrThreadPill = relationOrThreadPill,
            spacePrefixSymbol = spacePrefixSymbol,
            spaceDisplayLabel = spaceDisplayLabel,
            badgeTitle = getCardBadgeTitle(card),
            badgeSub = getCardBadgeSub(card),
            radarUrgentTag = radarUrgentTag,
            radarNearbyTag = radarNearbyTag,
            radarUrgentContext = radarUrgentContext,
            radarNearbyContext = placeOrNote
        )
    }
}
