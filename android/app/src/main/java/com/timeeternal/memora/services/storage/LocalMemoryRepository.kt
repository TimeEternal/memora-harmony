package com.timeeternal.memora.services.storage

import android.content.Context
import androidx.compose.runtime.Immutable
import com.timeeternal.memora.model.CardVisualKindConst
import com.timeeternal.memora.model.ExtractedFields
import com.timeeternal.memora.model.FeedFilterConst
import com.timeeternal.memora.model.LocationContext
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.model.MemoryCategoryConst
import com.timeeternal.memora.model.MemoryLifecycleConst
import com.timeeternal.memora.model.MemoryPipelineState
import com.timeeternal.memora.model.MemoryPrivacyConst
import com.timeeternal.memora.model.MemoryUsageStat
import com.timeeternal.memora.model.PersistedStoreData
import com.timeeternal.memora.model.SpaceItem
import com.timeeternal.memora.services.engine.AiCaptureDraft
import com.timeeternal.memora.services.engine.ContextEngineService
import com.timeeternal.memora.services.engine.MemorySearchIndex
import com.timeeternal.memora.services.engine.TemporalResolver
import com.timeeternal.memora.services.engine.TextSearchToolkit
import com.timeeternal.memora.services.platform.GeoNavigationHelper
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File
import java.time.Instant

const val PIPELINE_OCR = 1
const val PIPELINE_AI_ENRICH = 2
const val PIPELINE_GEO = 4
const val PIPELINE_SYNC = 8

private const val HOUR_MS = 3_600_000L
private const val SWEEP_THROTTLE_MS = 1_000L

@Immutable
data class RepoSnapshot(
    val version: Long = 0L,
    val spaces: List<SpaceItem> = emptyList(),
    val memories: List<MemoryCard> = emptyList(),
    val usageStats: Map<String, MemoryUsageStat> = emptyMap(),
    val pipelineStates: Map<String, MemoryPipelineState> = emptyMap()
) {
    fun getNonDeletedMemories(): List<MemoryCard> =
        memories.filter { it.lifecycle != MemoryLifecycleConst.DELETED }

    fun getActiveMemories(): List<MemoryCard> =
        memories.filter {
            it.lifecycle != MemoryLifecycleConst.DELETED && it.lifecycle != MemoryLifecycleConst.ARCHIVED
        }

    fun getMemoryById(memoryId: String): MemoryCard? =
        memories.firstOrNull { it.memoryId == memoryId }

    fun getSpaceMemoryCount(spaceId: String): Int =
        getActiveMemories().count { it.spaceId == spaceId }

    fun getSpaceCoverCard(spaceId: String): MemoryCard? {
        val list = getActiveMemories().filter { it.spaceId == spaceId }
        return list.firstOrNull {
            it.localImageUri.isNotEmpty() ||
                !it.remoteImageUrl.isNullOrEmpty() ||
                it.visualKind == CardVisualKindConst.PHOTO_FOOD ||
                it.visualKind == CardVisualKindConst.PHOTO_DESK
        } ?: list.firstOrNull()
    }

    fun getLocatedMemoryCount(): Int = getActiveMemories().count { it.location != null }
    fun getPrivateMemoryCount(): Int = getActiveMemories().count { it.privacy == MemoryPrivacyConst.LOCAL_ONLY }
}

/**
 * Local-First repository with JSON persistence, exact 6 seeded prototype memories,
 * Frecency scoring, bitmask async pipeline guards, and expiry sweep.
 */
class LocalMemoryRepository private constructor() {
    companion object {
        val instance: LocalMemoryRepository by lazy { LocalMemoryRepository() }
        private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    }

    private var storageFile: File? = null
    private var lastSweepAtMs: Long = 0L
    private val spaces = mutableListOf<SpaceItem>()
    private val memories = mutableListOf<MemoryCard>()
    private val usageStats = mutableMapOf<String, MemoryUsageStat>()
    private val pipelineStates = mutableMapOf<String, MemoryPipelineState>()

    private val _state = MutableStateFlow(RepoSnapshot())
    val state: StateFlow<RepoSnapshot> = _state.asStateFlow()

    init {
        seedPrototypeData()
        emitSnapshot()
    }

    @Synchronized
    fun init(context: Context) {
        if (storageFile != null) return
        val file = File(context.applicationContext.filesDir, "memora_repo_v1.json")
        storageFile = file
        if (file.exists()) {
            val loaded = runCatching {
                json.decodeFromString<PersistedStoreData>(file.readText(Charsets.UTF_8))
            }.getOrNull()
            if (loaded != null && loaded.spaces.isNotEmpty()) {
                spaces.clear(); spaces.addAll(loaded.spaces)
                memories.clear(); memories.addAll(loaded.memories)
                usageStats.clear(); usageStats.putAll(loaded.usageStats)
                pipelineStates.clear(); pipelineStates.putAll(loaded.pipelineStates)
                sweepExpiredMemories()
                emitSnapshot()
                return
            }
        }
        persistToDisk()
    }

