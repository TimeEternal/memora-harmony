package com.timeeternal.memora.services.engine

import androidx.compose.runtime.Immutable
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.model.MemoryCategoryConst
import com.timeeternal.memora.model.MemoryLifecycleConst
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.math.roundToInt

enum class RecallMatchKind(val iconPrefix: String) {
    FILTER("✦"),
    DEADLINE("⏰"),
    PARKING("🅿"),
    CODE_VOUCHER("🔑"),
    LEXICAL("✦"),
    PINYIN("拼"),
    SEMANTIC("◈")
}

@Immutable
data class ScoredRecallCandidate(
    val card: MemoryCard,
    val score: Double,
    val matchPercent: Int,
    val matchSource: String,
    val matchedExcerpt: String,
    val isSemantic: Boolean = false,
    val matchKind: RecallMatchKind = if (isSemantic) RecallMatchKind.SEMANTIC else RecallMatchKind.LEXICAL
) {
    val accessibleMatchLabel: String
        get() = when {
            isSemantic -> "${RecallMatchKind.SEMANTIC.iconPrefix} $matchSource · 补充"
            matchSource.isEmpty() -> ""
            else -> "${matchKind.iconPrefix} $matchSource"
        }
}

@Immutable
data class SmartSearchAnswer(
    val headline: String,
    val detail: String,
    val matchedCards: List<MemoryCard>,
    val candidates: List<ScoredRecallCandidate>,
    val isHighConfidence: Boolean,
    val activeFilters: List<String> = emptyList()
)

/**
 * Pre-folded search document for a [MemoryCard] at a specific [syncVersion].
 * Eliminates 5x per-card CJK/Unicode folding & string concatenation on every search keystroke.
 */
data class CompiledMemoryDoc(
    val memoryId: String,
    val syncVersion: Long,
    val titleNoteRaw: String,
    val locationRaw: String,
    val tagsRaw: String,
    val ocrRaw: String,
    val combinedSearchRaw: String,
    val spaceNameFold: String,
    val titleNoteFold: String,
    val locationFold: String,
    val tagsFold: String,
    val ocrFold: String,
    val combinedSearchFold: String
)

object MemorySearchIndex {
    private const val MAX_INDEX_ENTRIES = 512

    private val docCache = object : LinkedHashMap<String, CompiledMemoryDoc>(64, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, CompiledMemoryDoc>?): Boolean =
            size > MAX_INDEX_ENTRIES
    }

    fun compile(card: MemoryCard): CompiledMemoryDoc {
        synchronized(docCache) {
            val cached = docCache[card.memoryId]
            if (cached != null && cached.syncVersion == card.syncVersion) {
                return cached
            }
        }

        val titleNoteRaw = "${card.title} ${card.userNote}".trim()
        val loc = card.location
        val locationRaw = "${loc?.locationName.orEmpty()} ${loc?.businessDistrict.orEmpty()} ${loc?.fullAddress.orEmpty()} ${card.spaceName}".trim()
        val ai = card.aiFields
        val tagsRaw = buildString {
            ai?.implicitTags?.takeIf { it.isNotEmpty() }?.joinTo(this, separator = " ")
            if (!ai?.amountPaid.isNullOrEmpty()) {
                if (isNotEmpty()) append(' ')
                append(ai!!.amountPaid)
            }
            if (!ai?.pickupOrVoucherCode.isNullOrEmpty()) {
                if (isNotEmpty()) append(' ')
                append(ai!!.pickupOrVoucherCode)
            }
            if (!ai?.phoneNumber.isNullOrEmpty()) {
                if (isNotEmpty()) append(' ')
                append(ai!!.phoneNumber)
            }
            if (!card.capturedTimeLabel.isNullOrEmpty()) {
                if (isNotEmpty()) append(' ')
                append(card.capturedTimeLabel)
            }
        }
        val ocrRaw = card.ocrText
        val combinedSearchRaw = "$titleNoteRaw $ocrRaw $locationRaw $tagsRaw".trim()

        val spaceNameFold = TextSearchToolkit.foldTextWithOffsets(card.spaceName).folded
        val titleNoteFold = TextSearchToolkit.foldTextWithOffsets(titleNoteRaw).folded
        val locationFold = TextSearchToolkit.foldTextWithOffsets(locationRaw).folded
        val tagsFold = TextSearchToolkit.foldTextWithOffsets(tagsRaw).folded
        val ocrFold = TextSearchToolkit.foldTextWithOffsets(ocrRaw).folded
        val combinedSearchFold = "$titleNoteFold $ocrFold $locationFold $tagsFold".trim()

        val compiled = CompiledMemoryDoc(
            memoryId = card.memoryId,
            syncVersion = card.syncVersion,
            titleNoteRaw = titleNoteRaw,
            locationRaw = locationRaw,
            tagsRaw = tagsRaw,
            ocrRaw = ocrRaw,
            combinedSearchRaw = combinedSearchRaw,
            spaceNameFold = spaceNameFold,
            titleNoteFold = titleNoteFold,
            locationFold = locationFold,
            tagsFold = tagsFold,
            ocrFold = ocrFold,
            combinedSearchFold = combinedSearchFold
        )
        synchronized(docCache) {
            docCache[card.memoryId] = compiled
        }
        return compiled
    }

    fun evict(memoryId: String) {
        synchronized(docCache) {
            docCache.remove(memoryId)
        }
    }

    fun clear() {
        synchronized(docCache) {
            docCache.clear()
        }
    }

    fun size(): Int = synchronized(docCache) { docCache.size }
}

