package com.timeeternal.memora.services.engine

import com.timeeternal.memora.model.CardVisualKindConst
import com.timeeternal.memora.model.ContextRecommendation
import com.timeeternal.memora.model.ExtractedFields
import com.timeeternal.memora.model.LocationContext
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.model.MemoryCategoryConst
import com.timeeternal.memora.services.ai.MotivationEnrichResponse
import com.timeeternal.memora.services.ai.PhotoVisionResponse

data class AiCaptureDraft(
    val scenarioLabel: String,
    val motivationTag: String,
    val suggestedTitle: String,
    val suggestedNote: String,
    val category: String,
    val spaceId: String,
    val spaceName: String,
    val isTemporary: Boolean,
    val urgencyBadge: String? = null,
    val eventAt: String? = null,
    val remindAt: String? = null,
    val expireArchiveAt: String? = null,
    val eventTimeRaw: String? = null,
    val primaryActionLabel: String,
    val secondaryActionLabel: String,
    val extractedCode: String? = null,
    val extractedPhone: String? = null,
    val extractedAmount: String? = null,
    val inferredLocationName: String? = null,
    val inferredDistrict: String? = null,
    val matchedRecentMemoryId: String? = null,
    val matchedRecentMemoryTitle: String? = null,
    val remoteCoverImageUrl: String? = null,
    val imageSourceLabel: String? = null,
    val sourceBadge: String
)

private val PARKING_HINTS = listOf("车位", "停车", "车库", "泊车", "负一", "负二")
private val PARKING_FLOOR_HINTS = listOf("B1", "B2", "B3", "区")
private val PICKUP_HINTS = listOf("取件", "驿站", "快递", "丰巢", "包裹")
private val TICKET_HINTS = listOf("演唱会", "门票", "检票", "开演", "演出", "电影票", "登机", "车次")
private val MEDICAL_HINTS = listOf("复查", "医生", "医院", "门诊", "处方", "体检", "病历")
private val ORDER_HINTS = listOf("订单", "实付", "保修", "质保", "发票", "显示器", "下单")
private val TRAVEL_HINTS = listOf("攻略", "旅游", "云南", "大理", "丽江", "景点", "民宿", "路线")
private val RECIPE_HINTS = listOf("菜谱", "做法", "食谱", "腌制", "烤箱", "食材")
private val HOME_HINTS = listOf("装修", "书桌", "家具", "书房", "瓷砖", "灯具", "定制")
private val NOTICE_HINTS = listOf("改期", "改到", "改至", "通知", "约好", "别忘了")
private val DINING_HINTS = listOf("西湖", "万象城", "爸妈", "烧肉", "烤肉", "烧烤", "餐厅", "火锅", "海底捞", "咖啡", "好吃", "想吃", "吃")
private val COUPON_HINTS = listOf("券", "预约", "过期")

private val PARKING_SLOT_CAPTURE_REGEX = Regex("([BF负][1-4层]?\\s*[-—·]?\\s*[A-Z区]?\\s*\\d{2,4}|\\b[A-Z]\\s*[-—]?\\s*\\d{2,4}\\b)", RegexOption.IGNORE_CASE)
private val PICKUP_CODE_CAPTURE_REGEX = Regex("\\b\\d{1,3}-\\d{1,3}-\\d{2,5}\\b")
private val PRICE_CAPTURE_REGEX = Regex("[¥￥]\\s*\\d+(?:\\.\\d{1,2})?")

/**
 * Proactive Context, 10-Scenario Inference & AI Merge Engine.
 * 1:1 parity with HarmonyOS ContextEngineService.ets.
 */
object ContextEngineService {
    private fun containsAny(text: String, keywords: List<String>): Boolean =
        keywords.any { text.contains(it) }

    private fun firstNonEmptyLine(text: String, maxLen: Int, fallback: String): String {
        val first = text.trim().lineSequence().firstOrNull()?.trim().orEmpty()
        return if (first.isNotEmpty()) first.take(maxLen) else fallback
    }

    private fun normalizeCategory(raw: String, fallback: String): String =
        if (raw in MemoryCategoryConst.VALID_NON_OTHER) raw else fallback