    private fun emitSnapshot() {
        _state.value = RepoSnapshot(
            version = System.nanoTime(),
            spaces = spaces.toList(),
            memories = memories.toList(),
            usageStats = usageStats.toMap(),
            pipelineStates = pipelineStates.toMap()
        )
    }

    private fun persistToDisk() {
        val file = storageFile ?: return
        runCatching {
            val payload = PersistedStoreData(
                schemaVersion = 1,
                spaces = spaces.toList(),
                memories = memories.toList(),
                usageStats = usageStats.toMap(),
                pipelineStates = pipelineStates.toMap()
            )
            file.writeText(json.encodeToString(payload), Charsets.UTF_8)
        }
    }

    private fun commit() {
        persistToDisk()
        emitSnapshot()
    }

    private fun seedPrototypeData() {
        val nowMs = System.currentTimeMillis()
        val noticeTemp = TemporalResolver.resolveFromText("下周一 10:00", nowMs)
        val noticeDateStr = noticeTemp.eventAt?.let { TemporalResolver.formatCompactDateOnly(it, nowMs) } ?: "1月4日"
        val noticeShortStr = noticeTemp.eventAt?.let { TemporalResolver.formatShortEventDate(it, nowMs) } ?: "1月4日 10:00"
        val voucherTemp = TemporalResolver.resolveFromText("12月31日前有效", nowMs)
        val voucherRemind = TemporalResolver.resolveFromText("提前1天", nowMs, voucherTemp.eventAt)

        spaces.clear()
        spaces.addAll(
            listOf(
                SpaceItem("space_personal", "me", "我的拾忆", "personal", 1, null, 1L),
                SpaceItem("space_dining", "me", "周末聚餐", "shared", 2, "MEMORA88", 2L),
                SpaceItem("space_home", "me", "新家装修", "shared", 2, "HOME2026", 3L)
            )
        )

        memories.clear()
        memories.addAll(
            listOf(
                MemoryCard(
                    memoryId = "mem_yakiniku",
                    spaceId = "space_dining", spaceName = "周末聚餐", isSharedSpace = true,
                    threadCount = 1, privacy = "cloud", lifecycle = "active",
                    category = MemoryCategoryConst.DINING, visualKind = CardVisualKindConst.PHOTO_FOOD,
                    heroHeight = 168, heroBgHex = "#2B1F1B", heroAccentHex = "#D97757",
                    heroHeadline = "炭火烧肉 · 靠窗包间", heroSubline = "西湖大道88号 · 营业至22:00",
                    title = "湖边炭火烧肉 · 带爸妈去有包间",
                    userNote = "带爸妈去，有靠窗包间，周末要早点占位",
                    ocrText = "湖边炭火烧肉 西湖大道88号 靠窗包间 无低消 预约电话 0571-87654321",
                    location = LocationContext(
                        locationName = "西湖大道88号", businessDistrict = "西湖商圈",
                        fullAddress = "浙江省杭州市上城区西湖大道88号",
                        latitude = 30.2512, longitude = 120.1684,
                        source = "photo_exif", geofenceRadiusMeters = 500, geofenceEnabled = true, distanceMeters = 380
                    ),
                    relatedMemoryIds = listOf("mem_voucher"),
                    aiFields = ExtractedFields(phoneNumber = "0571-87654321", implicitTags = listOf("烤肉", "聚餐", "家庭聚餐", "西湖")),
                    primaryActionLabel = "去导航", secondaryActionLabel = "标记完成",
                    syncVersion = 10L, updatedAtLabel = "昨天"
                ),
                MemoryCard(
                    memoryId = "mem_voucher",
                    spaceId = "space_personal", spaceName = "我的拾忆", isSharedSpace = false,
                    threadCount = 1, privacy = "cloud", lifecycle = "active",
                    category = MemoryCategoryConst.COUPON, visualKind = CardVisualKindConst.VOUCHER,
                    heroHeight = 132, heroBgHex = "#F3F4F7", heroAccentHex = "#141414",
                    heroHeadline = "¥198", heroSubline = "湖畔双人餐 · 券码 8842-9910",
                    title = "湖畔双人餐券 · 提前1天预约",
                    userNote = "周中下班后去，周末不可用",
                    ocrText = "湖畔双人炭火烧肉套餐 原价398 实付198元 12月31日前有效 至少提前1天电话预约 周末不可用",
                    urgencyBadge = "剩2天预约",
                    createdAtMs = nowMs - 6 * HOUR_MS,
                    eventAt = voucherTemp.eventAt,
                    remindAt = voucherRemind.remindAt ?: voucherTemp.remindAt,
                    expireArchiveAt = voucherTemp.expireArchiveAt,
                    eventTimeRaw = "12月31日前有效",
                    location = LocationContext(
                        locationName = "西湖湖滨银泰", businessDistrict = "西湖商圈",
                        fullAddress = "浙江省杭州市上城区延安路258号湖滨银泰in77",
                        latitude = 30.2554, longitude = 120.1636,
                        source = "inferred", geofenceRadiusMeters = 500, geofenceEnabled = true, distanceMeters = 520
                    ),
                    relatedMemoryIds = listOf("mem_yakiniku"),
                    aiFields = ExtractedFields(
                        expiryDate = "12-31", expiryYearConfirmed = false,
                        bookingDeadline = "至少提前1天预约",
                        eventAt = voucherTemp.eventAt,
                        remindAt = voucherRemind.remindAt ?: voucherTemp.remindAt,
                        expireArchiveAt = voucherTemp.expireArchiveAt,
                        amountPaid = "198元", pickupOrVoucherCode = "8842-9910", phoneNumber = "0571-88881234"
                    ),
                    primaryActionLabel = "复制码", secondaryActionLabel = "标记完成",
                    syncVersion = 11L, updatedAtLabel = "今天"
                ),
                MemoryCard(
                    memoryId = "mem_desk",
                    spaceId = "space_home", spaceName = "新家装修", isSharedSpace = true,
                    threadCount = 1, privacy = "cloud", lifecycle = "active",
                    category = MemoryCategoryConst.REFERENCE, visualKind = CardVisualKindConst.PHOTO_DESK,
                    heroHeight = 158, heroBgHex = "#EAE3D8", heroAccentHex = "#8A6F4E",
                    heroHeadline = "胡桃原木书桌", heroSubline = "1.6m · 黑色哑光桌腿",
                    title = "书房原木书桌 · 老板说打9折",
                    userNote = "书房想买的桌子，周末带尺子再量一次尺寸",
                    ocrText = "浅色胡桃木纹外观 书桌 黑色桌腿（推测标签）",
                    location = LocationContext(
                        locationName = "第六空间家居馆 B2", businessDistrict = "城北家居商圈",
                        fullAddress = "浙江省杭州市拱墅区秋涛北路第六空间家居馆",
                        latitude = 30.2896, longitude = 120.2015,
                        source = "photo_exif", geofenceRadiusMeters = 500, geofenceEnabled = true
                    ),
                    primaryActionLabel = "去导航", secondaryActionLabel = "标记完成",
                    syncVersion = 12L, updatedAtLabel = "周三"
                ),
                MemoryCard(
                    memoryId = "mem_notice",
                    spaceId = "space_personal", spaceName = "我的拾忆", isSharedSpace = false,
                    threadId = "thread_property_docs", threadCount = 2,
                    previousNoticeSummary = "旧通知（12/14）：原定周五 17:00 前提交装修备案材料至3楼，已被新通知替代。",
                    privacy = "cloud", lifecycle = "active",
                    category = MemoryCategoryConst.NOTICE, visualKind = CardVisualKindConst.NOTICE_STACK,
                    heroHeight = 136, heroBgHex = "#EEF1F6", heroAccentHex = "#3B4252",
                    heroHeadline = "改至 $noticeShortStr", heroSubline = "地点3楼不变 · 旧提醒已自动取消",
                    title = "物业材料提交改至 $noticeDateStr",
                    userNote = "群里刚改期，不用周五请假去交了",
                    ocrText = "各位业主，原定周五提交的装修备案材料改至$noticeShortStr，地点3楼物业中心不变。",
                    createdAtMs = nowMs - 24 * HOUR_MS,
                    eventAt = noticeTemp.eventAt, remindAt = noticeTemp.remindAt, expireArchiveAt = noticeTemp.expireArchiveAt,
                    eventTimeRaw = "下周一 10:00",
                    aiFields = ExtractedFields(eventAt = noticeTemp.eventAt, remindAt = noticeTemp.remindAt, expireArchiveAt = noticeTemp.expireArchiveAt),
                    location = LocationContext("小区3楼物业中心", "小区附近", source = "inferred", geofenceRadiusMeters = 300, geofenceEnabled = false),
                    primaryActionLabel = "设提醒", secondaryActionLabel = "标记完成",
                    syncVersion = 13L, updatedAtLabel = "周四"
                ),
                MemoryCard(
                    memoryId = "mem_pickup",
                    spaceId = "space_personal", spaceName = "我的拾忆", isSharedSpace = false,
                    threadCount = 1, privacy = "cloud", lifecycle = "temp",
                    category = MemoryCategoryConst.PICKUP, visualKind = CardVisualKindConst.PICKUP_CODE,
                    heroHeight = 118, heroBgHex = "#EFF6FF", heroAccentHex = "#1D4ED8",
                    heroHeadline = "2-3-184", heroSubline = "清风苑南门菜鸟驿站",
                    title = "菜鸟驿站取件码 · 2-3-184",
                    userNote = "下班路过南门顺手取走，取完自动归档",
                    ocrText = "【菜鸟驿站】包裹已到达清风苑南门驿站，凭取件码 2-3-184 领取。",
                    location = LocationContext("清风苑南门驿站", "小区附近", source = "inferred", geofenceRadiusMeters = 150, geofenceEnabled = true, distanceMeters = 90),
                    aiFields = ExtractedFields(pickupOrVoucherCode = "2-3-184"),
                    primaryActionLabel = "复制码", secondaryActionLabel = "标记完成",
                    syncVersion = 14L, createdAtMs = nowMs - 2 * HOUR_MS,
                    expireArchiveAt = Instant.ofEpochMilli(nowMs + 3 * 24 * HOUR_MS).toString(),
                    updatedAtLabel = "2小时前"
                ),
                MemoryCard(
                    memoryId = "mem_idcard",
                    spaceId = "space_personal", spaceName = "我的拾忆", isSharedSpace = false,
                    threadCount = 1, privacy = "local_only", lifecycle = "active",
                    category = MemoryCategoryConst.REFERENCE, visualKind = CardVisualKindConst.PRIVATE_ID,
                    heroHeight = 118, heroBgHex = "#F3F4F6", heroAccentHex = "#52525B",
                    heroHeadline = "仅存本机 · 不上云", heroSubline = "端侧敏感拦截已保护",
                    title = "个人身份证正面（宽带办理）",
                    userNote = "办宽带临时核验用，禁止上传云端",
                    ocrText = "居民身份证正面（敏感图仅留本机加密存储）",
                    primaryActionLabel = "复制摘要", secondaryActionLabel = "标记完成",
                    syncVersion = 15L, updatedAtLabel = "周一"
                )
            )
        )
        sweepExpiredMemories(nowMs)
    }