/**
 * Pluggable domain intent strategy for high-precision recall scenarios
 * (deadlines, parking slots, pickup/voucher codes, custom domain cards).
 */
interface RecallIntentStrategy {
    val id: String
    fun matches(foldedQuery: String): Boolean
    fun evaluate(
        pool: List<MemoryCard>,
        effectiveQuery: String,
        foldedQuery: String,
        activeFilters: List<String>
    ): SmartSearchAnswer?
}

private data class ScoredCard(
    val card: MemoryCard,
    val score: Double,
    val tier: Int,
    val archivedPenalty: Int,
    val frecency: Double,
    val matchSource: String,
    val matchedExcerpt: String,
    val matchKind: RecallMatchKind
)

private val EXPLICIT_SAVE_VERBS = listOf("帮我记", "记一下", "记住", "记下来", "存一下", "保存", "提醒我", "别忘了", "记得", "记个")
private val EXPLICIT_ASK_VERBS = listOf("帮我找", "帮我查", "找一下", "查一下", "搜一下", "翻一下", "看看我", "找找", "查查", "搜搜")
private val EXPLICIT_QUESTIONS = listOf(
    "？", "?", "在哪", "哪里", "停哪", "叫什么", "是什么", "多少钱", "多少",
    "几个", "有哪些", "什么时候", "几点", "哪家", "怎么去", "有没有", "是不是",
    "快到期", "快过期", "到期了吗", "过保了吗"
)
private val PAST_ANCHORS = listOf("上次", "之前", "上个月", "去年", "存的", "收藏的")
private val NEW_FACT_KEYWORDS = listOf("停在", "很好吃", "太好吃", "明天去", "后天去", "周末去", "周五去", "想去", "想吃")
private val BARE_RECALL_TERMS = listOf("取件码", "快递码", "停车位", "车位", "券码")
private val DEADLINE_KEYWORDS = listOf("到期", "快过", "截止", "预约", "待办", "提醒", "复查")
private val PARKING_KEYWORDS = listOf("车停", "车位", "停车", "找车")
private val CODE_VOUCHER_KEYWORDS = listOf("取件码", "快递码", "券码", "核销码")
private val DEADLINE_CATEGORIES = setOf(
    MemoryCategoryConst.COUPON,
    MemoryCategoryConst.NOTICE,
    MemoryCategoryConst.MEDICAL,
    MemoryCategoryConst.TICKET
)
private val STOP_WORDS = listOf(
    "朋友", "推荐", "那家", "什么", "叫什么", "有哪些", "多少钱", "多少", "在哪", "哪里",
    "时候", "事情", "之前", "我的", "我", "的", "了", "吗", "呢", "？", "?", "，", "。"
)
private val SYNONYM_MAP = mapOf(
    "烧烤" to listOf("烧肉", "烤肉", "炭火"),
    "烤肉" to listOf("烧肉", "炭火"),
    "杭州" to listOf("西湖", "上城", "拱墅"),
    "吃饭" to listOf("聚餐", "烧肉", "餐厅", "双人餐"),
    "聚会" to listOf("聚餐", "包间"),
    "快递" to listOf("取件", "驿站", "菜鸟"),
    "桌子" to listOf("书桌", "原木", "家具"),
    "装修" to listOf("书桌", "家居", "物业"),
    "多少钱" to listOf("198", "实付", "元", "¥")
)
private val PICKUP_CODE_REGEX = Regex("\\b\\d{1,3}-\\d{1,3}-\\d{2,5}\\b")
private val PARKING_SLOT_REGEX = Regex("[bf负][1-4层]?\\s*[-—·]?\\s*[a-z区]?\\s*\\d{2,4}", RegexOption.IGNORE_CASE)
private val WHITESPACE_REGEX = Regex("\\s+")