    private fun resolveTargetSpace(category: String, fallbackId: String, fallbackName: String): Pair<String, String> =
        when (category) {
            MemoryCategoryConst.DINING -> "space_dining" to "周末聚餐"
            MemoryCategoryConst.REFERENCE -> "space_home" to "新家装修"
            else -> fallbackId to fallbackName
        }

    fun computeTopRecommendation(
        memories: List<MemoryCard>,
        currentDistrict: String
    ): ContextRecommendation? {
        val eligible = memories.filter { it.lifecycle == "active" && it.privacy != "local_only" }
        if (eligible.isEmpty()) return null

        memories.firstOrNull {
            it.category == MemoryCategoryConst.PARKING && it.lifecycle != "archived" && it.lifecycle != "deleted"
        }?.let { parking ->
            return ContextRecommendation(
                id = "park_${parking.memoryId}",
                triggerType = "habit",
                bannerLabel = "当前停车记录 · ${parking.title}",
                pushTitle = "记住你的停车位置了",
                pushBody = "${parking.title}（点此查看车位原图与导航）",
                targetMemoryId = parking.memoryId,
                matchedCount = 1
            )
        }

        val nearby = eligible.filter { m ->
            val loc = m.location ?: return@filter false
            loc.geofenceEnabled && (
                loc.businessDistrict.contains(currentDistrict) ||
                    currentDistrict.contains(loc.businessDistrict) ||
                    (loc.distanceMeters != null && loc.distanceMeters <= 1200)
                )
        }
        if (nearby.isNotEmpty()) {
            val lead = nearby.first()
            val distText = lead.location?.distanceMeters?.let { "${it}m" } ?: "附近"
            val motivePrefix = lead.motivationTag?.takeIf { it.isNotEmpty() }?.let { "$it · " }.orEmpty()
            return ContextRecommendation(
                id = "geo_${lead.memoryId}",
                triggerType = "geofence",
                bannerLabel = "${motivePrefix}${currentDistrict}附近有 ${nearby.size} 条你想记住的事",
                pushTitle = "到达${currentDistrict}附近",
                pushBody = "想起你存过的《${lead.title}》（$distText）",
                targetMemoryId = lead.memoryId,
                matchedCount = nearby.size
            )
        }

        eligible.firstOrNull { !it.urgencyBadge.isNullOrEmpty() }?.let { urgent ->
            return ContextRecommendation(
                id = "due_${urgent.memoryId}",
                triggerType = "deadline",
                bannerLabel = "${urgent.urgencyBadge} · ${urgent.title}",
                pushTitle = "行动时机提醒 · ${urgent.urgencyBadge}",
                pushBody = "《${urgent.title}》即将到达处理窗口，点此查看原图",
                targetMemoryId = urgent.memoryId,
                matchedCount = 1
            )
        }
        return null
    }

    private fun applyTemporalResolution(
        draft: AiCaptureDraft,
        sourceText: String,
        referenceMs: Long = System.currentTimeMillis()
    ): AiCaptureDraft {
        val resolved = TemporalResolver.resolveFromText(sourceText, referenceMs)
        if (resolved.eventAt == null) return draft
        val nextTitle = TemporalResolver.replaceRelativePhraseWithConcreteDate(draft.suggestedTitle, resolved, referenceMs)
        val probe = MemoryCard(
            memoryId = "",
            spaceId = draft.spaceId,
            spaceName = draft.spaceName,
            lifecycle = if (draft.isTemporary) "temp" else "active",
            category = draft.category,
            visualKind = CardVisualKindConst.VOUCHER,
            title = nextTitle,
            userNote = draft.suggestedNote,
            urgencyBadge = draft.urgencyBadge,
            eventAt = resolved.eventAt,
            remindAt = resolved.remindAt,
            expireArchiveAt = resolved.expireArchiveAt,
            syncVersion = referenceMs
        )
        val nextUrgency = TemporalResolver.formatDynamicUrgencyBadge(probe, referenceMs) ?: draft.urgencyBadge
        return draft.copy(
            suggestedTitle = nextTitle,
            urgencyBadge = nextUrgency,
            eventAt = resolved.eventAt,
            remindAt = resolved.remindAt,
            expireArchiveAt = resolved.expireArchiveAt,
            eventTimeRaw = resolved.rawPhrase
        )
    }

