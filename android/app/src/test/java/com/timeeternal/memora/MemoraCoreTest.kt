package com.timeeternal.memora

import com.timeeternal.memora.model.CardVisualKindConst
import com.timeeternal.memora.model.ExtractedFields
import com.timeeternal.memora.model.FeedFilterConst
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.model.MemoryCategoryConst
import com.timeeternal.memora.model.MemoryPrivacyConst
import com.timeeternal.memora.services.ai.ByokAiService
import com.timeeternal.memora.services.auth.AuthService
import com.timeeternal.memora.services.engine.ContextEngineService
import com.timeeternal.memora.services.engine.MemoryRecallEngine
import com.timeeternal.memora.services.engine.MemorySearchIndex
import com.timeeternal.memora.services.engine.RecallIntentStrategy
import com.timeeternal.memora.services.engine.RecallMatchKind
import com.timeeternal.memora.services.engine.ScoredRecallCandidate
import com.timeeternal.memora.services.engine.SmartSearchAnswer
import com.timeeternal.memora.services.engine.TemporalResolver
import com.timeeternal.memora.services.engine.TextSearchToolkit
import com.timeeternal.memora.services.network.ApiTimeoutProfile
import com.timeeternal.memora.services.network.BoundedSingleFlightCache
import com.timeeternal.memora.services.network.HttpClient
import com.timeeternal.memora.services.network.HttpRequestInterceptor
import com.timeeternal.memora.services.platform.GeoNavigationHelper
import com.timeeternal.memora.services.storage.LocalMemoryRepository
import com.timeeternal.memora.services.storage.SyncService
import com.timeeternal.memora.theme.parseHexColor
import com.timeeternal.memora.utils.CardHeroModel
import com.timeeternal.memora.utils.MemoryFormatters
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong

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
        assertEquals("ask", MemoryRecallEngine.classifyVoiceIntent("券码"))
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

    @Test
    fun boundedSingleFlightCacheCoalescesConcurrentCallsHandlesCancellationAndEnforcesLru() = runBlocking {
        val clock = AtomicLong(1_000L)
        val cache = BoundedSingleFlightCache<String, String>(
            maxEntries = 2,
            defaultTtlMs = 5_000L,
            clockMs = clock::get
        )
        val upstreamCalls = AtomicInteger(0)

        // 1. 10 concurrent requests for the same key must coalesce into 1 upstream invocation
        val results = (1..10).map {
            async {
                cache.getOrFetch("presign:mem_1") {
                    upstreamCalls.incrementAndGet()
                    delay(25L)
                    "https://s3.example.com/upload_1"
                }
            }
        }.awaitAll()
        assertEquals(1, upstreamCalls.get())
        assertTrue(results.all { it == "https://s3.example.com/upload_1" })

        // 2. Subsequent read before TTL hits cache without calling upstream
        clock.addAndGet(2_000L)
        val cachedHit = cache.getOrFetch("presign:mem_1") {
            upstreamCalls.incrementAndGet()
            "stale"
        }
        assertEquals("https://s3.example.com/upload_1", cachedHit)
        assertEquals(1, upstreamCalls.get())

        // 3. Advancing past TTL triggers fresh reload
        clock.addAndGet(4_000L)
        val refreshed = cache.getOrFetch("presign:mem_1") {
            upstreamCalls.incrementAndGet()
            "https://s3.example.com/upload_1_v2"
        }
        assertEquals("https://s3.example.com/upload_1_v2", refreshed)
        assertEquals(2, upstreamCalls.get())

        // 4. Failed loaders must NOT poison cache
        val failedOnce = runCatching {
            cache.getOrFetch("presign:error_key") {
                throw IllegalStateException("NETWORK_DOWN")
            }
        }
        assertTrue(failedOnce.isFailure)
        val recovered = cache.getOrFetch("presign:error_key") { "recovered_url" }
        assertEquals("recovered_url", recovered)

        // 5. Coroutine cancellation during in-flight loader must clean up inFlight without wedging future callers
        val startedGate = CompletableDeferred<Unit>()
        val cancelledJob = launch(start = CoroutineStart.UNDISPATCHED) {
            cache.getOrFetch("presign:cancel_key") {
                startedGate.complete(Unit)
                delay(10_000L)
                "never_reached"
            }
        }
        startedGate.await()
        cancelledJob.cancelAndJoin()
        val afterCancel = cache.getOrFetch("presign:cancel_key") { "clean_after_cancel" }
        assertEquals("clean_after_cancel", afterCancel)

        // 6. LRU bound (maxEntries = 2) + explicit invalidate + non-suspending SyncService/AuthService cache reset
        cache.getOrFetch("presign:mem_3") { "url_3" }
        assertEquals(2, cache.size())
        cache.invalidate("presign:mem_3")
        assertEquals(1, cache.size())
        AuthService.instance.signOutLocal()
        SyncService.instance.invalidateAllCaches()
    }

    @Test
    fun httpClientReusesTimeoutClientPoolAndExecutesRequestInterceptors() {
        val stdClient = HttpClient.clientForTimeouts(
            ApiTimeoutProfile.STANDARD.connectSec,
            ApiTimeoutProfile.STANDARD.readSec
        )
        assertSame(HttpClient.sharedClient, stdClient)

        val fastA = HttpClient.clientForTimeouts(
            ApiTimeoutProfile.FAST_REALTIME.connectSec,
            ApiTimeoutProfile.FAST_REALTIME.readSec
        )
        val fastB = HttpClient.clientForTimeouts(
            ApiTimeoutProfile.FAST_REALTIME.connectSec,
            ApiTimeoutProfile.FAST_REALTIME.readSec
        )
        assertSame(fastA, fastB)
        assertNotSame(HttpClient.sharedClient, fastA)

        val interceptor = HttpRequestInterceptor { ctx ->
            if (ctx.url.startsWith("https://api.memora.test")) {
                val nextHeaders = LinkedHashMap(ctx.headers)
                nextHeaders["X-Trace-Suite"] = "unit"
                ctx.copy(accessToken = ctx.accessToken ?: "auto_bearer_tok", headers = nextHeaders)
            } else {
                ctx
            }
        }
        HttpClient.registerInterceptor(interceptor)
        try {
            val resolved = HttpClient.resolveRequestContext(
                url = "https://api.memora.test/v1/spaces",
                method = "post",
                accessToken = null,
                extraHeaders = mapOf("X-Custom" to "1"),
                hasJsonBody = true
            )
            assertEquals("POST", resolved.method)
            assertEquals("application/json", resolved.headers["Content-Type"])
            assertEquals("Bearer auto_bearer_tok", resolved.headers["Authorization"])
            assertEquals("unit", resolved.headers["X-Trace-Suite"])
            assertEquals("1", resolved.headers["X-Custom"])
        } finally {
            HttpClient.unregisterInterceptor(interceptor)
        }
    }

    @Test
    fun syncAndAuthDtoEnvelopesDecodeAndQuantizeGeoCacheKeys() {
        val spacesJson = """{"spaces":[{"spaceId":"sp_1","ownerId":"u_1","name":"家庭共享","spaceType":"shared","memberCount":3,"inviteCode":"FAM999","syncVersion":9}]}"""
        val spaces = SyncService.decodeSpaces(spacesJson)
        assertEquals(1, spaces.size)
        assertEquals("FAM999", spaces.first().inviteCode)

        val recsJson = """{"recommendations":[{"memoryId":"mem_yakiniku","triggerType":"geofence","pushTitle":"路过西湖","pushBody":"附近有收藏烧肉","title":"湖边炭火烧肉"}]}"""
        val recs = SyncService.decodeRecommendations(recsJson)
        assertEquals(1, recs.size)
        assertEquals("geofence", recs.first().triggerType)
        assertEquals("路过西湖 · 湖边炭火烧肉", recs.first().bannerLabel)

        assertNotNull(SyncService.decodePresignSlot("""{"objectKey":"s3/key.jpg","uploadUrl":"https://s3/put"}"""))
        assertNull(SyncService.decodePresignSlot("""{"objectKey":"","uploadUrl":""}"""))

        val bundle = AuthService.decodeAuthBundle(
            """{"user":{"userId":"u_42","nickname":"拾忆者"},"defaultSpaceId":"space_personal","accessToken":"tok_abc","refreshToken":"ref_xyz"}""",
            "ERR_AUTH"
        )
        assertEquals("u_42", bundle.userId)
        assertEquals("tok_abc", bundle.accessToken)

        val keyA = SyncService.buildRecommendationCacheKey("tok_1", 30.25121, 120.16841, "西湖商圈")
        val keyB = SyncService.buildRecommendationCacheKey("tok_1", 30.25129, 120.16844, "西湖商圈")
        assertEquals(keyA, keyB)
    }

    @Test
    fun memorySearchIndexMemoizesBySyncVersionAndEvictsOnDelete() {
        MemorySearchIndex.clear()
        val repo = LocalMemoryRepository.instance
        val card = repo.getMemoryById("mem_yakiniku")!!

        val doc1 = MemorySearchIndex.compile(card)
        val doc2 = MemorySearchIndex.compile(card)
        assertSame(doc1, doc2)
        assertTrue(doc1.titleNoteFold.contains("炭火烧肉"))
        assertTrue(doc1.tagsFold.contains("0571-87654321"))

        val bumped = card.copy(title = "湖边炭火烧肉 · VIP包厢", syncVersion = card.syncVersion + 1L)
        val doc3 = MemorySearchIndex.compile(bumped)
        assertNotSame(doc1, doc3)
        assertTrue(doc3.titleNoteFold.contains("vip包厢"))

        val tempSaved = repo.addCapturedMemory(
            title = "临时测试删除索引",
            voiceNote = "测试索引淘汰",
            localOnly = true
        )
        MemorySearchIndex.compile(tempSaved)
        repo.deleteMemory(tempSaved.memoryId)
        assertNull(repo.getMemories().firstOrNull { it.memoryId == tempSaved.memoryId })
    }

    @Test
    fun recallStrategyRegistryExcludesParkingSlotsAndHandlesEpochMsSyncVersions() {
        val repo = LocalMemoryRepository.instance
        val baseMemories = repo.getMemories()

        // Inject runtime epoch-ms (~1.8e12) parking card with B2-086 in pickupOrVoucherCode
        // and runtime epoch-ms updated voucher card alongside seeded mem_pickup (syncVersion = 14)
        val epochParkingCard = MemoryCard(
            memoryId = "mem_runtime_parking",
            spaceId = "space_personal",
            spaceName = "我的拾忆",
            category = MemoryCategoryConst.PARKING,
            title = "湖滨银泰停车位 B2-086",
            userNote = "电梯口旁边",
            aiFields = ExtractedFields(pickupOrVoucherCode = "B2-086"),
            syncVersion = 1_800_000_000_900L
        )
        val epochVoucherCard = repo.getMemoryById("mem_voucher")!!.copy(
            syncVersion = 1_800_000_000_500L
        )
        val pool = baseMemories.map { if (it.memoryId == "mem_voucher") epochVoucherCard else it } + epochParkingCard

        // 1. Pickup query MUST rank category==PICKUP (syncVersion=14) above epoch-ms coupon and MUST exclude parking
        val pickupAns = MemoryRecallEngine.smartSearchMemories("取件码是多少", pool)
        assertNotNull(pickupAns)
        assertEquals("mem_pickup", pickupAns!!.matchedCards.first().memoryId)
        assertTrue(pickupAns.headline.contains("2-3-184"))
        assertFalse(pickupAns.matchedCards.any { it.category == MemoryCategoryConst.PARKING })
        assertEquals(RecallMatchKind.CODE_VOUCHER, pickupAns.candidates.first().matchKind)
        assertTrue(pickupAns.candidates.first().accessibleMatchLabel.startsWith("🔑"))

        // 2. Voucher query MUST rank coupon first and MUST exclude parking slot B2-086
        val voucherAns = MemoryRecallEngine.smartSearchMemories("双人餐券码是多少", pool)
        assertNotNull(voucherAns)
        assertEquals("mem_voucher", voucherAns!!.matchedCards.first().memoryId)
        assertTrue(voucherAns.headline.contains("8842-9910"))
        assertFalse(voucherAns.matchedCards.any { it.category == MemoryCategoryConst.PARKING })

        // 3. Semantic candidate merge stamps SEMANTIC matchKind + accessible symbol
        val semanticExtra = listOf(
            ScoredRecallCandidate(
                card = repo.getMemoryById("mem_desk")!!,
                score = 11.0,
                matchPercent = 82,
                matchSource = "AI 语义召回",
                matchedExcerpt = "胡桃原木书桌"
            )
        )
        val merged = MemoryRecallEngine.mergeRecallCandidates(pickupAns.candidates.take(1), semanticExtra)
        assertEquals(2, merged.size)
        assertEquals(RecallMatchKind.SEMANTIC, merged[1].matchKind)
        assertTrue(merged[1].accessibleMatchLabel.contains("◈"))

        // 4. Custom RecallIntentStrategy seam registration & cleanup
        val customStrategy = object : RecallIntentStrategy {
            override val id: String = "test_decor_strategy"
            override fun matches(foldedQuery: String): Boolean = foldedQuery == "书桌预算策略测试"
            override fun evaluate(
                pool: List<MemoryCard>,
                effectiveQuery: String,
                foldedQuery: String,
                activeFilters: List<String>
            ): SmartSearchAnswer? {
                val desk = pool.filter { it.memoryId == "mem_desk" }
                if (desk.isEmpty()) return null
                return SmartSearchAnswer(
                    headline = "自定义策略命中：《${desk.first().title}》",
                    detail = "打9折",
                    matchedCards = desk,
                    candidates = MemoryRecallEngine.buildSequentialCandidates(
                        desk, 20.0, 1.0, 99, 5, 80, "装修专项", RecallMatchKind.LEXICAL, effectiveQuery
                    ),
                    isHighConfidence = true,
                    activeFilters = activeFilters
                )
            }
        }
        MemoryRecallEngine.registerStrategy(customStrategy)
        try {
            val customAns = MemoryRecallEngine.smartSearchMemories("书桌预算策略测试", pool)
            assertNotNull(customAns)
            assertEquals("mem_desk", customAns!!.matchedCards.first().memoryId)
            assertTrue(customAns.headline.startsWith("自定义策略命中"))
        } finally {
            MemoryRecallEngine.unregisterStrategy(customStrategy.id)
        }
    }

    @Test
    fun cardPresentationSeamResolvesPhotoAndTextHeroesAndInvalidatesOnRelatedLinks() {
        MemoryFormatters.clearCache()
        val repo = LocalMemoryRepository.instance

        val photoCard = repo.getMemoryById("mem_yakiniku")!!
        val voucherCard = repo.getMemoryById("mem_voucher")!!
        val noticeCard = repo.getMemoryById("mem_notice")!!
        val privateCard = repo.getMemoryById("mem_idcard")!!

        val photoPres1 = MemoryFormatters.resolvePresentation(photoCard)
        val photoPres2 = MemoryFormatters.resolvePresentation(photoCard)
        assertSame(photoPres1, photoPres2)
        assertSame(CardHeroModel.Photo, photoPres1.hero)
        assertTrue(photoPres1.hasPhoto)
        assertEquals("◎", photoPres1.spacePrefixSymbol)
        assertEquals("关联1", photoPres1.relationOrThreadPill)
        assertTrue(photoPres1.locationPill!!.startsWith("📍 西湖"))

        // Bidirectional link mutation (changing relatedMemoryIds WITHOUT bumping syncVersion) must invalidate cache
        val relinkedCard = photoCard.copy(relatedMemoryIds = listOf("mem_voucher", "mem_desk"))
        val relinkedPres = MemoryFormatters.resolvePresentation(relinkedCard)
        assertNotSame(photoPres1, relinkedPres)
        assertEquals("关联2", relinkedPres.relationOrThreadPill)

        // Distance mutation invalidates presentation cache entry cleanly
        val movedPhotoCard = photoCard.copy(
            location = photoCard.location?.copy(distanceMeters = 1250)
        )
        val movedPres = MemoryFormatters.resolvePresentation(movedPhotoCard)
        assertNotSame(photoPres1, movedPres)
        assertTrue(movedPres.locationPill!!.contains("1.3km"))

        val voucherPres = MemoryFormatters.resolvePresentation(voucherCard)
        val voucherHero = voucherPres.hero as CardHeroModel.TextHero
        assertEquals("VOUCHER", voucherHero.eyebrow)
        assertTrue(voucherHero.isProminentCode)
        assertTrue(voucherPres.urgencyPill!!.startsWith("⏰"))

        val noticePres = MemoryFormatters.resolvePresentation(noticeCard)
        val noticeHero = noticePres.hero as CardHeroModel.TextHero
        assertEquals("UPDATE", noticeHero.eyebrow)
        assertFalse(noticeHero.isProminentCode)
        assertEquals("2张", noticePres.relationOrThreadPill)

        val privatePres = MemoryFormatters.resolvePresentation(privateCard)
        val privateHero = privatePres.hero as CardHeroModel.TextHero
        assertEquals("PRIVATE", privateHero.eyebrow)
        assertEquals("🔒", privatePres.spacePrefixSymbol)
        assertEquals("仅存本机", privatePres.spaceDisplayLabel)

        val c1 = parseHexColor("#2B1F1B")
        val c2 = parseHexColor(" #2B1F1B ")
        assertEquals(c1, c2)

        assertTrue(repo.matchesFeedFilter(photoCard, "feed", FeedFilterConst.DINING))
        assertFalse(repo.matchesFeedFilter(photoCard, "feed", FeedFilterConst.PRIVATE))
        assertTrue(repo.matchesFeedFilter(privateCard, "feed", FeedFilterConst.PRIVATE))
        assertFalse(repo.matchesFeedFilter(privateCard, "shared", FeedFilterConst.ALL))
        assertEquals(CardVisualKindConst.PRIVATE_ID, privateCard.visualKind)
        assertEquals(MemoryPrivacyConst.LOCAL_ONLY, privateCard.privacy)
        assertEquals(MemoryCategoryConst.DINING, photoCard.category)
    }
}