/**
 * Natural-language voice intent classifier (SAVE vs ASK) and hybrid recall ranker.
 * 1:1 parity with HarmonyOS MemoryRecallEngine.ets.
 */
object MemoryRecallEngine {
    private val customStrategies = CopyOnWriteArrayList<RecallIntentStrategy>()

    private val builtInStrategies: List<RecallIntentStrategy> = listOf(
        object : RecallIntentStrategy {
            override val id: String = "deadline"
            override fun matches(foldedQuery: String): Boolean = containsAny(foldedQuery, DEADLINE_KEYWORDS)
            override fun evaluate(
                pool: List<MemoryCard>,
                effectiveQuery: String,
                foldedQuery: String,
                activeFilters: List<String>
            ): SmartSearchAnswer? {
                val dueCards = pool.filter {
                    !it.urgencyBadge.isNullOrEmpty() || it.category in DEADLINE_CATEGORIES
                }
                if (dueCards.isEmpty()) return null
                val titles = dueCards.take(2).joinToString("、") { "《${it.title}》(${it.urgencyBadge ?: "待处理"})" }
                return SmartSearchAnswer(
                    headline = "为你找到 ${dueCards.size} 条临近待处理记忆",
                    detail = "最紧迫的是 $titles，建议优先处理。",
                    matchedCards = dueCards,
                    candidates = buildSequentialCandidates(
                        cards = dueCards,
                        baseScore = 12.0,
                        scoreStep = 2.0,
                        basePct = 96,
                        pctStep = 9,
                        minPct = 68,
                        matchSource = "期限提醒",
                        matchKind = RecallMatchKind.DEADLINE,
                        query = effectiveQuery
                    ),
                    isHighConfidence = dueCards.size == 1,
                    activeFilters = activeFilters
                )
            }
        },
        object : RecallIntentStrategy {
            override val id: String = "parking"
            override fun matches(foldedQuery: String): Boolean = containsAny(foldedQuery, PARKING_KEYWORDS)
            override fun evaluate(
                pool: List<MemoryCard>,
                effectiveQuery: String,
                foldedQuery: String,
                activeFilters: List<String>
            ): SmartSearchAnswer? {
                val parkCards = pool.filter {
                    it.category == MemoryCategoryConst.PARKING || it.title.contains("车位") || it.userNote.contains("停车")
                }
                if (parkCards.isEmpty()) return null
                val latest = parkCards.first()
                return SmartSearchAnswer(
                    headline = "最近停车记录：${latest.title}",
                    detail = if (latest.location != null) "位于 ${latest.location.locationName} · ${latest.userNote}" else latest.userNote,
                    matchedCards = parkCards,
                    candidates = buildSequentialCandidates(
                        cards = parkCards,
                        baseScore = 15.0,
                        scoreStep = 3.0,
                        basePct = 98,
                        pctStep = 10,
                        minPct = 72,
                        matchSource = "停车定位",
                        matchKind = RecallMatchKind.PARKING,
                        query = effectiveQuery
                    ),
                    isHighConfidence = true,
                    activeFilters = activeFilters
                )
            }
        },
        object : RecallIntentStrategy {
            override val id: String = "code_voucher"
            override fun matches(foldedQuery: String): Boolean = containsAny(foldedQuery, CODE_VOUCHER_KEYWORDS)
            override fun evaluate(
                pool: List<MemoryCard>,
                effectiveQuery: String,
                foldedQuery: String,
                activeFilters: List<String>
            ): SmartSearchAnswer? {
                val wantsVoucher = foldedQuery.contains("券码") || foldedQuery.contains("核销")
                val codeCards = pool.filter { m ->
                    if (m.category == MemoryCategoryConst.PARKING) return@filter false
                    val hasCode = !m.aiFields?.pickupOrVoucherCode.isNullOrEmpty()
                    if (wantsVoucher) {
                        m.category == MemoryCategoryConst.COUPON || (hasCode && m.category != MemoryCategoryConst.PICKUP)
                    } else {
                        m.category == MemoryCategoryConst.PICKUP || hasCode
                    }
                }.sortedWith(
                    compareByDescending<MemoryCard> { m ->
                        if (wantsVoucher) {
                            if (m.category == MemoryCategoryConst.COUPON) 1 else 0
                        } else {
                            if (m.category == MemoryCategoryConst.PICKUP) 1 else 0
                        }
                    }.thenByDescending { it.syncVersion }
                )
                if (codeCards.isEmpty()) return null
                val primary = codeCards.first()
                val code = primary.aiFields?.pickupOrVoucherCode
                val codeSuffix = if (!code.isNullOrEmpty()) "：$code" else ""
                val placeDetail = primary.location?.locationName?.let { "地点：$it · " }.orEmpty()
                return SmartSearchAnswer(
                    headline = "凭证号码（${primary.title}）$codeSuffix",
                    detail = "$placeDetail${primary.userNote}",
                    matchedCards = codeCards,
                    candidates = buildSequentialCandidates(
                        cards = codeCards,
                        baseScore = 16.0,
                        scoreStep = 3.0,
                        basePct = 98,
                        pctStep = 9,
                        minPct = 72,
                        matchSource = "凭证取件",
                        matchKind = RecallMatchKind.CODE_VOUCHER,
                        query = effectiveQuery
                    ),
                    isHighConfidence = codeCards.size == 1 || primary.category == MemoryCategoryConst.PICKUP,
                    activeFilters = activeFilters
                )
            }
        }
    )