    @Synchronized
    fun sweepExpiredMemories(nowMs: Long = System.currentTimeMillis()): Int {
        lastSweepAtMs = nowMs
        var archived = 0
        for (i in memories.indices) {
            val m = memories[i]
            if (m.lifecycle == MemoryLifecycleConst.DELETED || m.lifecycle == MemoryLifecycleConst.ARCHIVED) continue
            if (TemporalResolver.isExpired(m, nowMs)) {
                memories[i] = m.copy(lifecycle = MemoryLifecycleConst.ARCHIVED, urgencyBadge = null, syncVersion = nowMs)
                touchSpaceVersion(m.spaceId)
                archived++
            } else if (m.eventAt != null || m.remindAt != null) {
                memories[i] = m.copy(urgencyBadge = TemporalResolver.formatDynamicUrgencyBadge(m, nowMs))
            }
        }
        return archived
    }

    @Synchronized
    private fun ensureSwept(nowMs: Long = System.currentTimeMillis()) {
        if (nowMs - lastSweepAtMs >= SWEEP_THROTTLE_MS) {
            val changed = sweepExpiredMemories(nowMs)
            if (changed > 0) emitSnapshot()
        }
    }

    fun matchesFeedFilter(
        card: MemoryCard,
        tab: String,
        filterPill: String,
        spaceIdFilter: String = ""
    ): Boolean {
        if (spaceIdFilter.isNotEmpty() && card.spaceId != spaceIdFilter) return false
        if (tab == "shared" && !card.isSharedSpace) return false
        if (tab == "now") {
            val isContextual = (card.location?.geofenceEnabled == true) || !card.urgencyBadge.isNullOrEmpty()
            if (!isContextual) return false
        }
        return when (filterPill) {
            FeedFilterConst.NEARBY -> card.location?.geofenceEnabled == true
            FeedFilterConst.BOOKING -> !card.urgencyBadge.isNullOrEmpty()
            FeedFilterConst.DINING -> card.category == MemoryCategoryConst.DINING
            FeedFilterConst.PICKUP -> card.category == MemoryCategoryConst.PICKUP
            FeedFilterConst.PRIVATE -> card.privacy == MemoryPrivacyConst.LOCAL_ONLY
            else -> true
        }
    }