    fun inferCaptureDraft(
        ocrText: String,
        voiceNote: String,
        photoLocation: LocationContext? = null
    ): AiCaptureDraft {
        val combined = "$voiceNote $ocrText".trim()
        val locName = photoLocation?.locationName.orEmpty()
        val base = inferCore(ocrText, voiceNote, photoLocation, combined, locName)
        return applyTemporalResolution(base, combined)
    }

    private fun inferCore(
        ocrText: String,
        voiceNote: String,
        photoLocation: LocationContext?,
        combined: String,
        locName: String
    ): AiCaptureDraft {
        val parkingSlotMatch = PARKING_SLOT_CAPTURE_REGEX.find(combined)
        if (containsAny(combined, PARKING_HINTS) || (parkingSlotMatch != null && containsAny(combined, PARKING_FLOOR_HINTS))) {
            val slot = parkingSlotMatch?.value?.replace(Regex("\\s+"), "") ?: "已拍车位柱"
            return AiCaptureDraft(
                scenarioLabel = "停车找车 · 临时卡片",
                motivationTag = "停车防忘",
                suggestedTitle = if (locName.isNotEmpty()) "$locName 停车位 $slot" else "停车位 $slot",
                suggestedNote = if (locName.isNotEmpty()) "车停在 $locName（$slot），回来直接一键找车，开走后自动归档" else "已记住停车位 $slot，返回时直接查看原图找车，取车后自动归档",
                category = MemoryCategoryConst.PARKING,
                spaceId = "space_personal", spaceName = "我的拾忆",
                isTemporary = true, urgencyBadge = "临时停车",
                primaryActionLabel = "导航找车", secondaryActionLabel = "已取车归档",
                extractedCode = slot,
                inferredLocationName = locName.ifEmpty { "地下停车场" },
                inferredDistrict = photoLocation?.businessDistrict ?: "停车位置",
                sourceBadge = "端侧瞬时理解"
            )
        }

        val pickupMatch = PICKUP_CODE_CAPTURE_REGEX.find(combined)
        if (containsAny(combined, PICKUP_HINTS) || pickupMatch != null) {
            val code = pickupMatch?.value
            return AiCaptureDraft(
                scenarioLabel = "快递取件 · 临时卡片",
                motivationTag = "顺手取件",
                suggestedTitle = if (!code.isNullOrEmpty()) "快递取件码 · $code" else "待取快递包裹",
                suggestedNote = if (!code.isNullOrEmpty()) "取件码 $code，路过驿站提醒我顺手拿，取完自动归档" else "路过快递驿站提醒顺手取走，取完自动归档",
                category = MemoryCategoryConst.PICKUP,
                spaceId = "space_personal", spaceName = "我的拾忆",
                isTemporary = true,
                primaryActionLabel = "复制取件码", secondaryActionLabel = "已取并归档",
                extractedCode = code,
                inferredLocationName = locName.ifEmpty { "快递驿站" },
                inferredDistrict = photoLocation?.businessDistrict ?: "小区附近",
                sourceBadge = "端侧瞬时理解"
            )
        }

        if (containsAny(combined, TICKET_HINTS)) {
            return AiCaptureDraft(
                scenarioLabel = "演出/票务 · 自动日程提醒",
                motivationTag = "按时入场",
                suggestedTitle = firstNonEmptyLine(ocrText, 18, "演出门票与入场信息"),
                suggestedNote = "已提取入场时间与地点，演出前提前提醒并支持一键导航到场馆",
                category = MemoryCategoryConst.TICKET,
                spaceId = "space_personal", spaceName = "我的拾忆",
                isTemporary = false, urgencyBadge = "提前1天提醒",
                primaryActionLabel = "导航去场馆", secondaryActionLabel = "调整提醒",
                inferredLocationName = locName.ifEmpty { "演出场馆" },
                inferredDistrict = photoLocation?.businessDistrict ?: "活动地点",
                sourceBadge = "端侧瞬时理解"
            )
        }

        if (containsAny(combined, MEDICAL_HINTS)) {
            val hint = if (combined.contains("三个月") || combined.contains("3个月")) "3个月后复查" else "复查待提醒"
            return AiCaptureDraft(
                scenarioLabel = "医疗复查 · 周期提醒",
                motivationTag = "复查防忘",
                suggestedTitle = "医院复查与医嘱记录",
                suggestedNote = "记住医生叮嘱，设定「$hint」并保留原图方便下次就诊核对",
                category = MemoryCategoryConst.MEDICAL,
                spaceId = "space_personal", spaceName = "我的拾忆",
                isTemporary = false, urgencyBadge = hint,
                primaryActionLabel = "调整提醒", secondaryActionLabel = "导航去医院",
                inferredLocationName = locName.ifEmpty { "就诊医院" },
                inferredDistrict = photoLocation?.businessDistrict ?: "医疗健康",
                sourceBadge = "端侧瞬时理解"
            )
        }

        val priceMatch = PRICE_CAPTURE_REGEX.find(combined)
        if (containsAny(combined, ORDER_HINTS) || priceMatch != null) {
            val price = priceMatch?.value?.replace(Regex("\\s+"), "")
            return AiCaptureDraft(
                scenarioLabel = "购物订单 · 价格与质保归档",
                motivationTag = "售后质保",
                suggestedTitle = if (!price.isNullOrEmpty()) "已购订单 · 实付 $price" else "购物订单与保修凭证",
                suggestedNote = if (!price.isNullOrEmpty()) "记录商品价格 $price 与保修期，日后查价格或售后过保一搜即出" else "记录商品订单与保修凭证，过保前可随时检索回溯",
                category = MemoryCategoryConst.ORDER,
                spaceId = "space_personal", spaceName = "我的拾忆",
                isTemporary = false,
                primaryActionLabel = "调整提醒", secondaryActionLabel = "复制摘要",
                extractedAmount = price,
                sourceBadge = "端侧瞬时理解"
            )
        }

        if (containsAny(combined, TRAVEL_HINTS)) {
            val dest = when {
                combined.contains("云南") -> "云南"
                combined.contains("大理") -> "大理"
                combined.contains("杭州") -> "杭州"
                locName.isNotEmpty() -> locName
                else -> "旅行目的地"
            }
            return AiCaptureDraft(
                scenarioLabel = "旅游攻略 · 自动归入「$dest」",
                motivationTag = "出行想去",
                suggestedTitle = "$dest 旅游攻略收藏",
                suggestedNote = "自动归入「$dest」目的地，真正出发到达附近时主动浮出提醒",
                category = MemoryCategoryConst.TRAVEL,
                spaceId = "space_personal", spaceName = "我的拾忆",
                isTemporary = false,
                primaryActionLabel = "导航去这里", secondaryActionLabel = "复制摘要",
                inferredLocationName = locName.ifEmpty { dest },
                inferredDistrict = photoLocation?.businessDistrict ?: "${dest}旅行",
                sourceBadge = "端侧瞬时理解"
            )
        }

        if (containsAny(combined, RECIPE_HINTS)) {
            return AiCaptureDraft(
                scenarioLabel = "菜谱食谱 · 自动归类",
                motivationTag = "想学做菜",
                suggestedTitle = firstNonEmptyLine(ocrText, 16, "想做的菜谱收藏"),
                suggestedNote = "自动归入食谱灵感，周末买菜做饭随时一搜找到",
                category = MemoryCategoryConst.RECIPE,
                spaceId = "space_personal", spaceName = "我的拾忆",
                isTemporary = false,
                primaryActionLabel = "复制做法", secondaryActionLabel = "标记已做",
                sourceBadge = "端侧瞬时理解"
            )
        }

        if (containsAny(combined, HOME_HINTS)) {
            return AiCaptureDraft(
                scenarioLabel = "装修灵感 · 归入《新家装修》",
                motivationTag = "装修对比",
                suggestedTitle = firstNonEmptyLine(ocrText, 16, "新家装修参考灵感"),
                suggestedNote = "自动归入共享空间《新家装修》，和家人同步对比方案不再重复搜",
                category = MemoryCategoryConst.REFERENCE,
                spaceId = "space_home", spaceName = "新家装修",
                isTemporary = false,
                primaryActionLabel = "导航去门店", secondaryActionLabel = "标记已下单",
                inferredLocationName = locName.ifEmpty { "家居建材城" },
                inferredDistrict = photoLocation?.businessDistrict ?: "城北家居商圈",
                sourceBadge = "端侧瞬时理解"
            )
        }

        if (containsAny(combined, NOTICE_HINTS)) {
            return AiCaptureDraft(
                scenarioLabel = "约定/通知 · 自动提取事项",
                motivationTag = "别忘约定",
                suggestedTitle = firstNonEmptyLine(ocrText, 18, "重要约定与通知记录"),
                suggestedNote = "自动提取约定事项与时间节点，临近时主动提醒不遗漏",
                category = MemoryCategoryConst.NOTICE,
                spaceId = "space_personal", spaceName = "我的拾忆",
                isTemporary = false, urgencyBadge = "待确认时间",
                primaryActionLabel = "调整提醒", secondaryActionLabel = "标记已办",
                sourceBadge = "端侧瞬时理解"
            )
        }

        if (containsAny(combined, DINING_HINTS)) {
            val snippet = voiceNote.trim().replace(Regex("[，。！？,!?\\s]+"), " ").trim()
            val diningTitle = when {
                snippet.isNotEmpty() -> snippet.take(16)
                locName.isNotEmpty() -> "$locName 探店种草"
                else -> "想吃的餐厅记录"
            }
            return AiCaptureDraft(
                scenarioLabel = "探店聚餐 · 关联地点围栏",
                motivationTag = if (combined.contains("爸妈")) "带爸妈去" else "想吃探店",
                suggestedTitle = diningTitle,
                suggestedNote = voiceNote.trim().ifEmpty {
                    if (locName.isNotEmpty()) "关联到 $locName，下次路过附近时主动提醒我来打卡"
                    else "自动归入《周末聚餐》，路过商圈时主动浮出提醒"
                },
                category = MemoryCategoryConst.DINING,
                spaceId = "space_dining", spaceName = "周末聚餐",
                isTemporary = false,
                primaryActionLabel = "导航去这里", secondaryActionLabel = "一键预约",
                inferredLocationName = locName.ifEmpty { "待定位门店" },
                inferredDistrict = photoLocation?.businessDistrict ?: "附近商圈",
                sourceBadge = "端侧瞬时理解"
            )
        }

        if (photoLocation != null) {
            return if (photoLocation.isLandmark) {
                AiCaptureDraft(
                    scenarioLabel = "景点地标 · ${photoLocation.locationName}",
                    motivationTag = "景点留念",
                    suggestedTitle = "${photoLocation.locationName} 打卡记录",
                    suggestedNote = "拍摄于「${photoLocation.locationName}」，已按景点地标与拍摄时间归档，日后可按景点名或时间直接搜出",
                    category = MemoryCategoryConst.TRAVEL,
                    spaceId = "space_personal", spaceName = "我的拾忆",
                    isTemporary = false,
                    primaryActionLabel = "去导航", secondaryActionLabel = "标记完成",
                    inferredLocationName = photoLocation.locationName,
                    inferredDistrict = photoLocation.businessDistrict,
                    sourceBadge = "景点地标智能识别"
                )
            } else {
                AiCaptureDraft(
                    scenarioLabel = "地点拾忆 · ${photoLocation.businessDistrict}",
                    motivationTag = "地点记忆",
                    suggestedTitle = "${photoLocation.locationName} 的记录",
                    suggestedNote = "关联照片拍摄地「${photoLocation.locationName}」，下次回到附近时为你想起",
                    category = MemoryCategoryConst.OTHER,
                    spaceId = "space_personal", spaceName = "我的拾忆",
                    isTemporary = false,
                    primaryActionLabel = "去导航", secondaryActionLabel = "标记完成",
                    inferredLocationName = photoLocation.locationName,
                    inferredDistrict = photoLocation.businessDistrict,
                    sourceBadge = "照片 EXIF 智能关联"
                )
            }
        }

        val fallbackCat = if (containsAny(combined, COUPON_HINTS)) MemoryCategoryConst.COUPON else MemoryCategoryConst.OTHER
        return AiCaptureDraft(
            scenarioLabel = if (fallbackCat == MemoryCategoryConst.COUPON) "凭证/卡券 · 期限守护" else "随手拾忆 · 自动归档",
            motivationTag = if (fallbackCat == MemoryCategoryConst.COUPON) "到期前用" else "随手记事",
            suggestedTitle = firstNonEmptyLine(ocrText, 18, "随手拾起的记忆"),
            suggestedNote = if (fallbackCat == MemoryCategoryConst.COUPON) "识别为有期限凭证，临近截止日期前主动提醒预约使用" else "已提取图内关键信息，日后直接用口语就能搜到",
            category = fallbackCat,
            spaceId = "space_personal", spaceName = "我的拾忆",
            isTemporary = false,
            urgencyBadge = if (fallbackCat == MemoryCategoryConst.COUPON) "建议设提醒" else null,
            primaryActionLabel = if (fallbackCat == MemoryCategoryConst.COUPON) "一键预约" else "导航去这里",
            secondaryActionLabel = "标记已用完",
            sourceBadge = "端侧瞬时理解"
        )
    }