    fun registerStrategy(strategy: RecallIntentStrategy) {
        customStrategies.removeAll { it.id == strategy.id }
        customStrategies.add(0, strategy)
    }

    fun unregisterStrategy(strategyId: String) {
        customStrategies.removeAll { it.id == strategyId }
    }

    private fun containsAny(text: String, keywords: List<String>): Boolean =
        keywords.any { text.contains(it) }

    fun buildSequentialCandidates(
        cards: List<MemoryCard>,
        baseScore: Double,
        scoreStep: Double,
        basePct: Int,
        pctStep: Int,
        minPct: Int,
        matchSource: String,
        matchKind: RecallMatchKind,
        query: String
    ): List<ScoredRecallCandidate> = cards.mapIndexed { i, card ->
        val preview = card.userNote.ifEmpty { card.ocrText }
        val excerpt = TextSearchToolkit.buildHighlightedExcerpt(preview, query, 56).excerpt
        ScoredRecallCandidate(
            card = card,
            score = baseScore - i * scoreStep,
            matchPercent = maxOf(minPct, basePct - i * pctStep),
            matchSource = matchSource,
            matchedExcerpt = excerpt,
            matchKind = matchKind
        )
    }

    private fun filterByParsedQuery(
        allMemories: List<MemoryCard>,
        parsed: ParsedSearchQuery,
        nowMs: Long
    ): List<MemoryCard> {
        val spaceHintFold = if (parsed.spaceHint.isNotEmpty()) {
            TextSearchToolkit.foldTextWithOffsets(parsed.spaceHint).folded
        } else ""
        return allMemories.filter { m ->
            if (m.lifecycle == MemoryLifecycleConst.DELETED) return@filter false
            if (m.lifecycle == MemoryLifecycleConst.ARCHIVED && !parsed.includeArchived) return@filter false
            if (parsed.category.isNotEmpty() && m.category != parsed.category) return@filter false
            if (parsed.privacyFilter.isNotEmpty() && m.privacy != parsed.privacyFilter) return@filter false
            if (spaceHintFold.isNotEmpty()) {
                val doc = MemorySearchIndex.compile(m)
                if (!doc.spaceNameFold.contains(spaceHintFold)) return@filter false
            }
            TextSearchToolkit.matchesTimeWindow(m, parsed.afterMs, parsed.beforeMs, nowMs)
        }
    }