    private fun touchSpaceVersion(spaceId: String) {
        val idx = spaces.indexOfFirst { it.spaceId == spaceId }
        if (idx >= 0) spaces[idx] = spaces[idx].copy(syncVersion = System.currentTimeMillis())
    }

    private fun linkBidirectional(idA: String, idB: String) {
        if (idA == idB) return
        val idxA = memories.indexOfFirst { it.memoryId == idA }
        val idxB = memories.indexOfFirst { it.memoryId == idB }
        if (idxA >= 0) {
            val list = memories[idxA].relatedMemoryIds.orEmpty().toMutableList()
            if (idB !in list) { list.add(0, idB); memories[idxA] = memories[idxA].copy(relatedMemoryIds = list) }
        }
        if (idxB >= 0) {
            val list = memories[idxB].relatedMemoryIds.orEmpty().toMutableList()
            if (idA !in list) { list.add(0, idA); memories[idxB] = memories[idxB].copy(relatedMemoryIds = list) }
        }
    }

    @Synchronized
    fun mergeCloudSpaces(cloudSpaces: List<SpaceItem>) {
        if (cloudSpaces.isEmpty()) return
        val map = linkedMapOf<String, SpaceItem>()
        cloudSpaces.forEach { map[it.spaceId] = it }
        spaces.forEach { if (it.spaceId !in map) map[it.spaceId] = it }
        spaces.clear(); spaces.addAll(map.values)
        commit()
    }

    @Synchronized
    fun addSpace(sp: SpaceItem) {
        if (spaces.none { it.spaceId == sp.spaceId }) {
            spaces.add(0, sp)
            commit()
        }
    }