    fun mergeCloudAiIntoDraft(base: AiCaptureDraft, ai: ExtractedFields): AiCaptureDraft {
        val badge = if (ai.modelSource?.startsWith("byok:") == true) "AI 已理解 (BYOK)" else "AI 已理解 (OpenRouter)"
        val nextTitle = ai.title?.trim()?.takeIf { it.isNotEmpty() } ?: base.suggestedTitle
        val noteParts = buildList {
            ai.merchantOrPlace?.takeIf { it.isNotEmpty() }?.let { add("地点：$it") }
            ai.amountPaid?.takeIf { it.isNotEmpty() }?.let { add("实付 $it") }
            ai.pickupOrVoucherCode?.takeIf { it.isNotEmpty() }?.let { add("码：$it") }
            ai.suggestedRemindHint?.takeIf { it.isNotEmpty() }?.let { add(it) }
        }
        val nextUrgency = ai.bookingDeadline?.takeIf { it.isNotEmpty() }?.take(12)
            ?: ai.expiryDate?.takeIf { it.isNotEmpty() }?.let { "截止 $it" }
            ?: base.urgencyBadge
        val merged = base.copy(
            suggestedTitle = nextTitle,
            suggestedNote = if (noteParts.isNotEmpty()) noteParts.joinToString(" · ") else base.suggestedNote,
            category = ai.category?.takeIf { it.isNotEmpty() } ?: base.category,
            urgencyBadge = nextUrgency,
            eventAt = ai.eventAt ?: base.eventAt,
            remindAt = ai.remindAt ?: base.remindAt,
            expireArchiveAt = ai.expireArchiveAt ?: base.expireArchiveAt,
            extractedCode = ai.pickupOrVoucherCode ?: base.extractedCode,
            extractedPhone = ai.phoneNumber ?: base.extractedPhone,
            extractedAmount = ai.amountPaid ?: base.extractedAmount,
            inferredLocationName = ai.merchantOrPlace ?: base.inferredLocationName,
            sourceBadge = badge
        )
        return applyTemporalResolution(merged, "${ai.bookingDeadline.orEmpty()} ${ai.expiryDate.orEmpty()} ${ai.suggestedRemindHint.orEmpty()} $nextTitle")
    }