    fun classifyVoiceIntent(sentence: String): String {
        val q = sentence.trim().lowercase()
        if (q.isEmpty()) return "save"
        if (containsAny(q, EXPLICIT_SAVE_VERBS)) return "save"
        if (containsAny(q, EXPLICIT_ASK_VERBS)) return "ask"
        if (containsAny(q, EXPLICIT_QUESTIONS)) return "ask"

        val hasPastAnchor = containsAny(q, PAST_ANCHORS)
        val hasNewFact = PICKUP_CODE_REGEX.containsMatchIn(q) ||
            PARKING_SLOT_REGEX.containsMatchIn(q) ||
            containsAny(q, NEW_FACT_KEYWORDS)

        if (hasPastAnchor && !hasNewFact) return "ask"
        if (q in BARE_RECALL_TERMS && !hasNewFact) return "ask"
        return "save"
    }

    fun mergeRecallCandidates(
        lexical: List<ScoredRecallCandidate>,
        semantic: List<ScoredRecallCandidate>,
        maxExtra: Int = 8
    ): List<ScoredRecallCandidate> {
        if (semantic.isEmpty() || maxExtra <= 0) return lexical.toList()
        val seen = lexical.mapTo(mutableSetOf()) { it.card.memoryId }
        val merged = lexical.toMutableList()
        var added = 0
        for (cand in semantic) {
            if (!seen.add(cand.card.memoryId)) continue
            merged.add(cand.copy(isSemantic = true, matchKind = RecallMatchKind.SEMANTIC))
            added++
            if (added >= maxExtra) break
        }
        return merged
    }

