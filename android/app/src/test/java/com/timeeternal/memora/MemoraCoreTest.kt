package com.timeeternal.memora

import com.timeeternal.memora.services.ai.ByokAiService
import com.timeeternal.memora.services.engine.ContextEngineService
import com.timeeternal.memora.services.engine.MemoryRecallEngine
import com.timeeternal.memora.services.engine.TemporalResolver
import com.timeeternal.memora.services.engine.TextSearchToolkit
import com.timeeternal.memora.services.platform.GeoNavigationHelper
import com.timeeternal.memora.services.storage.LocalMemoryRepository
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MemoraCoreTest {
    @Test
    fun ocrSpaceFoldingAndHighlightingMatchAcrossSpaces() {
        val raw = "湖 边 炭 火 烧 肉 西 湖 大 道 88 号"
        val folded = TextSearchToolkit.foldTextWithOffsets(raw)
        assertTrue(folded.folded.contains("炭火烧肉"))
        val spans = TextSearchToolkit.findMatchSpans(raw, "烧肉")
        assertTrue(spans.isNotEmpty())
        val segs = TextSearchToolkit.splitHighlightSegments(raw, "烧肉")
        assertTrue(segs.any { it.highlighted })
    }

    @Test
    fun pinyinMatchingSupportsFullAndInitialQueries() {
        assertTrue(TextSearchToolkit.matchPinyinQuery("湖边炭火烧肉", "hbt").matched)
        assertTrue(TextSearchToolkit.matchPinyinQuery("西湖大道88号", "xihu").matched)
        assertFalse(TextSearchToolkit.matchPinyinQuery("西湖大道88号", "beijing").matched)
    }

    @Test
    fun inlineQueryParserExtractsFiltersAndDetectsConflicts() {
        val q = TextSearchToolkit.parseSearchQuery("券:西湖 in:周末聚餐 7d archived:")
        assertEquals("coupon", q.category)
        assertEquals("周末聚餐", q.spaceHint)
        assertTrue(q.includeArchived)
        assertFalse(q.conflict)
        assertEquals("西湖", q.freeText)

        val conflict = TextSearchToolkit.parseSearchQuery("券: 探店:")
        assertTrue(conflict.conflict)
    }

    @Test
    fun temporalResolverParsesRelativeChineseDates() {
        val nowMs = 1798675200000L // 2026-12-31T00:00:00Z
        val r1 = TemporalResolver.resolveFromText("下周一 10:00", nowMs)
        assertNotNull(r1.eventAt)
        assertTrue(r1.isRelativeResolved)
        val r2 = TemporalResolver.resolveFromText("明天 09:00", nowMs)
        assertNotNull(r2.eventAt)
        assertTrue(r2.hasExplicitTime)
        val replaced = TemporalResolver.replaceRelativePhraseWithConcreteDate("物业材料改至下周一", r1, nowMs)
        assertFalse(replaced.contains("下周一"))
    }

    @Test
    fun voiceIntentClassifierRoutesSaveVsAsk() {
        assertEquals("ask", MemoryRecallEngine.classifyVoiceIntent("杭州烧烤店叫什么？"))
        assertEquals("ask", MemoryRecallEngine.classifyVoiceIntent("我车停在哪"))
        assertEquals("ask", MemoryRecallEngine.classifyVoiceIntent("快到期的事有哪些"))
        assertEquals("save", MemoryRecallEngine.classifyVoiceIntent("记一下车停在 B2-086"))
        assertEquals("save", MemoryRecallEngine.classifyVoiceIntent("海底捞很好吃明天去"))
    }

    @Test
    fun sensitiveGuardBlocksIdCardAndOtp() {
        assertTrue(ByokAiService.isLikelySensitive("居民身份证 330102199001011234"))
        assertTrue(ByokAiService.isLikelySensitive("验证码: 482910"))
        assertFalse(ByokAiService.isLikelySensitive("湖畔双人炭火烧肉套餐"))
    }

    @Test
    fun contextEngineInfersParkingAndPickupScenarios() {
        val park = ContextEngineService.inferCaptureDraft("地下车库 B2-086 车位", "")
        assertEquals("parking", park.category)
        assertTrue(park.isTemporary)
        assertEquals("B2-086", park.extractedCode)

        val pickup = ContextEngineService.inferCaptureDraft("菜鸟驿站 取件码 2-3-184", "")
        assertEquals("pickup", pickup.category)
        assertEquals("2-3-184", pickup.extractedCode)
    }

    @Test
    fun haversineDistanceMatchesExpectedRange() {
        val meters = GeoNavigationHelper.computeDistanceMeters(30.2512, 120.1684, 30.2554, 120.1636)
        assertTrue("Expected ~650m, got $meters", meters in 500..850)
    }

    @Test
    fun repositorySeedsDataAndSupportsRecallSearch() {
        val repo = LocalMemoryRepository.instance
        assertTrue(repo.getSpaces().size >= 3)
        assertTrue(repo.getActiveMemories().size >= 5)
        val ans = ContextEngineService.smartSearchMemories("杭州烧烤店", repo.getMemories())
        assertNotNull(ans)
        assertTrue(ans!!.matchedCards.isNotEmpty())
        assertEquals("mem_yakiniku", ans.matchedCards.first().memoryId)
    }
}