    fun mergeMotivationEnrichIntoDraft(
        base: AiCaptureDraft,
        resp: MotivationEnrichResponse,
        recentMemories: List<MemoryCard>
    ): AiCaptureDraft {
        var matchedTitle = base.matchedRecentMemoryTitle
        var imgSource = base.imageSourceLabel
        var remoteCover = base.remoteCoverImageUrl

        if (!resp.matchedRecentMemoryId.isNullOrEmpty()) {
            val found = recentMemories.firstOrNull { it.memoryId == resp.matchedRecentMemoryId }
            if (found != null) {
                matchedTitle = found.title
                imgSource = "关联刚拍照片"
                if (!found.remoteImageUrl.isNullOrEmpty()) remoteCover = found.remoteImageUrl
            }
        } else if (!resp.coverImageUrl.isNullOrEmpty()) {
            remoteCover = resp.coverImageUrl
            imgSource = "AI 联网配图"
        }

        val cat = normalizeCategory(resp.category, base.category)
        val (spId, spName) = resolveTargetSpace(cat, base.spaceId, base.spaceName)
        val merged = base.copy(
            scenarioLabel = "${resp.motivationTag} · AI 动机引擎",
            motivationTag = resp.motivationTag.ifEmpty { base.motivationTag },
            suggestedTitle = resp.title.ifEmpty { base.suggestedTitle },
            suggestedNote = resp.motivationSummary.ifEmpty { base.suggestedNote },
            category = cat,
            spaceId = spId,
            spaceName = spName,
            isTemporary = cat == MemoryCategoryConst.PARKING || cat == MemoryCategoryConst.PICKUP || base.isTemporary,
            urgencyBadge = resp.suggestedRemindHint?.takeIf { it.isNotEmpty() }?.take(10) ?: base.urgencyBadge,
            primaryActionLabel = when (cat) {
                MemoryCategoryConst.DINING, MemoryCategoryConst.TRAVEL -> "导航去这里"
                MemoryCategoryConst.PARKING -> "导航找车"
                else -> base.primaryActionLabel
            },
            inferredLocationName = resp.merchantOrPlace ?: base.inferredLocationName,
            matchedRecentMemoryId = resp.matchedRecentMemoryId ?: base.matchedRecentMemoryId,
            matchedRecentMemoryTitle = matchedTitle,
            remoteCoverImageUrl = remoteCover,
            imageSourceLabel = imgSource,
            sourceBadge = if (resp.model.startsWith("openrouter-free")) "AI 动机理解 + 配图" else "智能动机理解"
        )
        return applyTemporalResolution(merged, "${resp.suggestedRemindHint.orEmpty()} ${resp.motivationSummary} ${resp.title}")
    }