    fun smartSearchMemories(
        query: String,
        allMemories: List<MemoryCard>,
        frecencyMap: Map<String, Double>? = null
    ): SmartSearchAnswer? {
        val rawTrimmed = query.trim()
        if (rawTrimmed.isEmpty()) return null

        val nowMs = System.currentTimeMillis()
        val parsed = TextSearchToolkit.parseSearchQuery(rawTrimmed, nowMs)
        if (parsed.conflict) return null

        val pool = filterByParsedQuery(allMemories, parsed, nowMs)
        if (pool.isEmpty()) return null

        val effectiveQuery = parsed.freeText.trim()
        val qFold = TextSearchToolkit.foldTextWithOffsets(effectiveQuery).folded

        // Filter-only query
        if (qFold.isEmpty()) {
            val sortedPool = pool.sortedWith(
                compareBy<MemoryCard> { if (it.lifecycle == MemoryLifecycleConst.ARCHIVED) 1 else 0 }
                    .thenByDescending { frecencyMap?.get(it.memoryId) ?: 0.0 }
                    .thenByDescending { it.syncVersion }
            )
            val filterDesc = parsed.activeFilters.joinToString(" · ")
            return SmartSearchAnswer(
                headline = "按条件筛选到 ${sortedPool.size} 条记忆",
                detail = if (filterDesc.isNotEmpty()) "已应用：$filterDesc" else "共 ${sortedPool.size} 条相关记忆。",
                matchedCards = sortedPool,
                candidates = buildSequentialCandidates(
                    cards = sortedPool,
                    baseScore = 10.0,
                    scoreStep = 1.0,
                    basePct = 92,
                    pctStep = 5,
                    minPct = 60,
                    matchSource = "筛选命中",
                    matchKind = RecallMatchKind.FILTER,
                    query = ""
                ),
                isHighConfidence = sortedPool.size == 1,
                activeFilters = parsed.activeFilters
            )
        }

        // Dispatch through registered custom + built-in recall strategies
        for (strategy in customStrategies) {
            if (strategy.matches(qFold)) {
                strategy.evaluate(pool, effectiveQuery, qFold, parsed.activeFilters)?.let { return it }
            }
        }
        for (strategy in builtInStrategies) {
            if (strategy.matches(qFold)) {
                strategy.evaluate(pool, effectiveQuery, qFold, parsed.activeFilters)?.let { return it }
            }
        }

        // Fallback: Tiered pre-folded lexical + bigram + synonym + Pinyin ranking
        val finalTerms = expandQueryTerms(qFold)
        val scored = ArrayList<ScoredCard>(minOf(pool.size, 16))

        for (m in pool) {
            val doc = MemorySearchIndex.compile(m)
            var score = 0.0
            var tier = 3
            var matchSource = "图片文字 OCR"
            var matchKind = RecallMatchKind.LEXICAL
            var excerptSource = m.userNote.ifEmpty { doc.ocrRaw }

            when {
                doc.titleNoteFold.contains(qFold) -> {
                    score += 24; tier = 0; matchSource = "标题与备注"; excerptSource = m.userNote.ifEmpty { m.title }
                }
                doc.locationFold.contains(qFold) -> {
                    score += 18; tier = 1; matchSource = "位置地点"; excerptSource = doc.locationRaw
                }
                doc.tagsFold.contains(qFold) -> {
                    score += 16; tier = 1; matchSource = "标签与凭证"; excerptSource = doc.tagsRaw
                }
                doc.ocrFold.contains(qFold) -> {
                    score += 14; tier = 2; matchSource = "图片文字 OCR"; excerptSource = doc.ocrRaw
                }
            }

            for (term in finalTerms) {
                val weight = if (term.length >= 2) 3.0 else 1.0
                when {
                    doc.titleNoteFold.contains(term) -> {
                        score += weight * 2
                        if (tier > 0) {
                            tier = 0; matchSource = "标题与备注"; excerptSource = m.userNote.ifEmpty { m.title }
                        }
                    }
                    doc.locationFold.contains(term) -> {
                        score += weight * 1.5
                        if (tier > 1) {
                            tier = 1; matchSource = "位置地点"; excerptSource = doc.locationRaw
                        }
                    }
                    doc.tagsFold.contains(term) -> {
                        score += weight * 1.4
                        if (tier > 1) {
                            tier = 1; matchSource = "标签与凭证"; excerptSource = doc.tagsRaw
                        }
                    }
                    doc.ocrFold.contains(term) -> {
                        score += weight
                        if (tier > 2) {
                            tier = 2; matchSource = "图片文字 OCR"; excerptSource = doc.ocrRaw
                        }
                    }
                }
            }

            if (score == 0.0) {
                val pyTitle = TextSearchToolkit.matchPinyinQuery(m.title, effectiveQuery)
                val pyLoc = if (pyTitle.matched) pyTitle else TextSearchToolkit.matchPinyinQuery(doc.locationRaw, effectiveQuery)
                val pyNote = if (pyTitle.matched || pyLoc.matched) pyLoc else TextSearchToolkit.matchPinyinQuery(m.userNote, effectiveQuery)
                if (pyTitle.matched || pyLoc.matched || pyNote.matched) {
                    val rank = when {
                        pyTitle.matched -> pyTitle.rank
                        pyLoc.matched -> pyLoc.rank
                        else -> pyNote.rank
                    }
                    score = maxOf(4.0, (10 - rank * 2).toDouble())
                    tier = if (pyTitle.matched) 0 else 1
                    matchSource = "拼音首字母"
                    matchKind = RecallMatchKind.PINYIN
                    excerptSource = when {
                        pyTitle.matched -> m.title
                        pyLoc.matched -> doc.locationRaw
                        else -> m.userNote
                    }
                }
            }

            if (score > 0.0) {
                val ex = TextSearchToolkit.buildHighlightedExcerpt(excerptSource, effectiveQuery, 64)
                val frec = frecencyMap?.get(m.memoryId) ?: 0.0
                scored.add(
                    ScoredCard(
                        card = m,
                        score = score,
                        tier = tier,
                        archivedPenalty = if (m.lifecycle == MemoryLifecycleConst.ARCHIVED) 1 else 0,
                        frecency = frec,
                        matchSource = matchSource,
                        matchedExcerpt = ex.excerpt,
                        matchKind = matchKind
                    )
                )
            }
        }

        if (scored.isEmpty()) return null

        scored.sortWith(
            compareBy<ScoredCard> { it.archivedPenalty }
                .thenBy { it.tier }
                .thenByDescending { it.score }
                .thenByDescending { it.frecency }
                .thenByDescending { it.card.syncVersion }
        )

        val matched = scored.map { it.card }
        val maxScore = scored.first().score
        val secondScore = if (scored.size > 1) scored[1].score else 0.0
        val candidates = scored.map { s ->
            val pct = ((s.score / maxOf(maxScore, 1.0)) * 96).roundToInt().coerceIn(55, 99)
            ScoredRecallCandidate(
                card = s.card,
                score = s.score,
                matchPercent = pct,
                matchSource = s.matchSource,
                matchedExcerpt = s.matchedExcerpt,
                matchKind = s.matchKind
            )
        }
        val isHighConf = scored.size == 1 || (maxScore >= 12.0 && maxScore >= secondScore + 5.0)
        val top = matched.first()
        val locBit = top.location?.let { "，位置在 ${it.locationName}" }.orEmpty()
        val codeBit = top.aiFields?.pickupOrVoucherCode?.let { "（码：$it）" }.orEmpty()
        val amountBit = top.aiFields?.amountPaid?.let { "（实付 $it）" }.orEmpty()

        return SmartSearchAnswer(
            headline = "最匹配：《${top.title}》$codeBit$amountBit",
            detail = "你的备注：“${top.userNote}”$locBit。共找到 ${matched.size} 条相关记忆。",
            matchedCards = matched,
            candidates = candidates,
            isHighConfidence = isHighConf,
            activeFilters = parsed.activeFilters
        )
    }

    private fun expandQueryTerms(qLower: String): List<String> {
        var stripped = qLower
        for (sw in STOP_WORDS) stripped = stripped.replace(sw, " ")
        val baseTokens = stripped.split(WHITESPACE_REGEX).filter { it.isNotEmpty() }
        val seen = LinkedHashSet<String>(baseTokens.size * 3)
        for (tok in baseTokens) {
            seen.add(tok)
            SYNONYM_MAP[tok]?.let { seen.addAll(it) }
            if (tok.length >= 3) {
                for (j in 0 until tok.length - 1) {
                    val bigram = tok.substring(j, j + 2)
                    seen.add(bigram)
                    SYNONYM_MAP[bigram]?.let { seen.addAll(it) }
                }
            }
        }
        return seen.toList()
    }
}
