package com.timeeternal.memora.ui.screens

import android.Manifest
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.staggeredgrid.LazyVerticalStaggeredGrid
import androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridCells
import androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridItemSpan
import androidx.compose.foundation.lazy.staggeredgrid.items
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.timeeternal.memora.config.AppConfig
import com.timeeternal.memora.model.ByokConfig
import com.timeeternal.memora.model.LocationContext
import com.timeeternal.memora.model.MemoryCard
import com.timeeternal.memora.model.SpaceItem
import com.timeeternal.memora.services.ai.ByokAiService
import com.timeeternal.memora.services.ai.RecentMemoryHintPayload
import com.timeeternal.memora.services.ai.RouteMemorySummaryPayload
import com.timeeternal.memora.services.auth.AuthService
import com.timeeternal.memora.services.engine.AiCaptureDraft
import com.timeeternal.memora.services.engine.ContextEngineService
import com.timeeternal.memora.services.engine.SmartSearchAnswer
import com.timeeternal.memora.services.engine.TextSearchToolkit
import com.timeeternal.memora.services.platform.GeoNavigationHelper
import com.timeeternal.memora.services.platform.GpsSnapshot
import com.timeeternal.memora.services.platform.NativeKitsService
import com.timeeternal.memora.services.security.SecureVaultService
import com.timeeternal.memora.services.storage.LocalMemoryRepository
import com.timeeternal.memora.services.storage.RepoSnapshot
import com.timeeternal.memora.services.storage.SyncService
import com.timeeternal.memora.theme.MemoraThemeTokens
import com.timeeternal.memora.ui.components.AccountLoginModal
import com.timeeternal.memora.ui.components.ByokConfigModal
import com.timeeternal.memora.ui.components.CaptureSheetView
import com.timeeternal.memora.ui.components.CreateJoinSpaceModal
import com.timeeternal.memora.ui.components.FluidPlasmaOrb
import com.timeeternal.memora.ui.components.GlobalVoiceOrbCapsule
import com.timeeternal.memora.ui.components.MemoryCardView
import com.timeeternal.memora.ui.components.NowRadarView
import com.timeeternal.memora.ui.components.OrbSwitchBanner
import com.timeeternal.memora.ui.components.RankedRecallModal
import com.timeeternal.memora.ui.components.SharedStreamView
import com.timeeternal.memora.ui.components.SpacesHubView
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.io.File

data class IncomingSharePayload(
    val text: String? = null,
    val imageUri: Uri? = null,
    val id: Long = System.nanoTime()
)

private val FILTER_PILLS = listOf(
    "all" to "全部",
    "nearby" to "附近",
    "booking" to "待预约",
    "dining" to "探店",
    "pickup" to "取件",
    "private" to "私密"
)

private val QUICK_ASK_CHIPS = listOf(
    "快到期的事",
    "杭州烧烤店叫什么",
    "我车停在哪",
    "取件码是多少",
    "书房书桌"
)

private const val VAULT_BYOK_URL = "memora_byok_base_url"
private const val VAULT_BYOK_MODEL = "memora_byok_model"
private const val VAULT_BYOK_KEY = "memora_byok_api_key"

