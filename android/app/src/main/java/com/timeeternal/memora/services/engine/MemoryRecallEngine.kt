package com.timeeternal.memora.services.engine

import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.model.MemoryCategoryConst
import kotlin.math.roundToInt

data class ScoredRecallCandidate(
    val card: MemoryCard,
    val score: Double,
    val matchPercent: Int,
    val matchSource: String,
    val matchedExcerpt: String,
    val isSemantic: Boolean = false
)

data class SmartSearchAnswer(
    val headline: String,
    val detail: String,
    val matchedCards: List<MemoryCard>,
    val candidates: List<ScoredRecallCandidate>,
    val isHighConfidence: Boolean,
    val activeFilters: List<String> = emptyList()
)

private data class ScoredCard(
    val card: MemoryCard,
    val score: Double,
    val tier: Int,
    val archivedPenalty: Int,
    val frecency: Double,
    val matchSource: String,
    val matchedExcerpt: String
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
private val BARE_RECALL_TERMS = listOf("取件码", "快递码", "停车位", "车位")
private val DEADLINE_KEYWORDS = listOf("到期", "快过", "截止", "预约", "待办", "提醒", "复查")
private val PARKING_KEYWORDS = listOf("车停", "车位", "停车", "找车")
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

/**
 * Natural-language voice intent classifier (SAVE vs ASK) and hybrid recall ranker.
 * 1:1 parity with HarmonyOS MemoryRecallEngine.ets.
 */
object MemoryRecallEngine {
    private fun containsAny(text: String, keywords: List<String>): Boolean =
        keywords.any { text.contains(it) }

    private fun buildSequentialCandidates(
        cards: List<MemoryCard>,
        baseScore: Double,
        scoreStep: Double,
        basePct: Int,
        pctStep: Int,
        minPct: Int,
        matchSource: String,
        query: String
    ): List<ScoredRecallCandidate> = cards.mapIndexed { i, card ->
        val preview = card.userNote.ifEmpty { card.ocrText }
        val excerpt = TextSearchToolkit.buildHighlightedExcerpt(preview, query, 56).excerpt
        ScoredRecallCandidate(
            card = card,
            score = baseScore - i * scoreStep,
            matchPercent = maxOf(minPct, basePct - i * pctStep),
            matchSource = matchSource,
            matchedExcerpt = excerpt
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
            if (m.lifecycle == "deleted") return@filter false
            if (m.lifecycle == "archived" && !parsed.includeArchived) return@filter false
            if (parsed.category.isNotEmpty() && m.category != parsed.category) return@filter false
            if (parsed.privacyFilter.isNotEmpty() && m.privacy != parsed.privacyFilter) return@filter false
            if (spaceHintFold.isNotEmpty()) {
                val spFold = TextSearchToolkit.foldTextWithOffsets(m.spaceName).folded
                if (!spFold.contains(spaceHintFold)) return@filter false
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
            merged.add(cand.copy(isSemantic = true))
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
                compareBy<MemoryCard> { if (it.lifecycle == "archived") 1 else 0 }
                    .thenByDescending { frecencyMap?.get(it.memoryId) ?: 0.0 }
                    .thenByDescending { it.syncVersion }
            )
            val filterDesc = parsed.activeFilters.joinToString(" · ")
            return SmartSearchAnswer(
                headline = "按条件筛选到 ${sortedPool.size} 条记忆",
                detail = if (filterDesc.isNotEmpty()) "已应用：$filterDesc" else "共 ${sortedPool.size} 条相关记忆。",
                matchedCards = sortedPool,
                candidates = buildSequentialCandidates(sortedPool, 10.0, 1.0, 92, 5, 60, "筛选命中", ""),
                isHighConfidence = sortedPool.size == 1,
                activeFilters = parsed.activeFilters
            )
        }

        // Intent A: Deadlines / expiring
        if (containsAny(qFold, DEADLINE_KEYWORDS)) {
            val dueCards = pool.filter {
                !it.urgencyBadge.isNullOrEmpty() ||
                    it.category in listOf(
                        MemoryCategoryConst.COUPON,
                        MemoryCategoryConst.NOTICE,
                        MemoryCategoryConst.MEDICAL,
                        MemoryCategoryConst.TICKET
                    )
            }
            if (dueCards.isNotEmpty()) {
                val titles = dueCards.take(2).joinToString("、") { "《${it.title}》(${it.urgencyBadge ?: "待处理"})" }
                return SmartSearchAnswer(
                    headline = "为你找到 ${dueCards.size} 条临近待处理记忆",
                    detail = "最紧迫的是 $titles，建议优先处理。",
                    matchedCards = dueCards,
                    candidates = buildSequentialCandidates(dueCards, 12.0, 2.0, 96, 9, 68, "期限提醒", effectiveQuery),
                    isHighConfidence = dueCards.size == 1,
                    activeFilters = parsed.activeFilters
                )
            }
        }

        // Intent B: Parking
        if (containsAny(qFold, PARKING_KEYWORDS)) {
            val parkCards = pool.filter {
                it.category == MemoryCategoryConst.PARKING || it.title.contains("车位") || it.userNote.contains("停车")
            }
            if (parkCards.isNotEmpty()) {
                val latest = parkCards.first()
                return SmartSearchAnswer(
                    headline = "最近停车记录：${latest.title}",
                    detail = if (latest.location != null) "位于 ${latest.location.locationName} · ${latest.userNote}" else latest.userNote,
                    matchedCards = parkCards,
                    candidates = buildSequentialCandidates(parkCards, 15.0, 3.0, 98, 10, 72, "停车定位", effectiveQuery),
                    isHighConfidence = true,
                    activeFilters = parsed.activeFilters
                )
            }
        }

        // Intent C: Tiered OCR-space-tolerant folding + bigrams + synonyms + Pinyin
        val finalTerms = expandQueryTerms(qFold)
        val scored = mutableListOf<ScoredCard>()

        for (m in pool) {
            val titleNoteRaw = "${m.title} ${m.userNote}".trim()
            val locationRaw = "${m.location?.locationName.orEmpty()} ${m.location?.businessDistrict.orEmpty()} ${m.location?.fullAddress.orEmpty()} ${m.spaceName}".trim()
            val tagsRaw = listOf(
                m.aiFields?.implicitTags?.joinToString(" ").orEmpty(),
                m.aiFields?.amountPaid.orEmpty(),
                m.aiFields?.pickupOrVoucherCode.orEmpty(),
                m.aiFields?.phoneNumber.orEmpty(),
                m.capturedTimeLabel.orEmpty()
            ).joinToString(" ").trim()
            val ocrRaw = m.ocrText

            val titleNoteFold = TextSearchToolkit.foldTextWithOffsets(titleNoteRaw).folded
            val locationFold = TextSearchToolkit.foldTextWithOffsets(locationRaw).folded
            val tagsFold = TextSearchToolkit.foldTextWithOffsets(tagsRaw).folded
            val ocrFold = TextSearchToolkit.foldTextWithOffsets(ocrRaw).folded

            var score = 0.0
            var tier = 3
            var matchSource = "图片文字 OCR"
            var excerptSource = m.userNote.ifEmpty { m.ocrText }

            when {
                titleNoteFold.contains(qFold) -> {
                    score += 24; tier = 0; matchSource = "标题与备注"; excerptSource = m.userNote.ifEmpty { m.title }
                }
                locationFold.contains(qFold) -> {
                    score += 18; tier = 1; matchSource = "位置地点"; excerptSource = locationRaw
                }
                tagsFold.contains(qFold) -> {
                    score += 16; tier = 1; matchSource = "标签与凭证"; excerptSource = tagsRaw
                }
                ocrFold.contains(qFold) -> {
                    score += 14; tier = 2; matchSource = "图片文字 OCR"; excerptSource = ocrRaw
                }
            }

            for (term in finalTerms) {
                val weight = if (term.length >= 2) 3.0 else 1.0
                when {
                    titleNoteFold.contains(term) -> {
                        score += weight * 2
                        if (tier > 0) {
                            tier = 0; matchSource = "标题与备注"; excerptSource = m.userNote.ifEmpty { m.title }
                        }
                    }
                    locationFold.contains(term) -> {
                        score += weight * 1.5
                        if (tier > 1) {
                            tier = 1; matchSource = "位置地点"; excerptSource = locationRaw
                        }
                    }
                    tagsFold.contains(term) -> {
                        score += weight * 1.4
                        if (tier > 1) {
                            tier = 1; matchSource = "标签与凭证"; excerptSource = tagsRaw
                        }
                    }
                    ocrFold.contains(term) -> {
                        score += weight
                        if (tier > 2) {
                            tier = 2; matchSource = "图片文字 OCR"; excerptSource = ocrRaw
                        }
                    }
                }
            }

            if (score == 0.0) {
                val pyTitle = TextSearchToolkit.matchPinyinQuery(m.title, effectiveQuery)
                val pyLoc = if (pyTitle.matched) pyTitle else TextSearchToolkit.matchPinyinQuery(locationRaw, effectiveQuery)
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
                    excerptSource = when {
                        pyTitle.matched -> m.title
                        pyLoc.matched -> locationRaw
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
                        archivedPenalty = if (m.lifecycle == "archived") 1 else 0,
                        frecency = frec,
                        matchSource = matchSource,
                        matchedExcerpt = ex.excerpt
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
                matchedExcerpt = s.matchedExcerpt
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
        val baseTokens = stripped.split(Regex("\\s+")).filter { it.isNotEmpty() }
        val expanded = mutableListOf<String>()
        for (tok in baseTokens) {
            expanded.add(tok)
            if (tok.length >= 3) {
                for (j in 0 until tok.length - 1) expanded.add(tok.substring(j, j + 2))
            }
        }
        val finalTerms = mutableListOf<String>()
        for (term in expanded) {
            if (term !in finalTerms) finalTerms.add(term)
            SYNONYM_MAP[term]?.forEach { syn ->
                if (syn !in finalTerms) finalTerms.add(syn)
            }
        }
        return finalTerms
    }
}