    fun getSpaces(): List<SpaceItem> = spaces.toList()
    fun getMemories(): List<MemoryCard> = memories.filter { it.lifecycle != "deleted" }
    fun getActiveMemories(): List<MemoryCard> = memories.filter { it.lifecycle != "deleted" && it.lifecycle != "archived" }
    fun getMemoryById(memoryId: String): MemoryCard? = memories.firstOrNull { it.memoryId == memoryId }

    @Synchronized
    fun updateDistancesAgainstGps(userLat: Double, userLng: Double) {
        var changed = false
        for (i in memories.indices) {
            val loc = memories[i].location ?: continue
            if (loc.latitude != null && loc.longitude != null) {
                val dist = GeoNavigationHelper.computeDistanceMeters(userLat, userLng, loc.latitude, loc.longitude)
                if (loc.distanceMeters != dist) {
                    memories[i] = memories[i].copy(location = loc.copy(distanceMeters = dist))
                    changed = true
                }
            }
        }
        if (changed) emitSnapshot()
    }

    fun findNearbyMemories(
        latitude: Double? = null,
        longitude: Double? = null,
        businessDistrict: String? = null,
        excludeMemoryId: String? = null
    ): List<MemoryCard> = getActiveMemories().filter { m ->
        if (m.memoryId == excludeMemoryId || m.privacy == "local_only") return@filter false
        val loc = m.location ?: return@filter false
        val byDist = latitude != null && longitude != null && loc.latitude != null && loc.longitude != null &&
            GeoNavigationHelper.computeDistanceMeters(latitude, longitude, loc.latitude, loc.longitude) <= 2000
        val byDistrict = !businessDistrict.isNullOrEmpty() && businessDistrict != "照片定位" && loc.businessDistrict.isNotEmpty() &&
            (loc.businessDistrict.contains(businessDistrict) || businessDistrict.contains(loc.businessDistrict))
        byDist || byDistrict
    }

    @Synchronized
    fun recordMemoryOpen(memoryId: String) {
        val cur = usageStats[memoryId]
        usageStats[memoryId] = MemoryUsageStat(opens = (cur?.opens ?: 0) + 1, lastUsedMs = System.currentTimeMillis())
        commit()
    }

    fun getFrecencyScore(memoryId: String, nowMs: Long = System.currentTimeMillis()): Double {
        val stat = usageStats[memoryId] ?: return 0.0
        if (stat.opens <= 0) return 0.0
        val ageHours = maxOf(0L, nowMs - stat.lastUsedMs) / HOUR_MS.toDouble()
        val weight = when {
            ageHours <= 4 -> 4.0
            ageHours <= 24 -> 2.5
            ageHours <= 24 * 7 -> 1.5
            ageHours <= 24 * 30 -> 1.0
            else -> 0.5
        }
        return stat.opens * weight
    }

    fun getFrecencyMap(): Map<String, Double> {
        val nowMs = System.currentTimeMillis()
        return usageStats.keys.mapNotNull { id ->
            val s = getFrecencyScore(id, nowMs)
            if (s > 0.0) id to s else null
        }.toMap()
    }

    fun searchMemories(query: String, tab: String, filterPill: String, spaceIdFilter: String = ""): List<MemoryCard> {
        val nowMs = System.currentTimeMillis()
        ensureSwept(nowMs)
        val parsed = TextSearchToolkit.parseSearchQuery(query, nowMs)
        if (parsed.conflict) return emptyList()

        val qFold = TextSearchToolkit.foldTextWithOffsets(parsed.freeText).folded
        val synonymQ = qFold.replace("烤肉", "烧肉").replace("聚会", "聚餐")
        val spaceHintFold = if (parsed.spaceHint.isNotEmpty()) TextSearchToolkit.foldTextWithOffsets(parsed.spaceHint).folded else ""

        val filtered = getMemories().filter { m ->
            if (m.lifecycle == MemoryLifecycleConst.ARCHIVED && qFold.isEmpty() && !parsed.includeArchived) return@filter false
            if (!matchesFeedFilter(m, tab, filterPill, spaceIdFilter)) return@filter false
            if (parsed.category.isNotEmpty() && m.category != parsed.category) return@filter false
            if (parsed.privacyFilter.isNotEmpty() && m.privacy != parsed.privacyFilter) return@filter false
            val doc = MemorySearchIndex.compile(m)
            if (spaceHintFold.isNotEmpty() && !doc.spaceNameFold.contains(spaceHintFold)) return@filter false
            if (!TextSearchToolkit.matchesTimeWindow(m, parsed.afterMs, parsed.beforeMs, nowMs)) return@filter false
            if (qFold.isEmpty()) return@filter true
            doc.combinedSearchFold.contains(qFold) ||
                doc.combinedSearchFold.contains(synonymQ) ||
                TextSearchToolkit.matchPinyinQuery(doc.combinedSearchRaw, parsed.freeText).matched
        }

        return if (qFold.isNotEmpty() || usageStats.isNotEmpty()) {
            filtered.sortedWith(
                compareBy<MemoryCard> { if (it.lifecycle == MemoryLifecycleConst.ARCHIVED) 1 else 0 }
                    .thenByDescending { getFrecencyScore(it.memoryId, nowMs) }
                    .thenByDescending { it.syncVersion }
            )
        } else filtered
    }