private sealed interface HomeModalSheet {
    data object Capture : HomeModalSheet
    data object Recall : HomeModalSheet
    data object SpaceCreateJoin : HomeModalSheet
    data object Account : HomeModalSheet
    data object Byok : HomeModalSheet
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(
    snapshot: RepoSnapshot,
    incomingShare: IncomingSharePayload?,
    onConsumeShare: () -> Unit,
    onOpenDetail: (memoryId: String, recallQuery: String, peerIds: List<String>, pushTitle: String, pushBody: String) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val haptic = LocalHapticFeedback.current
    val repo = LocalMemoryRepository.instance
    val auth = AuthService.instance

    // Navigation
    var activeBottomTab by remember { mutableStateOf("home") }
    val pagerState = rememberPagerState(initialPage = 1, pageCount = { 3 })

    // Search & filter
    var activeFilter by remember { mutableStateOf("all") }
    var selectedSpaceFilterId by remember { mutableStateOf("") }
    var selectedSpaceFilterName by remember { mutableStateOf("") }
    var selectedSharedSpaceId by remember { mutableStateOf("") }
    var showSearchBar by remember { mutableStateOf(false) }
    var searchQuery by remember { mutableStateOf("") }
    var currentDistrict by remember { mutableStateOf("西湖商圈") }
    var currentGpsLabel by remember { mutableStateOf("西湖商圈") }
    var lastGps by remember { mutableStateOf<GpsSnapshot?>(null) }

    // Modal state
    var activeSheet by remember { mutableStateOf<HomeModalSheet?>(null) }
    var toastMessage by remember { mutableStateOf("") }

    // Capture composer state
    var capturedTitle by remember { mutableStateOf("直接按住说话即可，无需先选图") }
    var capturedFile by remember { mutableStateOf<File?>(null) }
    var capturedFileUri by remember { mutableStateOf("") }
    var capturedOcrText by remember { mutableStateOf("") }
    var captureVoiceText by remember { mutableStateOf("") }
    var voiceLiveInterim by remember { mutableStateOf("") }
    var isListeningVoice by remember { mutableStateOf(false) }
    var captureLocalOnly by remember { mutableStateOf(false) }
    var captureLocation by remember { mutableStateOf<LocationContext?>(null) }
    var capturedPhotoTakenAt by remember { mutableStateOf("") }
    var capturedPhotoTakenLabel by remember { mutableStateOf("") }
    var nearbyLandmarkChoices by remember { mutableStateOf<List<String>>(emptyList()) }
    var isResolvingPoi by remember { mutableStateOf(false) }
    var captureSpaceId by remember { mutableStateOf("") }
    var aiDraft by remember { mutableStateOf<AiCaptureDraft?>(null) }
    var isAiAnalyzing by remember { mutableStateOf(false) }
    var dismissAiGhost by remember { mutableStateOf(false) }
    var pendingCameraFile by remember { mutableStateOf<File?>(null) }
    var pendingCameraUri by remember { mutableStateOf<Uri?>(null) }

    // Global Voice Orb state
    var showGlobalVoiceOrb by remember { mutableStateOf(false) }
    var isGlobalOrbProcessing by remember { mutableStateOf(false) }
    var globalOrbText by remember { mutableStateOf("") }
    var globalOrbIntent by remember { mutableStateOf("detecting") }
    var recallResult by remember { mutableStateOf<SmartSearchAnswer?>(null) }
    var recallQueryText by remember { mutableStateOf("") }
    var lastOrbSavedId by remember { mutableStateOf("") }
    var lastOrbSavedTitle by remember { mutableStateOf("") }
    var lastOrbSavedText by remember { mutableStateOf("") }
    var showOrbSwitchBanner by remember { mutableStateOf(false) }
    var showOrbFirstHint by remember { mutableStateOf(true) }
    var wavePhase by remember { mutableFloatStateOf(0f) }

    // Account & Spaces & BYOK modal state
    var isLoggedIn by remember { mutableStateOf(auth.isSignedIn()) }
    var spaceModalTab by remember { mutableStateOf("create") }
    var newSpaceNameInput by remember { mutableStateOf("") }
    var joinInviteCodeInput by remember { mutableStateOf("") }
    var smsPhoneInput by remember { mutableStateOf("+8613800138000") }
    var smsCodeInput by remember { mutableStateOf("") }
    var smsCooldown by remember { mutableIntStateOf(0) }
    var isSendingSms by remember { mutableStateOf(false) }
    var isVerifyingSms by remember { mutableStateOf(false) }
    var byokBaseUrl by remember { mutableStateOf(SecureVaultService.getSecret(VAULT_BYOK_URL).ifEmpty { "https://api-inference.modelscope.cn/v1" }) }
    var byokModelName by remember { mutableStateOf(SecureVaultService.getSecret(VAULT_BYOK_MODEL).ifEmpty { "Qwen/Qwen3.8-Flash-Next" }) }
    var byokApiKeyInput by remember { mutableStateOf("") }
    var hasSavedByokKey by remember { mutableStateOf(SecureVaultService.getSecret(VAULT_BYOK_KEY).isNotEmpty()) }

    fun showToast(msg: String) {
        toastMessage = msg
    }

    LaunchedEffect(toastMessage) {
        if (toastMessage.isNotEmpty()) {
            delay(2200L)
            toastMessage = ""
        }
    }

    LaunchedEffect(showOrbSwitchBanner) {
        if (showOrbSwitchBanner) {
            delay(4500L)
            showOrbSwitchBanner = false
        }
    }

    LaunchedEffect(smsCooldown) {
        if (smsCooldown > 0) {
            delay(1000L)
            smsCooldown--
        }
    }

    LaunchedEffect(isListeningVoice, showGlobalVoiceOrb, isGlobalOrbProcessing) {
        while (isListeningVoice || showGlobalVoiceOrb || isGlobalOrbProcessing) {
            wavePhase += 0.35f
            delay(55L)
        }
    }

    fun resetComposer() {
        capturedTitle = "直接按住说话即可，无需先选图"
        capturedFile = null
        capturedFileUri = ""
        capturedOcrText = ""
        captureVoiceText = ""
        voiceLiveInterim = ""
        isListeningVoice = false
        captureLocalOnly = false
        captureLocation = null
        capturedPhotoTakenAt = ""
        capturedPhotoTakenLabel = ""
        nearbyLandmarkChoices = emptyList()
        isResolvingPoi = false
        captureSpaceId = ""
        aiDraft = null
        isAiAnalyzing = false
        dismissAiGhost = false
    }

    fun runInstantDraftAndCloudEnrich(ocr: String, voice: String, loc: LocationContext?, fileUri: String) {
        val sensitive = ByokAiService.isLikelySensitive("$ocr $voice")
        if (sensitive) {
            captureLocalOnly = true
            aiDraft = ContextEngineService.inferCaptureDraft(ocr, voice, loc)
            isAiAnalyzing = false
            return
        }
        val instant = ContextEngineService.inferCaptureDraft(ocr, voice, loc)
        aiDraft = instant
        if (!AppConfig.isServerConfigured() && SecureVaultService.getSecret(VAULT_BYOK_KEY).isEmpty()) {
            isAiAnalyzing = false
            return
        }
        isAiAnalyzing = true
        scope.launch {
            val savedKey = SecureVaultService.getSecret(VAULT_BYOK_KEY)
            var nextDraft = instant
            if (fileUri.isNotEmpty() && AppConfig.isServerConfigured()) {
                val b64 = NativeKitsService.encodeLocalImageToBase64(fileUri)
                if (!b64.isNullOrEmpty()) {
                    runCatching {
                        ByokAiService.instance.analyzePhotoVisionViaServer(
                            AppConfig.SERVER_BASE_URL, b64, ocr, voice, loc?.locationName.orEmpty(), capturedPhotoTakenLabel
                        )
                    }.onSuccess { vision ->
                        nextDraft = ContextEngineService.mergePhotoVisionIntoDraft(nextDraft, vision)
                        aiDraft = nextDraft
                    }
                }
            } else if (savedKey.isNotEmpty() && ocr.isNotEmpty()) {
                runCatching {
                    ByokAiService.instance.enhanceDirectlyWithUserKey(
                        ByokConfig(byokBaseUrl, byokModelName), savedKey, ocr, voice
                    )
                }.onSuccess { fields ->
                    nextDraft = ContextEngineService.mergeCloudAiIntoDraft(nextDraft, fields)
                    aiDraft = nextDraft
                }
            } else if (AppConfig.isServerConfigured() && (voice.trim().length >= 3 || ocr.trim().length >= 4)) {
                val recents = snapshot.getActiveMemories().take(5).map {
                    RecentMemoryHintPayload(it.memoryId, it.title, it.category, it.location?.locationName)
                }
                runCatching {
                    ByokAiService.instance.enrichMotivationViaServer(
                        AppConfig.SERVER_BASE_URL, auth.accessToken, voice, ocr, fileUri.isNotEmpty(), currentDistrict, recents
                    )
                }.onSuccess { enrich ->
                    nextDraft = ContextEngineService.mergeMotivationEnrichIntoDraft(nextDraft, enrich, snapshot.getActiveMemories())
                    aiDraft = nextDraft
                }
            }
            isAiAnalyzing = false
        }
    }

    fun handlePickedUri(uri: Uri) {
        scope.launch {
            isAiAnalyzing = true
            val res = NativeKitsService.copyUriToSandboxAndAnalyze(context, uri)
            if (res == null) {
                isAiAnalyzing = false
                showToast("读取图片失败")
                return@launch
            }
            capturedFile = res.sandboxFile
            capturedFileUri = res.localUri
            capturedOcrText = res.ocrText
            capturedTitle = res.ocrText.lineSequence().firstOrNull()?.take(18)?.ifBlank { "图片记忆" } ?: "图片记忆"
            capturedPhotoTakenAt = res.exifTime?.formatted.orEmpty()
            capturedPhotoTakenLabel = res.exifTime?.friendlyLabel.orEmpty()
            var locCtx: LocationContext? = null
            if (res.exifLocation != null) {
                locCtx = LocationContext(
                    locationName = res.exifLocation.placeName,
                    businessDistrict = res.exifLocation.businessDistrict,
                    fullAddress = res.exifLocation.fullAddress,
                    latitude = res.exifLocation.latitude,
                    longitude = res.exifLocation.longitude,
                    source = "photo_exif",
                    photoTakenAt = res.exifLocation.takenAt,
                    geofenceRadiusMeters = 500,
                    geofenceEnabled = true
                )
                captureLocation = locCtx
                if (AppConfig.isServerConfigured()) {
                    isResolvingPoi = true
                    runCatching {
                        ByokAiService.instance.resolveScenicPoiViaServer(
                            AppConfig.SERVER_BASE_URL, res.exifLocation.latitude, res.exifLocation.longitude,
                            res.exifLocation.fullAddress, res.exifLocation.businessDistrict
                        )
                    }.onSuccess { poi ->
                        if (poi.poiName.isNotEmpty()) {
                            locCtx = locCtx!!.copy(
                                locationName = poi.poiName,
                                businessDistrict = poi.businessDistrict.ifEmpty { locCtx!!.businessDistrict },
                                isLandmark = poi.isLandmark,
                                nearbyLandmarkNames = poi.nearbyCandidates.map { it.name }
                            )
                            captureLocation = locCtx
                            nearbyLandmarkChoices = poi.nearbyCandidates.map { it.name }.distinct().take(5)
                        }
                    }
                    isResolvingPoi = false
                }
            }
            runInstantDraftAndCloudEnrich(res.ocrText, captureVoiceText, locCtx, res.localUri)
        }
    }

    val photoPickerLauncher = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) handlePickedUri(uri)
    }

    val cameraLauncher = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
        val file = pendingCameraFile
        if (ok && file != null && file.exists()) {
            handlePickedUri(Uri.fromFile(file))
        }
    }

    val locationPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { granted ->
        if (granted.values.any { it }) {
            scope.launch {
                val gps = NativeKitsService.getCurrentGpsSnapshot(context)
                if (gps != null) {
                    lastGps = gps
                    repo.updateDistancesAgainstGps(gps.latitude, gps.longitude)
                    val addr = gps.resolvedAddress
                    if (addr != null) {
                        currentDistrict = addr.businessDistrict
                        currentGpsLabel = addr.placeName
                        showToast("已定位：${addr.placeName}")
                        if (activeSheet == HomeModalSheet.Capture && captureLocation == null) {
                            captureLocation = LocationContext(
                                locationName = addr.placeName,
                                businessDistrict = addr.businessDistrict,
                                fullAddress = addr.fullAddress,
                                latitude = gps.latitude,
                                longitude = gps.longitude,
                                source = "device_gps",
                                geofenceRadiusMeters = 500,
                                geofenceEnabled = true
                            )
                        }
                    }
                } else {
                    showToast("未获取到 GPS 信号，已使用默认商圈")
                }
            }
        } else {
            showToast("未授予定位权限")
        }
    }

    val audioPermissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (!granted) showToast("未授予麦克风权限，可直接在输入框键入文字")
    }

    // Consume inbound Share Intent (ACTION_SEND / ACTION_SEND_MULTIPLE)
    LaunchedEffect(incomingShare?.id) {
        val payload = incomingShare ?: return@LaunchedEffect
        resetComposer()
        if (!payload.text.isNullOrBlank()) {
            captureVoiceText = payload.text.trim()
            aiDraft = ContextEngineService.inferCaptureDraft("", captureVoiceText, null)
        }
        activeSheet = HomeModalSheet.Capture
        if (payload.imageUri != null) {
            handlePickedUri(payload.imageUri)
        }
        onConsumeShare()
    }

    // Derived view slices (single-pass recall/filter evaluation without duplicate search scans)
    val smartAnswer = remember(snapshot.version, searchQuery) {
        if (searchQuery.trim().isNotEmpty()) {
            ContextEngineService.smartSearchMemories(searchQuery, snapshot.getNonDeletedMemories(), repo.getFrecencyMap())
        } else null
    }
    val feedMemories = remember(snapshot.version, searchQuery, activeFilter, selectedSpaceFilterId, smartAnswer) {
        if (searchQuery.trim().isEmpty()) {
            repo.searchMemories("", "feed", activeFilter, selectedSpaceFilterId)
        } else if (smartAnswer != null) {
            smartAnswer.matchedCards.filter { m ->
                repo.matchesFeedFilter(m, "feed", activeFilter, selectedSpaceFilterId)
            }
        } else {
            repo.searchMemories(searchQuery, "feed", activeFilter, selectedSpaceFilterId)
        }
    }
    val parsedQuery = remember(searchQuery) { TextSearchToolkit.parseSearchQuery(searchQuery) }
    val activeMemories = remember(snapshot.version) { snapshot.getActiveMemories() }
    val nowUrgent = remember(snapshot.version) {
        activeMemories.filter { it.privacy != "local_only" && (it.lifecycle == "temp" || !it.urgencyBadge.isNullOrEmpty()) }
    }
    val nowNearby = remember(snapshot.version) {
        activeMemories
            .filter { it.privacy != "local_only" && it.location?.geofenceEnabled == true }
            .sortedBy { it.location?.distanceMeters ?: 999999 }
    }
    val sharedSpaces = remember(snapshot.version) { snapshot.spaces.filter { it.spaceType == "shared" } }
    val sharedMemories = remember(snapshot.version) { activeMemories.filter { it.isSharedSpace } }
    val topRec = remember(snapshot.version, currentDistrict) {
        ContextEngineService.computeTopRecommendation(activeMemories, currentDistrict)
    }

    fun handleGlobalVoiceFinal(spoken: String) {
        showGlobalVoiceOrb = false
        isGlobalOrbProcessing = true
        globalOrbText = spoken
        val localIntent = ContextEngineService.classifyVoiceIntent(spoken)
        globalOrbIntent = localIntent
        scope.launch {
            var resolvedIntent = localIntent
            if (AppConfig.isServerConfigured()) {
                val summaries = activeMemories.take(20).map {
                    RouteMemorySummaryPayload(it.memoryId, it.title, it.userNote, it.category, it.location?.locationName, it.capturedAt, it.urgencyBadge)
                }
                runCatching {
                    ByokAiService.instance.routeVoiceIntentViaServer(AppConfig.SERVER_BASE_URL, spoken, summaries)
                }.onSuccess { res ->
                    if (res.confidence >= 0.72) resolvedIntent = res.intent
                }
            }
            isGlobalOrbProcessing = false
            if (resolvedIntent == "ask") {
                val ans = ContextEngineService.smartSearchMemories(spoken, snapshot.getNonDeletedMemories(), repo.getFrecencyMap())
                if (ans != null) {
                    recallQueryText = spoken
                    recallResult = ans
                    activeSheet = HomeModalSheet.Recall
                } else {
                    searchQuery = spoken
                    showSearchBar = true
                    pagerState.animateScrollToPage(1)
                    showToast("未找到完全匹配的记忆，已为你筛选")
                }
            } else {
                val saved = repo.addCapturedMemory(
                    title = "",
                    voiceNote = spoken,
                    localOnly = ByokAiService.isLikelySensitive(spoken)
                )
                lastOrbSavedId = saved.memoryId
                lastOrbSavedTitle = saved.title
                lastOrbSavedText = spoken
                showOrbSwitchBanner = true
            }
        }
    }

    fun commitCapturedMemory() {
        val note = captureVoiceText.trim()
        val hasImage = capturedFileUri.isNotEmpty()
        if (note.isEmpty() && !hasImage && aiDraft == null) {
            showToast("请先输入内容或添加一张图片")
            return
        }
        val sensitive = captureLocalOnly || ByokAiService.isLikelySensitive("$capturedOcrText $note")
        val saved = repo.addCapturedMemory(
            title = if (hasImage) capturedTitle else "",
            voiceNote = note,
            localOnly = sensitive,
            localImageUri = capturedFileUri,
            ocrText = capturedOcrText,
            resolvedLocation = captureLocation,
            preferredSpaceId = captureSpaceId.ifEmpty { null },
            aiDraft = aiDraft,
            capturedAt = capturedPhotoTakenAt.ifEmpty { null },
            capturedTimeLabel = capturedPhotoTakenLabel.ifEmpty { null }
        )
        activeSheet = null
        showToast(if (sensitive) "已私密保存到本机（不上云）" else "已拾起「${saved.title}」")
        if (!sensitive && auth.isSignedIn() && AppConfig.isServerConfigured()) {
            val fileToUpload = capturedFile
            scope.launch {
                runCatching {
                    SyncService.instance.syncMemoryAndImageToAws(auth.accessToken, saved.spaceId, saved, fileToUpload)
                }
            }
        }
        resetComposer()
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(MemoraThemeTokens.BgCanvas)
    ) {
        if (activeBottomTab == "spaces") {
            SpacesHubView(
                isLoggedIn = isLoggedIn,
                snapshot = snapshot,
                hasSavedByokKey = hasSavedByokKey,
                byokModelName = byokModelName,
                currentGpsLabel = currentGpsLabel,
                onOpenCreateSpace = { tab ->
                    spaceModalTab = tab
                    activeSheet = HomeModalSheet.SpaceCreateJoin
                },
                onOpenAccountSheet = { activeSheet = HomeModalSheet.Account },
                onOpenByokSheet = { activeSheet = HomeModalSheet.Byok },
                onSelectSpaceAlbum = { sp ->
                    selectedSpaceFilterId = sp.spaceId
                    selectedSpaceFilterName = sp.name
                    activeFilter = "all"
                    activeBottomTab = "home"
                    scope.launch { pagerState.animateScrollToPage(1) }
                },
                onCopySpaceInvite = { sp ->
                    sp.inviteCode?.let { code ->
                        NativeKitsService.copyToClipboard(context, code, "MemoraInvite")
                        showToast("已复制邀请码：$code")
                    }
                },
                onJumpToFilter = { key ->
                    activeFilter = key
                    selectedSpaceFilterId = ""
                    selectedSpaceFilterName = ""
                    activeBottomTab = "home"
                    scope.launch { pagerState.animateScrollToPage(1) }
                },
                onRefreshGps = {
                    locationPermissionLauncher.launch(
                        arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
                    )
                }
            )
        } else {
            Column(modifier = Modifier.fillMaxSize()) {
                // Top Navigation Bar: 此刻 | 拾忆 | 共享 + 问搜
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .statusBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Spacer(modifier = Modifier.width(36.dp))
                    Row(
                        modifier = Modifier.weight(1f),
                        horizontalArrangement = Arrangement.Center,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        val tabs = listOf("此刻", "拾忆", "共享")
                        tabs.forEachIndexed { idx, label ->
                            val active = pagerState.currentPage == idx
                            Column(
                                modifier = Modifier
                                    .width(68.dp)
                                    .clickable {
                                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                        scope.launch { pagerState.animateScrollToPage(idx) }
                                    }
                                    .padding(vertical = 4.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(3.dp)
                            ) {
                                Row(verticalAlignment = Alignment.Top) {
                                    Text(
                                        text = label,
                                        fontSize = if (active) 18.sp else 16.sp,
                                        fontWeight = if (active) FontWeight.Bold else FontWeight.Medium,
                                        color = if (active) MemoraThemeTokens.InkPrimary else MemoraThemeTokens.InkMuted
                                    )
                                    if (idx == 0 && nowUrgent.isNotEmpty()) {
                                        Text(
                                            text = "${nowUrgent.size}",
                                            style = MemoraThemeTokens.tabularStyle(
                                                10.sp,
                                                MemoraThemeTokens.InkOnDark,
                                                FontWeight.Bold
                                            ),
                                            modifier = Modifier
                                                .padding(start = 3.dp)
                                                .clip(CircleShape)
                                                .background(MemoraThemeTokens.CoralText)
                                                .padding(horizontal = 4.5.dp, vertical = 0.5.dp)
                                        )
                                    }
                                }
                                Box(
                                    modifier = Modifier
                                        .width(if (active) 22.dp else 0.dp)
                                        .height(3.dp)
                                        .clip(CircleShape)
                                        .background(if (active) MemoraThemeTokens.InkPrimary else Color.Transparent)
                                )
                            }
                        }
                    }
                    Box(
                        modifier = Modifier
                            .height(36.dp)
                            .clip(CircleShape)
                            .clickable {
                                showSearchBar = !showSearchBar
                                if (showSearchBar && pagerState.currentPage != 1) {
                                    scope.launch { pagerState.animateScrollToPage(1) }
                                }
                            }
                            .padding(horizontal = 8.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = if (showSearchBar) "收起" else "问搜",
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Bold,
                            color = MemoraThemeTokens.InkPrimary
                        )
                    }
                }

                HorizontalPager(
                    state = pagerState,
                    modifier = Modifier.weight(1f)
                ) { page ->
                    when (page) {
                        0 -> NowRadarView(
                            currentDistrict = currentDistrict,
                            currentGpsLabel = currentGpsLabel,
                            urgentMemories = nowUrgent,
                            nearbyMemories = nowNearby,
                            onOpenDetail = { card -> onOpenDetail(card.memoryId, "", emptyList(), "", "") },
                            onQuickAction = { card, action ->
                                when {
                                    action.contains("复制") -> {
                                        val value = card.aiFields?.pickupOrVoucherCode ?: card.title
                                        NativeKitsService.copyToClipboard(context, value)
                                        showToast("已复制：$value")
                                    }
                                    action.contains("导航") -> {
                                        val opened = GeoNavigationHelper.openMapApp(
                                            context, "system_geo",
                                            card.location?.locationName ?: card.title,
                                            card.location?.latitude, card.location?.longitude
                                        )
                                        if (!opened) showToast("未检测到可用地图应用")
                                    }
                                    else -> onOpenDetail(card.memoryId, "", emptyList(), "", "")
                                }
                            },
                            onRefreshLocation = {
                                locationPermissionLauncher.launch(
                                    arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
                                )
                            }
                        )

                        1 -> Column(modifier = Modifier.fillMaxSize()) {
                            // Expandable Search Bar + Quick Ask Chips
                            AnimatedVisibility(visible = showSearchBar) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = 16.dp, vertical = 6.dp),
                                    verticalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .height(44.dp)
                                            .clip(CircleShape)
                                            .background(MemoraThemeTokens.BgCard)
                                            .border(0.8.dp, MemoraThemeTokens.BorderStrong, CircleShape)
                                            .padding(horizontal = 14.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        Icon(Icons.Rounded.Search, contentDescription = null, tint = MemoraThemeTokens.InkMuted, modifier = Modifier.size(18.dp))
                                        Box(modifier = Modifier.weight(1f)) {
                                            if (searchQuery.isEmpty()) {
                                                Text("问记忆：拼音 xihu、券:西湖、7d、上个月…", fontSize = 13.sp, color = MemoraThemeTokens.InkMuted, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                            }
                                            BasicTextField(
                                                value = searchQuery,
                                                onValueChange = { searchQuery = it },
                                                singleLine = true,
                                                textStyle = TextStyle(fontSize = 14.sp, color = MemoraThemeTokens.InkPrimary),
                                                cursorBrush = SolidColor(MemoraThemeTokens.AccentMint),
                                                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                                                keyboardActions = KeyboardActions(onSearch = {}),
                                                modifier = Modifier.fillMaxWidth()
                                            )
                                        }
                                        if (searchQuery.isNotEmpty()) {
                                            Icon(
                                                Icons.Rounded.Close,
                                                contentDescription = "清除",
                                                tint = MemoraThemeTokens.InkMuted,
                                                modifier = Modifier.size(18.dp).clickable { searchQuery = "" }
                                            )
                                        }
                                    }

                                    Row(
                                        modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        QUICK_ASK_CHIPS.forEach { q ->
                                            Text(
                                                text = q,
                                                fontSize = 12.sp,
                                                color = MemoraThemeTokens.InkSecondary,
                                                modifier = Modifier
                                                    .clip(CircleShape)
                                                    .background(MemoraThemeTokens.BgSubtle)
                                                    .clickable { searchQuery = q }
                                                    .padding(horizontal = 10.dp, vertical = 5.dp)
                                            )
                                        }
                                    }

                                    if (parsedQuery.activeFilters.isNotEmpty()) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                                        ) {
                                            parsedQuery.activeFilters.forEach { f ->
                                                Text(
                                                    text = f,
                                                    fontSize = 11.sp,
                                                    fontWeight = FontWeight.Medium,
                                                    color = MemoraThemeTokens.MintText,
                                                    modifier = Modifier
                                                        .clip(CircleShape)
                                                        .background(MemoraThemeTokens.AccentMintSoft)
                                                        .padding(horizontal = 8.dp, vertical = 3.dp)
                                                )
                                            }
                                        }
                                    }
                                }
                            }

                            // Filter Pills
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .horizontalScroll(rememberScrollState())
                                    .padding(horizontal = 16.dp, vertical = 6.dp),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                if (selectedSpaceFilterId.isNotEmpty()) {
                                    Row(
                                        modifier = Modifier
                                            .height(34.dp)
                                            .clip(CircleShape)
                                            .background(MemoraThemeTokens.AccentMintSoft)
                                            .clickable { selectedSpaceFilterId = ""; selectedSpaceFilterName = "" }
                                            .padding(horizontal = 12.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Text("空间：$selectedSpaceFilterName", fontSize = 12.5.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.MintText)
                                        Icon(Icons.Rounded.Close, contentDescription = null, tint = MemoraThemeTokens.MintText, modifier = Modifier.size(14.dp))
                                    }
                                }
                                FILTER_PILLS.forEach { (key, label) ->
                                    val active = activeFilter == key && selectedSpaceFilterId.isEmpty()
                                    Box(
                                        modifier = Modifier
                                            .height(34.dp)
                                            .clip(CircleShape)
                                            .background(if (active) MemoraThemeTokens.InkPrimary else MemoraThemeTokens.BgCard)
                                            .border(0.5.dp, if (active) MemoraThemeTokens.InkPrimary else MemoraThemeTokens.BorderHairline, CircleShape)
                                            .clickable {
                                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                                activeFilter = key
                                                selectedSpaceFilterId = ""
                                                selectedSpaceFilterName = ""
                                            }
                                            .padding(horizontal = 14.dp),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Text(
                                            text = label,
                                            fontSize = 13.sp,
                                            fontWeight = if (active) FontWeight.Bold else FontWeight.Normal,
                                            color = if (active) MemoraThemeTokens.InkOnDark else MemoraThemeTokens.InkSecondary
                                        )
                                    }
                                }
                            }

                            // 2-Column Masonry Staggered Grid
                            LazyVerticalStaggeredGrid(
                                columns = StaggeredGridCells.Fixed(2),
                                contentPadding = PaddingValues(
                                    start = MemoraThemeTokens.PagePadding,
                                    end = MemoraThemeTokens.PagePadding,
                                    top = 6.dp,
                                    bottom = MemoraThemeTokens.DockBottomClearance
                                ),
                                horizontalArrangement = Arrangement.spacedBy(MemoraThemeTokens.GridGap),
                                verticalItemSpacing = MemoraThemeTokens.GridGap,
                                modifier = Modifier.weight(1f)
                            ) {
                                // Smart Answer Card
                                if (smartAnswer != null) {
                                    item(span = StaggeredGridItemSpan.FullLine, key = "smart_answer") {
                                        Column(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .clip(RoundedCornerShape(16.dp))
                                                .background(MemoraThemeTokens.InsightBg)
                                                .border(0.8.dp, MemoraThemeTokens.InsightBorder, RoundedCornerShape(16.dp))
                                                .clickable {
                                                    recallQueryText = searchQuery
                                                    recallResult = smartAnswer
                                                    activeSheet = HomeModalSheet.Recall
                                                }
                                                .padding(12.dp),
                                            verticalArrangement = Arrangement.spacedBy(4.dp)
                                        ) {
                                            Text(smartAnswer.headline, fontSize = 14.sp, fontWeight = FontWeight.Bold, color = MemoraThemeTokens.InkPrimary)
                                            Text(smartAnswer.detail, fontSize = 12.sp, color = MemoraThemeTokens.InkSecondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                                        }
                                    }
                                } else if (topRec != null && activeFilter == "all" && selectedSpaceFilterId.isEmpty()) {
                                    item(span = StaggeredGridItemSpan.FullLine, key = "top_rec") {
                                        Row(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .clip(CircleShape)
                                                .background(MemoraThemeTokens.BgSubtle)
                                                .clickable {
                                                    scope.launch { pagerState.animateScrollToPage(0) }
                                                }
                                                .padding(horizontal = 14.dp, vertical = 9.dp),
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                                        ) {
                                            Box(modifier = Modifier.size(7.dp).clip(CircleShape).background(MemoraThemeTokens.AccentMint))
                                            Text(
                                                text = topRec.bannerLabel,
                                                fontSize = 12.5.sp,
                                                color = MemoraThemeTokens.InkPrimary,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis,
                                                modifier = Modifier.weight(1f)
                                            )
                                            Text("去此刻 ›", fontSize = 12.sp, color = MemoraThemeTokens.InkSecondary)
                                        }
                                    }
                                }

                                if (feedMemories.isEmpty()) {
                                    item(span = StaggeredGridItemSpan.FullLine, key = "empty_feed") {
                                        Box(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .padding(vertical = 48.dp),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Text("没有找到匹配的记忆", fontSize = 14.sp, color = MemoraThemeTokens.InkMuted)
                                        }
                                    }
                                } else {
                                    items(
                                        items = feedMemories,
                                        key = { it.memoryId },
                                        contentType = { it.visualKind }
                                    ) { card ->
                                        MemoryCardView(
                                            card = card,
                                            onClick = { clicked ->
                                                onOpenDetail(clicked.memoryId, searchQuery, emptyList(), "", "")
                                            }
                                        )
                                    }
                                }
                            }
                        }

                        2 -> SharedStreamView(
                            sharedSpaces = sharedSpaces,
                            sharedMemories = sharedMemories,
                            selectedSharedSpaceId = selectedSharedSpaceId,
                            onSelectSharedSpace = { selectedSharedSpaceId = it },
                            onOpenDetail = { card -> onOpenDetail(card.memoryId, "", emptyList(), "", "") },
                            onCopyInviteCode = { sp ->
                                sp.inviteCode?.let { code ->
                                    NativeKitsService.copyToClipboard(context, code, "MemoraInvite")
                                    showToast("已复制邀请码：$code")
                                }
                            },
                            onOpenCreateSpace = {
                                spaceModalTab = "create"
                                activeSheet = HomeModalSheet.SpaceCreateJoin
                            }
                        )
                    }
                }
            }
        }

        // First-time Orb hint tooltip
        AnimatedVisibility(
            visible = showOrbFirstHint && activeBottomTab == "home" && !showGlobalVoiceOrb && !showOrbSwitchBanner,
            enter = fadeIn(),
            exit = fadeOut(),
            modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 96.dp)
        ) {
            Text(
                text = "点按拾忆 · 长按说话问/存",
                fontSize = 11.5.sp,
                fontWeight = FontWeight.Medium,
                color = MemoraThemeTokens.InkOnDark,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(Color(0xD912131A))
                    .clickable { showOrbFirstHint = false }
                    .padding(horizontal = 12.dp, vertical = 5.dp)
            )
        }

        // 1-Tap SAVE -> ASK Undo Banner
        AnimatedVisibility(
            visible = showOrbSwitchBanner,
            enter = fadeIn() + slideInVertically { it / 2 },
            exit = fadeOut() + slideOutVertically { it / 2 },
            modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 92.dp)
        ) {
            OrbSwitchBanner(
                savedTitle = lastOrbSavedTitle,
                onSwitchToAsk = {
                    showOrbSwitchBanner = false
                    if (lastOrbSavedId.isNotEmpty()) repo.deleteMemory(lastOrbSavedId)
                    val ans = ContextEngineService.smartSearchMemories(lastOrbSavedText, snapshot.getNonDeletedMemories(), repo.getFrecencyMap())
                    if (ans != null) {
                        recallQueryText = lastOrbSavedText
                        recallResult = ans
                        activeSheet = HomeModalSheet.Recall
                    } else {
                        searchQuery = lastOrbSavedText
                        showSearchBar = true
                    }
                }
            )
        }

        // Floating Voice Orb Capsule
        AnimatedVisibility(
            visible = showGlobalVoiceOrb || isGlobalOrbProcessing,
            enter = fadeIn() + slideInVertically { it / 2 },
            exit = fadeOut() + slideOutVertically { it / 2 },
            modifier = Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 96.dp)
        ) {
            GlobalVoiceOrbCapsule(
                isProcessing = isGlobalOrbProcessing,
                intent = globalOrbIntent,
                spokenText = globalOrbText,
                wavePhase = wavePhase
            )
        }

        // Bottom fade scrim so scrolled cards never bleed behind floating dock labels
        Box(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .height(104.dp)
                .background(
                    androidx.compose.ui.graphics.Brush.verticalGradient(
                        listOf(
                            Color.Transparent,
                            MemoraThemeTokens.BgCanvas.copy(alpha = 0.88f),
                            MemoraThemeTokens.BgCanvas
                        )
                    )
                )
        )

        // Floating Bottom Navigation Dock with Central Route B Fluid Plasma Orb
        Box(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(bottom = 10.dp),
            contentAlignment = Alignment.Center
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth(0.86f)
                    .height(54.dp)
                    .shadow(12.dp, CircleShape, ambientColor = MemoraThemeTokens.ShadowFloat, spotColor = MemoraThemeTokens.ShadowFloat)
                    .clip(CircleShape)
                    .background(MemoraThemeTokens.BgOverlayFrost)
                    .border(0.8.dp, MemoraThemeTokens.BorderFrost, CircleShape)
                    .padding(horizontal = 24.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                DockTabButton("拾忆", activeBottomTab == "home") {
                    activeBottomTab = "home"
                }
                Spacer(modifier = Modifier.width(72.dp))
                DockTabButton("空间", activeBottomTab == "spaces") {
                    activeBottomTab = "spaces"
                }
            }

            Box(
                modifier = Modifier
                    .size(66.dp)
                    .pointerInput(Unit) {
                        detectTapGestures(
                            onTap = {
                                showOrbFirstHint = false
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                resetComposer()
                                activeSheet = HomeModalSheet.Capture
                            },
                            onLongPress = {
                                showOrbFirstHint = false
                                haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                                audioPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
                                showGlobalVoiceOrb = true
                                globalOrbText = ""
                                globalOrbIntent = "detecting"
                                val started = NativeKitsService.startVoiceRecognition(
                                    context = context,
                                    onPartial = { p ->
                                        globalOrbText = p
                                        globalOrbIntent = ContextEngineService.classifyVoiceIntent(p)
                                    },
                                    onFinal = { f -> handleGlobalVoiceFinal(f) },
                                    onError = { err ->
                                        showGlobalVoiceOrb = false
                                        showToast(err)
                                    }
                                )
                                if (!started) showGlobalVoiceOrb = false
                            }
                        )
                    },
                contentAlignment = Alignment.Center
            ) {
                FluidPlasmaOrb(
                    orbState = when {
                        isGlobalOrbProcessing -> "thinking"
                        showGlobalVoiceOrb -> globalOrbIntent
                        else -> "idle"
                    },
                    orbSize = 64.dp,
                    darkBackdrop = false
                )
            }
        }

        // Non-blocking Toast Pill
        AnimatedVisibility(
            visible = toastMessage.isNotEmpty(),
            enter = fadeIn(),
            exit = fadeOut(),
            modifier = Modifier.align(Alignment.TopCenter).statusBarsPadding().padding(top = 56.dp)
        ) {
            Text(
                text = toastMessage,
                fontSize = 12.5.sp,
                fontWeight = FontWeight.Medium,
                color = MemoraThemeTokens.InkOnDark,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(Color(0xE012131A))
                    .padding(horizontal = 16.dp, vertical = 8.dp)
            )
        }
    }

    // Single Unified ModalBottomSheet State Machine
    val sheet = activeSheet
    if (sheet != null) {
        ModalBottomSheet(
            onDismissRequest = {
                if (sheet == HomeModalSheet.Capture) NativeKitsService.stopVoiceRecognition()
                isListeningVoice = false
                activeSheet = null
            },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = MemoraThemeTokens.BgCard,
            dragHandle = null
        ) {
            when (sheet) {
                HomeModalSheet.Capture -> CaptureSheetView(
                    capturedTitle = capturedTitle,
                    capturedFileUri = capturedFileUri,
                    captureVoiceText = captureVoiceText,
                    voiceLiveInterim = voiceLiveInterim,
                    isListeningVoice = isListeningVoice,
                    wavePhase = wavePhase,
                    captureLocalOnly = captureLocalOnly,
                    captureLocation = captureLocation,
                    capturedPhotoTakenAt = capturedPhotoTakenAt,
                    capturedPhotoTakenLabel = capturedPhotoTakenLabel,
                    nearbyLandmarkChoices = nearbyLandmarkChoices,
                    isResolvingPoi = isResolvingPoi,
                    captureSpaceId = captureSpaceId,
                    spaces = snapshot.spaces,
                    aiDraft = aiDraft,
                    isAiAnalyzing = isAiAnalyzing,
                    dismissAiGhost = dismissAiGhost,
                    onVoiceTextChange = { text ->
                        captureVoiceText = text
                        dismissAiGhost = false
                        aiDraft = ContextEngineService.inferCaptureDraft(capturedOcrText, text, captureLocation)
                    },
                    onToggleLocalOnly = { captureLocalOnly = it },
                    onSelectSpace = { captureSpaceId = it },
                    onPickPhoto = {
                        photoPickerLauncher.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                    },
                    onTakeCameraPhoto = {
                        val (file, uri) = NativeKitsService.createCameraOutputFile(context)
                        pendingCameraFile = file
                        pendingCameraUri = uri
                        cameraLauncher.launch(uri)
                    },
                    onBindCurrentGps = {
                        locationPermissionLauncher.launch(
                            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
                        )
                    },
                    onSelectLandmark = { poi ->
                        captureLocation = captureLocation?.copy(locationName = poi, isLandmark = true)
                    },
                    onDismissGhost = { dismissAiGhost = true },
                    onVoicePressDown = {
                        audioPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
                        isListeningVoice = true
                        voiceLiveInterim = ""
                        NativeKitsService.startVoiceRecognition(
                            context = context,
                            onPartial = { p -> voiceLiveInterim = p },
                            onFinal = { f ->
                                isListeningVoice = false
                                voiceLiveInterim = ""
                                captureVoiceText = if (captureVoiceText.isBlank()) f else "$captureVoiceText $f"
                                runInstantDraftAndCloudEnrich(capturedOcrText, captureVoiceText, captureLocation, capturedFileUri)
                            },
                            onError = { err ->
                                isListeningVoice = false
                                voiceLiveInterim = ""
                                showToast(err)
                            }
                        )
                    },
                    onVoicePressUp = {
                        NativeKitsService.stopVoiceRecognition()
                        isListeningVoice = false
                    },
                    onSave = { commitCapturedMemory() }
                )

                HomeModalSheet.Recall -> RankedRecallModal(
                    recallQueryText = recallQueryText,
                    recallResult = recallResult,
                    onSelectCard = { card, peers ->
                        activeSheet = null
                        onOpenDetail(card.memoryId, recallQueryText, peers, "", "")
                    },
                    onSwitchToSave = { text ->
                        resetComposer()
                        captureVoiceText = text
                        aiDraft = ContextEngineService.inferCaptureDraft("", text, null)
                        activeSheet = HomeModalSheet.Capture
                    }
                )

                HomeModalSheet.SpaceCreateJoin -> CreateJoinSpaceModal(
                    activeTab = spaceModalTab,
                    newSpaceName = newSpaceNameInput,
                    joinCode = joinInviteCodeInput,
                    onTabChange = { spaceModalTab = it },
                    onNameChange = { newSpaceNameInput = it },
                    onCodeChange = { joinInviteCodeInput = it },
                    onCreate = {
                        val name = newSpaceNameInput.trim()
                        if (name.isEmpty()) {
                            showToast("请输入空间名称")
                        } else {
                            val code = "MEM${(1000..9999).random()}"
                            val sp = SpaceItem(
                                spaceId = "space_${System.currentTimeMillis()}",
                                name = name, spaceType = "shared", memberCount = 1,
                                inviteCode = code, syncVersion = System.currentTimeMillis()
                            )
                            repo.addSpace(sp)
                            NativeKitsService.copyToClipboard(context, code, "MemoraInvite")
                            newSpaceNameInput = ""
                            activeSheet = null
                            showToast("已创建《$name》，邀请码已复制：$code")
                            if (auth.isSignedIn() && AppConfig.isServerConfigured()) {
                                scope.launch { runCatching { SyncService.instance.createSpace(auth.accessToken, name, "shared") } }
                            }
                        }
                    },
                    onJoin = {
                        val code = joinInviteCodeInput.trim()
                        if (code.isEmpty()) {
                            showToast("请输入邀请码")
                        } else if (!auth.isSignedIn() || !AppConfig.isServerConfigured()) {
                            showToast("请先登录云端账户以加入好友空间")
                        } else {
                            scope.launch {
                                runCatching { SyncService.instance.joinSharedSpace(auth.accessToken, code) }
                                    .onSuccess { sp ->
                                        repo.addSpace(sp)
                                        joinInviteCodeInput = ""
                                        activeSheet = null
                                        showToast("已加入《${sp.name}》")
                                    }
                                    .onFailure { showToast("邀请码无效或网络不可用") }
                            }
                        }
                    }
                )

                HomeModalSheet.Account -> AccountLoginModal(
                    isLoggedIn = isLoggedIn,
                    serverConfigured = AppConfig.isServerConfigured(),
                    smsPhone = smsPhoneInput,
                    smsCode = smsCodeInput,
                    smsCooldown = smsCooldown,
                    isSendingSms = isSendingSms,
                    isVerifyingSms = isVerifyingSms,
                    onPhoneChange = { smsPhoneInput = it },
                    onCodeChange = { smsCodeInput = it },
                    onSendSms = {
                        if (!AppConfig.isServerConfigured()) {
                            showToast("未配置云端地址，当前为本地模式")
                            return@AccountLoginModal
                        }
                        isSendingSms = true
                        scope.launch {
                            runCatching { auth.sendSmsOtp(smsPhoneInput.trim()) }
                                .onSuccess { res ->
                                    smsCooldown = res.cooldownSeconds
                                    showToast(res.devCode?.let { "验证码已发送（开发码 $it）" } ?: "验证码已发送")
                                }
                                .onFailure { showToast("发送失败：${it.message}") }
                            isSendingSms = false
                        }
                    },
                    onVerifySms = {
                        isVerifyingSms = true
                        scope.launch {
                            runCatching { auth.verifySmsOtp(smsPhoneInput.trim(), smsCodeInput.trim()) }
                                .onSuccess {
                                    isLoggedIn = true
                                    activeSheet = null
                                    showToast("登录成功，已开启多端同步")
                                    runCatching { SyncService.instance.listSpaces(auth.accessToken) }
                                        .onSuccess { repo.mergeCloudSpaces(it) }
                                }
                                .onFailure { showToast("验证失败：${it.message}") }
                            isVerifyingSms = false
                        }
                    },
                    onSignOut = {
                        auth.signOutLocal()
                        isLoggedIn = false
                        activeSheet = null
                        showToast("已退出登录，本机记忆已保留")
                    }
                )

                HomeModalSheet.Byok -> ByokConfigModal(
                    baseUrl = byokBaseUrl,
                    modelName = byokModelName,
                    apiKey = byokApiKeyInput,
                    onBaseUrlChange = { byokBaseUrl = it },
                    onModelChange = { byokModelName = it },
                    onKeyChange = { byokApiKeyInput = it },
                    onSave = {
                        SecureVaultService.setSecret(VAULT_BYOK_URL, byokBaseUrl.trim())
                        SecureVaultService.setSecret(VAULT_BYOK_MODEL, byokModelName.trim())
                        if (byokApiKeyInput.isNotBlank()) {
                            SecureVaultService.setSecret(VAULT_BYOK_KEY, byokApiKeyInput.trim())
                            hasSavedByokKey = true
                            byokApiKeyInput = ""
                        }
                        activeSheet = null
                        showToast("BYOK 配置已加密保存到本机 Keystore")
                    }
                )
            }
        }
    }
}

@Composable
private fun DockTabButton(label: String, active: Boolean, onClick: () -> Unit) {
    Column(
        modifier = Modifier
            .width(64.dp)
            .clip(CircleShape)
            .clickable { onClick() }
            .padding(vertical = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        Text(
            text = label,
            fontSize = 15.sp,
            fontWeight = if (active) FontWeight.Bold else FontWeight.Medium,
            color = if (active) MemoraThemeTokens.InkPrimary else MemoraThemeTokens.InkMuted
        )
        Box(
            modifier = Modifier
                .width(if (active) 18.dp else 0.dp)
                .height(2.5.dp)
                .clip(CircleShape)
                .background(if (active) MemoraThemeTokens.InkPrimary else Color.Transparent)
        )
    }
}