    fun mergePhotoVisionIntoDraft(base: AiCaptureDraft, vision: PhotoVisionResponse): AiCaptureDraft {
        val cat = normalizeCategory(vision.category, base.category)
        val (spId, spName) = resolveTargetSpace(cat, base.spaceId, base.spaceName)
        val label = when {
            vision.model.startsWith("modelscope:") -> "AI 已看懂画面 (Qwen3.8)"
            vision.model.startsWith("zhipu:") -> "AI 已看懂画面 (GLM-4V)"
            else -> "AI 已看懂画面"
        }
        val merged = base.copy(
            scenarioLabel = "${vision.motivationTag} · 视觉理解",
            motivationTag = vision.motivationTag.ifEmpty { base.motivationTag },
            suggestedTitle = vision.title.ifEmpty { base.suggestedTitle },
            suggestedNote = vision.motivationSummary.ifEmpty { base.suggestedNote },
            category = cat,
            spaceId = spId,
            spaceName = spName,
            isTemporary = cat == MemoryCategoryConst.PARKING || cat == MemoryCategoryConst.PICKUP || base.isTemporary,
            urgencyBadge = vision.suggestedRemindHint?.takeIf { it.isNotEmpty() }?.take(10) ?: base.urgencyBadge,
            primaryActionLabel = if (cat == MemoryCategoryConst.PICKUP) "复制码" else "去导航",
            secondaryActionLabel = "标记完成",
            inferredLocationName = vision.merchantOrPlace ?: base.inferredLocationName,
            imageSourceLabel = "相册原图",
            sourceBadge = label
        )
        return applyTemporalResolution(merged, "${vision.suggestedRemindHint.orEmpty()} ${vision.motivationSummary} ${vision.title}")
    }

    fun classifyVoiceIntent(sentence: String): String = MemoryRecallEngine.classifyVoiceIntent(sentence)

    fun smartSearchMemories(
        query: String,
        allMemories: List<MemoryCard>,
        frecencyMap: Map<String, Double>? = null
    ): SmartSearchAnswer? = MemoryRecallEngine.smartSearchMemories(query, allMemories, frecencyMap)

    fun mergeRecallCandidates(
        lexical: List<ScoredRecallCandidate>,
        semantic: List<ScoredRecallCandidate>,
        maxExtra: Int = 8
    ): List<ScoredRecallCandidate> = MemoryRecallEngine.mergeRecallCandidates(lexical, semantic, maxExtra)
}