    @Synchronized
    fun addCapturedMemory(
        title: String,
        voiceNote: String,
        localOnly: Boolean,
        localImageUri: String = "",
        ocrText: String = "",
        resolvedLocation: LocationContext? = null,
        preferredSpaceId: String? = null,
        aiDraft: AiCaptureDraft? = null,
        capturedAt: String? = null,
        capturedTimeLabel: String? = null
    ): MemoryCard {
        val draft = aiDraft ?: ContextEngineService.inferCaptureDraft(ocrText, voiceNote, resolvedLocation)
        val id = "mem_${System.currentTimeMillis()}"

        var targetSpaceId = if (localOnly) "space_personal" else draft.spaceId
        var targetSpaceName = if (localOnly) "我的拾忆" else draft.spaceName
        var isShared = !localOnly && targetSpaceId != "space_personal"
        if (!localOnly && !preferredSpaceId.isNullOrEmpty()) {
            spaces.firstOrNull { it.spaceId == preferredSpaceId }?.let { chosen ->
                targetSpaceId = chosen.spaceId
                targetSpaceName = chosen.name
                isShared = chosen.spaceType == "shared"
            }
        }

        val finalLocation = if (localOnly) null else when {
            resolvedLocation != null -> resolvedLocation.copy(photoTakenAt = resolvedLocation.photoTakenAt ?: capturedAt)
            !draft.inferredLocationName.isNullOrEmpty() -> LocationContext(
                locationName = draft.inferredLocationName,
                businessDistrict = draft.inferredDistrict ?: "附近线索",
                source = "inferred",
                geofenceRadiusMeters = 500,
                geofenceEnabled = true
            )
            else -> null
        }

        val relatedIds = mutableListOf<String>()
        if (finalLocation != null) {
            findNearbyMemories(finalLocation.latitude, finalLocation.longitude, finalLocation.businessDistrict, id).forEach {
                if (it.memoryId !in relatedIds) relatedIds.add(it.memoryId)
            }
        }

        val finalTitle = title.trim().ifEmpty { draft.suggestedTitle.ifEmpty { "随手拾起的记忆" } }
        val finalNote = voiceNote.trim().ifEmpty { draft.suggestedNote }
        var inheritedLocal = localImageUri
        var inheritedRemote = draft.remoteCoverImageUrl
        var imgSrc = if (localImageUri.isNotEmpty()) "相册原图" else draft.imageSourceLabel
        var visualKind = if (draft.category == MemoryCategoryConst.PICKUP) CardVisualKindConst.PICKUP_CODE else CardVisualKindConst.VOUCHER

        if (!draft.matchedRecentMemoryId.isNullOrEmpty()) {
            getMemoryById(draft.matchedRecentMemoryId)?.let { matched ->
                if (matched.memoryId !in relatedIds) relatedIds.add(0, matched.memoryId)
                if (inheritedLocal.isEmpty()) {
                    when {
                        matched.localImageUri.isNotEmpty() -> { inheritedLocal = matched.localImageUri; imgSrc = "关联刚拍照片" }
                        !matched.remoteImageUrl.isNullOrEmpty() -> { inheritedRemote = matched.remoteImageUrl; imgSrc = "关联刚拍照片" }
                        else -> { visualKind = matched.visualKind; imgSrc = "关联刚拍照片" }
                    }
                }
            }
        }

        val hasPhoto = inheritedLocal.isNotEmpty() || !inheritedRemote.isNullOrEmpty()
        val nowMs = System.currentTimeMillis()
        sweepExpiredMemories(nowMs)
        val temp = TemporalResolver.resolveFromText("$voiceNote $ocrText $title", nowMs)
        val eventAt = draft.eventAt ?: temp.eventAt
        val remindAt = draft.remindAt ?: temp.remindAt
        val expireAt = draft.expireArchiveAt ?: temp.expireArchiveAt ?: if (draft.isTemporary) {
            val ttlHours = if (draft.category == MemoryCategoryConst.PARKING) 24L else 72L
            Instant.ofEpochMilli(nowMs + ttlHours * HOUR_MS).toString()
        } else null
        val normalizedTitle = if (temp.eventAt != null) TemporalResolver.replaceRelativePhraseWithConcreteDate(finalTitle, temp, nowMs) else finalTitle

        var newCard = MemoryCard(
            memoryId = id, spaceId = targetSpaceId, spaceName = targetSpaceName, isSharedSpace = isShared,
            threadCount = 1, privacy = if (localOnly) "local_only" else "cloud",
            lifecycle = if (draft.isTemporary) "temp" else "active",
            category = draft.category, visualKind = visualKind,
            heroHeight = if (hasPhoto) 174 else 138,
            heroBgHex = if (localOnly) "#F3F4F6" else "#F2F4F8",
            heroAccentHex = if (localOnly) "#52525B" else "#141414",
            heroHeadline = draft.motivationTag.ifEmpty { normalizedTitle },
            heroSubline = if (localOnly) "仅存本机 · 不上云" else (finalLocation?.locationName ?: "AI 正在匹配配图…"),
            title = normalizedTitle, motivationTag = draft.motivationTag, userNote = finalNote,
            localImageUri = inheritedLocal, remoteImageUrl = inheritedRemote, imageSourceLabel = imgSrc,
            ocrText = ocrText.trim().ifEmpty { "$normalizedTitle ${finalLocation?.locationName.orEmpty()}" },
            urgencyBadge = if (localOnly) null else draft.urgencyBadge,
            location = finalLocation,
            relatedMemoryIds = relatedIds.takeIf { it.isNotEmpty() },
            aiFields = ExtractedFields(
                pickupOrVoucherCode = draft.extractedCode,
                phoneNumber = draft.extractedPhone,
                amountPaid = draft.extractedAmount,
                eventAt = eventAt, remindAt = remindAt, expireArchiveAt = expireAt,
                modelSource = draft.sourceBadge
            ),
            primaryActionLabel = when {
                localOnly -> "复制摘要"
                finalLocation != null -> "去导航"
                draft.extractedCode != null -> "复制码"
                else -> "设提醒"
            },
            secondaryActionLabel = "标记完成",
            syncVersion = nowMs, createdAtMs = nowMs,
            eventAt = eventAt, remindAt = remindAt, expireArchiveAt = expireAt,
            eventTimeRaw = draft.eventTimeRaw ?: temp.rawPhrase,
            capturedAt = capturedAt ?: resolvedLocation?.photoTakenAt,
            capturedTimeLabel = capturedTimeLabel,
            updatedAtLabel = capturedTimeLabel ?: "刚刚"
        )
        if (!localOnly && (eventAt != null || remindAt != null)) {
            newCard = newCard.copy(urgencyBadge = TemporalResolver.formatDynamicUrgencyBadge(newCard, nowMs))
        }
        memories.add(0, newCard)
        relatedIds.forEach { linkBidirectional(it, id) }
        touchSpaceVersion(targetSpaceId)
        val todoMask = if (localOnly) 0 else (PIPELINE_AI_ENRICH or (if (finalLocation != null) 0 else PIPELINE_GEO) or PIPELINE_SYNC)
        pipelineStates[id] = MemoryPipelineState(todoMask = todoMask, baseVersion = newCard.syncVersion)
        commit()
        return newCard
    }

    @Synchronized
    fun applyAsyncAiEnrichment(
        memoryId: String,
        draft: AiCaptureDraft,
        downloadedLocalUri: String = "",
        resolvedLocation: LocationContext? = null,
        expectedBaseVersion: Long? = null
    ): Boolean {
        val idx = memories.indexOfFirst { it.memoryId == memoryId }
        if (idx < 0) return false
        val target = memories[idx]
        if (target.lifecycle == "deleted") return false
        val pipe = pipelineStates[memoryId]
        if (expectedBaseVersion != null && pipe != null && pipe.baseVersion > expectedBaseVersion) return false

        var updated = target
        if (draft.suggestedTitle.isNotEmpty() && target.userFields?.title == null) {
            updated = updated.copy(title = draft.suggestedTitle)
        }
        if (draft.motivationTag.isNotEmpty()) {
            updated = updated.copy(motivationTag = draft.motivationTag, heroHeadline = draft.motivationTag)
        }
        val nextEventAt = draft.eventAt ?: updated.eventAt
        val nextRemindAt = draft.remindAt ?: updated.remindAt
        val nextExpireAt = draft.expireArchiveAt ?: updated.expireArchiveAt
        updated = updated.copy(
            eventAt = nextEventAt, remindAt = nextRemindAt, expireArchiveAt = nextExpireAt,
            eventTimeRaw = draft.eventTimeRaw ?: updated.eventTimeRaw
        )
        val urgency = if (nextEventAt != null || nextRemindAt != null) {
            TemporalResolver.formatDynamicUrgencyBadge(updated, System.currentTimeMillis())
        } else draft.urgencyBadge?.takeIf { it.isNotEmpty() } ?: updated.urgencyBadge
        updated = updated.copy(
            urgencyBadge = urgency,
            aiFields = (updated.aiFields ?: ExtractedFields()).copy(eventAt = nextEventAt, remindAt = nextRemindAt, expireArchiveAt = nextExpireAt)
        )
        if (downloadedLocalUri.isNotEmpty() && updated.localImageUri.isEmpty()) {
            updated = updated.copy(localImageUri = downloadedLocalUri, imageSourceLabel = draft.imageSourceLabel ?: "AI 联网配图", heroHeight = 176)
        } else if (!draft.remoteCoverImageUrl.isNullOrEmpty() && updated.localImageUri.isEmpty()) {
            updated = updated.copy(remoteImageUrl = draft.remoteCoverImageUrl, imageSourceLabel = draft.imageSourceLabel ?: "AI 联网配图", heroHeight = 176)
        }
        if (resolvedLocation != null) {
            updated = updated.copy(location = resolvedLocation, heroSubline = resolvedLocation.locationName)
        } else if (!draft.inferredLocationName.isNullOrEmpty()) {
            updated = updated.copy(
                location = LocationContext(draft.inferredLocationName, draft.inferredDistrict ?: "目标地点", source = "inferred", geofenceRadiusMeters = 500, geofenceEnabled = true),
                heroSubline = draft.inferredLocationName
            )
        } else if (updated.heroSubline == "AI 正在匹配配图…") {
            updated = updated.copy(heroSubline = draft.scenarioLabel.ifEmpty { updated.spaceName })
        }
        updated = updated.copy(syncVersion = System.currentTimeMillis())
        memories[idx] = updated
        if (!draft.matchedRecentMemoryId.isNullOrEmpty()) linkBidirectional(memoryId, draft.matchedRecentMemoryId)
        touchSpaceVersion(updated.spaceId)
        if (pipe != null) {
            pipelineStates[memoryId] = pipe.copy(
                todoMask = pipe.todoMask and (PIPELINE_AI_ENRICH or PIPELINE_GEO).inv(),
                failedMask = pipe.failedMask and (PIPELINE_AI_ENRICH or PIPELINE_GEO).inv(),
                retryAfterMs = 0L,
                baseVersion = updated.syncVersion
            )
        }
        commit()
        return true
    }

    @Synchronized
    fun clearPendingEnrichmentSubline(memoryId: String) {
        val idx = memories.indexOfFirst { it.memoryId == memoryId }
        if (idx < 0 || memories[idx].lifecycle == "deleted") return
        val cur = memories[idx]
        if (cur.heroSubline == "AI 正在匹配配图…") {
            memories[idx] = cur.copy(heroSubline = cur.location?.locationName ?: cur.spaceName, syncVersion = System.currentTimeMillis())
        }
        val pipe = pipelineStates[memoryId] ?: MemoryPipelineState()
        pipelineStates[memoryId] = pipe.copy(
            todoMask = pipe.todoMask or PIPELINE_AI_ENRICH,
            failedMask = pipe.failedMask or PIPELINE_AI_ENRICH,
            retryAfterMs = System.currentTimeMillis() + 60_000L
        )
        commit()
    }

    @Synchronized
    fun updateReminder(memoryId: String, labelOrDate: String): String {
        val idx = memories.indexOfFirst { it.memoryId == memoryId }
        if (idx < 0 || memories[idx].lifecycle == "deleted") return labelOrDate
        val target = memories[idx]
        val nowMs = System.currentTimeMillis()
        val resolved = TemporalResolver.resolveFromText(labelOrDate, nowMs, target.eventAt)
        return if (resolved.remindAt != null || resolved.eventAt != null) {
            val nextRemind = resolved.remindAt ?: resolved.eventAt
            val nextEvent = target.eventAt ?: resolved.eventAt
            val nextExpire = resolved.expireArchiveAt ?: target.expireArchiveAt
            var updated = target.copy(
                remindAt = nextRemind, eventAt = nextEvent, expireArchiveAt = nextExpire,
                aiFields = (target.aiFields ?: ExtractedFields()).copy(eventAt = nextEvent, remindAt = nextRemind, expireArchiveAt = nextExpire),
                syncVersion = nowMs
            )
            val formatted = TemporalResolver.formatShortEventDate(nextRemind ?: nextEvent ?: labelOrDate, nowMs)
            updated = updated.copy(urgencyBadge = TemporalResolver.formatDynamicUrgencyBadge(updated, nowMs) ?: formatted)
            memories[idx] = updated
            commit()
            formatted
        } else {
            memories[idx] = target.copy(urgencyBadge = labelOrDate, syncVersion = nowMs)
            commit()
            labelOrDate
        }
    }

    @Synchronized
    fun toggleGeofence(memoryId: String): Boolean {
        val idx = memories.indexOfFirst { it.memoryId == memoryId }
        if (idx < 0) return false
        val loc = memories[idx].location ?: return false
        val next = !loc.geofenceEnabled
        memories[idx] = memories[idx].copy(location = loc.copy(geofenceEnabled = next), syncVersion = System.currentTimeMillis())
        commit()
        return next
    }

    @Synchronized
    fun archiveMemory(memoryId: String) {
        val idx = memories.indexOfFirst { it.memoryId == memoryId }
        if (idx >= 0) {
            memories[idx] = memories[idx].copy(lifecycle = "archived", syncVersion = System.currentTimeMillis())
            touchSpaceVersion(memories[idx].spaceId)
            commit()
        }
    }

    @Synchronized
    fun deleteMemory(memoryId: String) {
        val idx = memories.indexOfFirst { it.memoryId == memoryId }
        if (idx >= 0) {
            memories[idx] = memories[idx].copy(lifecycle = MemoryLifecycleConst.DELETED, syncVersion = System.currentTimeMillis())
            MemorySearchIndex.evict(memoryId)
            touchSpaceVersion(memories[idx].spaceId)
            commit()
        }
    }
}
