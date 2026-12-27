import { common } from '@kit.AbilityKit';
import { promptAction, router } from '@kit.ArkUI';
import {
  AccountLoginModal,
  ByokConfigModal,
  CreateJoinSpaceModal,
  RankedRecallModal,
} from '../components/MemoraModals';
import { MemoryCardView } from '../components/MemoryCardView';
import { NowRadarView } from '../components/NowRadarView';
import { SharedStreamView } from '../components/SharedStreamView';
import { SpacesHubView } from '../components/SpacesHubView';
import { AppConfig } from '../config/AppConfig';
import {
  ByokConfig,
  ContextRecommendation,
  ExtractedFields,
  LocationContext,
  MemoryCard,
  SpaceItem,
} from '../model/MemoraModels';
import {
  ByokAiService,
  MotivationEnrichResponse,
  PhotoVisionResponse,
  PoiCandidateItem,
  RecentMemoryHintPayload,
  ResolvedPoiResponse,
  RouteMemorySummaryPayload,
  RouteVoiceIntentResponse,
} from '../services/ai/ByokAiService';
import { AuthService, SmsSendResult } from '../services/auth/AuthService';
import {
  AiCaptureDraft,
  ContextEngineService,
} from '../services/harmony/ContextEngineService';
import {
  ScoredRecallCandidate,
  SmartSearchAnswer,
} from '../services/harmony/MemoryRecallEngine';
import { HapticFeedback } from '../services/harmony/HapticFeedback';
import {
  ForwardGeocodedPlace,
  GpsSnapshot,
  PhotoExifLocation,
} from '../services/harmony/GeoNavigationHelper';
import {
  NativeKitsService,
  PickedPhotoResult,
} from '../services/harmony/NativeKitsService';
import { SecureVaultService } from '../services/security/SecureVaultService';
import { LocalMemoryRepository } from '../services/storage/LocalMemoryRepository';
import { SyncService } from '../services/storage/SyncService';
import { MemoraTheme } from '../theme/MemoraTheme';

interface FilterPillItem {
  key: string;
  label: string;
}

const FILTER_PILLS: FilterPillItem[] = [
  { key: 'all', label: '全部' },
  { key: 'nearby', label: '附近' },
  { key: 'booking', label: '待预约' },
  { key: 'dining', label: '探店' },
  { key: 'pickup', label: '取件' },
  { key: 'private', label: '私密' },
];

const QUICK_ASK_CHIPS: string[] = [
  '快到期的事',
  '杭州烧烤店叫什么',
  '我车停在哪',
  '取件码是多少',
  '书房书桌',
];

const VAULT_BYOK_URL = 'memora_byok_base_url';
const VAULT_BYOK_MODEL = 'memora_byok_model';
const VAULT_BYOK_KEY = 'memora_byok_api_key';

const TOP_TAB_SLOT_WIDTH = 68;
const TOP_TAB_INDICATOR_BASE = 22;
const TOP_TAB_ANIM_MS = 200;

/**
 * Memora (拾忆) Root Page Coordinator.
 *
 * Clean Architecture:
 * - Delegates Tab 0 (此刻), Tab 1 Cards (拾忆), Tab 2 (共享), Bottom Tab 2 (空间), and Modals
 *   to dedicated single-responsibility components under ets/components/.
 * - Precomputes all derived lists once per state refresh (zero repeated filtering in build()).
 * - Uses native swipeable Tabs + TabsController + HapticFeedback for crisp flagship interaction.
 */
@Entry
@Component
struct Index {
  // Navigation state: Bottom ('home' | 'spaces') & Swipeable Top Tabs (0=此刻 | 1=拾忆 | 2=共享)
  @State activeBottomTab: string = 'home';
  @State topTabIndex: number = 1;
  @State indicatorProgress: number = 1;
  @State activeFilter: string = 'all';
  @State selectedSpaceFilterId: string = '';
  @State selectedSpaceFilterName: string = '';
  @State selectedSharedSpaceId: string = '';
  @State showSearchBar: boolean = false;
  @State searchQuery: string = '';
  @State smartSearchAnswer: SmartSearchAnswer | null = null;
  @State currentDistrict: string = '西湖商圈';
  @State currentGpsLabel: string = '未定位';

  // Precomputed View Slices (Updated once in refreshFeed() for 60/120fps scrolling)
  @State leftMemories: MemoryCard[] = [];
  @State rightMemories: MemoryCard[] = [];
  @State nowUrgentMemories: MemoryCard[] = [];
  @State nowNearbyMemories: MemoryCard[] = [];
  @State sharedMemories: MemoryCard[] = [];
  @State sharedSpaces: SpaceItem[] = [];
  @State spaces: SpaceItem[] = [];
  @State activeMemoryCount: number = 0;
  @State locatedMemoryCount: number = 0;
  @State privateMemoryCount: number = 0;
  @State topRecommendation: ContextRecommendation | null = null;

  // Voice + EXIF + Vision Capture Sheet state
  @State showCaptureSheet: boolean = false;
  @State capturedTitle: string = '直接按住说话即可，无需先选图';
  @State capturedFileUri: string = '';
  @State capturedSandboxPath: string = '';
  @State capturedByteSize: number = 0;
  @State capturedOcrText: string = '';
  @State captureVoiceText: string = '';
  @State voiceLiveInterim: string = '';
  @State isListeningVoice: boolean = false;
  @State wavePhase: number = 0;
  @State captureLocalOnly: boolean = false;
  @State captureLocation: LocationContext | null = null;
  @State capturedPhotoTakenAt: string = '';
  @State capturedPhotoTakenLabel: string = '';
  @State nearbyLandmarkChoices: string[] = [];
  @State isResolvingPoi: boolean = false;
  @State captureNearbyCount: number = 0;
  @State captureSpaceId: string = '';
  @State aiDraft: AiCaptureDraft | null = null;
  @State isAiAnalyzing: boolean = false;
  @State dismissAiGhost: boolean = false;

  // Global Siri Orb Long-Press Overlay & Ranked Recall Sheet
  @State showGlobalVoiceOrb: boolean = false;
  @State isGlobalOrbListening: boolean = false;
  @State isGlobalOrbProcessing: boolean = false;
  @State globalOrbText: string = '';
  @State globalOrbIntent: string = 'detecting';
  @State showRecallSheet: boolean = false;
  @State recallResult: SmartSearchAnswer | null = null;
  @State recallQueryText: string = '';
  @State lastOrbSavedId: string = '';
  @State lastOrbSavedTitle: string = '';
  @State lastOrbSavedText: string = '';
  @State showOrbSwitchBanner: boolean = false;

  // Dedicated Focused Modal States
  @State showCreateJoinSheet: boolean = false;
  @State spaceModalTab: string = 'create';
  @State newSpaceNameInput: string = '';
  @State joinInviteCodeInput: string = '';

  @State showAccountSheet: boolean = false;
  @State isLoggedIn: boolean = false;
  @State smsPhoneInput: string = '+8613800138000';
  @State smsCodeInput: string = '';
  @State smsCooldown: number = 0;
  @State isSendingSms: boolean = false;
  @State isVerifyingSms: boolean = false;

  @State showByokSheet: boolean = false;
  @State byokBaseUrl: string = 'https://api-inference.modelscope.cn/v1';
  @State byokModelName: string = 'Qwen/Qwen3.8-Flash-Next';
  @State byokApiKeyInput: string = '';
  @State hasSavedByokKey: boolean = false;

  private topTabsController: TabsController = new TabsController();
  private tabsMountIndex: number = 1;
  private tabsViewportWidth: number = 360;
  private lastGps: GpsSnapshot | null = null;
  private smsTimerId: number = -1;
  private waveTimerId: number = -1;
  private aiDebounceTimerId: number = -1;
  private globalOrbFallbackTimerId: number = -1;
  private orbSwitchBannerTimerId: number = -1;
  private globalOrbCommitted: boolean = false;
  private voicePrefixBeforeHold: string = '';
  private aiRequestSeq: number = 0;

  aboutToAppear(): void {
    this.refreshFeed();
    this.initSessionAndContext();
  }

  onPageShow(): void {
    this.refreshFeed();
  }

  aboutToDisappear(): void {
    this.clearAllTimers();
    NativeKitsService.shutdownVoiceEngine();
  }

  private getAbilityContext(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  private clearAllTimers(): void {
    if (this.smsTimerId !== -1) {
      clearInterval(this.smsTimerId);
      this.smsTimerId = -1;
    }
    if (this.waveTimerId !== -1) {
      clearInterval(this.waveTimerId);
      this.waveTimerId = -1;
    }
    if (this.aiDebounceTimerId !== -1) {
      clearTimeout(this.aiDebounceTimerId);
      this.aiDebounceTimerId = -1;
    }
    if (this.globalOrbFallbackTimerId !== -1) {
      clearTimeout(this.globalOrbFallbackTimerId);
      this.globalOrbFallbackTimerId = -1;
    }
    if (this.orbSwitchBannerTimerId !== -1) {
      clearTimeout(this.orbSwitchBannerTimerId);
      this.orbSwitchBannerTimerId = -1;
    }
  }

  private startSmsCooldown(seconds: number): void {
    if (this.smsTimerId !== -1) {
      clearInterval(this.smsTimerId);
    }
    this.smsCooldown = seconds;
    this.smsTimerId = setInterval(() => {
      if (this.smsCooldown <= 1) {
        this.smsCooldown = 0;
        clearInterval(this.smsTimerId);
        this.smsTimerId = -1;
      } else {
        this.smsCooldown -= 1;
      }
    }, 1000);
  }

  private startWaveAnimation(): void {
    if (this.waveTimerId !== -1) {
      clearInterval(this.waveTimerId);
    }
    this.waveTimerId = setInterval(() => {
      this.wavePhase = (this.wavePhase + 1) % 4;
    }, 180);
  }

  private stopWaveAnimation(): void {
    if (this.waveTimerId !== -1) {
      clearInterval(this.waveTimerId);
      this.waveTimerId = -1;
    }
  }

  // ==================== DATA & STATE REFRESH (PRECOMPUTED SLICES) ====================

  private refreshFeed(): void {
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    const allActive: MemoryCard[] = repo.getActiveMemories();
    this.spaces = repo.getSpaces();
    this.sharedSpaces = this.spaces.filter((s: SpaceItem) => s.spaceType === 'shared');
    this.activeMemoryCount = allActive.length;
    this.locatedMemoryCount = repo.getLocatedMemoryCount();
    this.privateMemoryCount = repo.getPrivateMemoryCount();

    // 1. Feed Tab (拾忆): Search or filtered 2-column masonry
    let feedList: MemoryCard[] = [];
    if (this.searchQuery.trim().length > 0) {
      const smartAns: SmartSearchAnswer | null = ContextEngineService.smartSearchMemories(
        this.searchQuery,
        repo.getMemories()
      );
      this.smartSearchAnswer = smartAns;
      feedList = smartAns !== null
        ? smartAns.matchedCards
        : repo.searchMemories(this.searchQuery, 'feed', this.activeFilter, this.selectedSpaceFilterId);
    } else {
      this.smartSearchAnswer = null;
      feedList = repo.searchMemories('', 'feed', this.activeFilter, this.selectedSpaceFilterId);
    }

    const left: MemoryCard[] = [];
    const right: MemoryCard[] = [];
    for (let i: number = 0; i < feedList.length; i++) {
      if (i % 2 === 0) {
        left.push(feedList[i]);
      } else {
        right.push(feedList[i]);
      }
    }
    this.leftMemories = left;
    this.rightMemories = right;

    // 2. Now Radar Tab (此刻): Temporary/Urgent items + Distance-sorted Nearby items
    const nonPrivate: MemoryCard[] = allActive.filter((m: MemoryCard) => m.privacy !== 'local_only');
    this.nowUrgentMemories = nonPrivate.filter(
      (m: MemoryCard) =>
        m.lifecycle === 'temp' ||
        m.category === 'parking' ||
        (m.urgencyBadge !== undefined && m.urgencyBadge.length > 0)
    );
    const nearby: MemoryCard[] = nonPrivate.filter((m: MemoryCard) => m.location !== undefined);
    nearby.sort((a: MemoryCard, b: MemoryCard) => {
      const da: number = a.location?.distanceMeters ?? 999999;
      const db: number = b.location?.distanceMeters ?? 999999;
      return da - db;
    });
    this.nowNearbyMemories = nearby;

    // 3. Shared Stream Tab (共享): All shared-space memories
    this.sharedMemories = allActive.filter((m: MemoryCard) => m.isSharedSpace);

    this.topRecommendation = ContextEngineService.computeTopRecommendation(
      repo.getMemories(),
      this.currentDistrict
    );
  }

  private switchTopTab(idx: number): void {
    const clamped: number = Math.max(0, Math.min(2, idx));
    if (this.topTabIndex === clamped && Math.abs(this.indicatorProgress - clamped) < 0.01) {
      return;
    }
    HapticFeedback.tabSwitch();
    this.topTabIndex = clamped;
    this.tabsMountIndex = clamped;
    animateTo({ duration: TOP_TAB_ANIM_MS, curve: Curve.FastOutSlowIn }, () => {
      this.indicatorProgress = clamped;
    });
    this.topTabsController.changeIndex(clamped);
  }

  private computeTabScale(tabIdx: number): number {
    const dist: number = Math.min(1, Math.abs(this.indicatorProgress - tabIdx));
    return 1.0 + (1 - dist) * 0.14;
  }

  private computeTabOpacity(tabIdx: number): number {
    const dist: number = Math.min(1, Math.abs(this.indicatorProgress - tabIdx));
    return 0.48 + (1 - dist) * 0.52;
  }

  private computeIndicatorWidth(): number {
    const clamped: number = Math.max(0, Math.min(2, this.indicatorProgress));
    const frac: number = clamped - Math.floor(clamped);
    const stretch: number = Math.sin(frac * Math.PI) * 14;
    return TOP_TAB_INDICATOR_BASE + stretch;
  }

  private computeIndicatorOffsetX(): number {
    const clamped: number = Math.max(0, Math.min(2, this.indicatorProgress));
    const width: number = this.computeIndicatorWidth();
    const centerX: number = clamped * TOP_TAB_SLOT_WIDTH + TOP_TAB_SLOT_WIDTH / 2;
    return centerX - width / 2;
  }

  private async initSessionAndContext(): Promise<void> {
    const auth: AuthService = AuthService.getInstance();
    this.isLoggedIn = await auth.restoreSession();

    const savedUrl: string = await SecureVaultService.getSecret(VAULT_BYOK_URL);
    const savedModel: string = await SecureVaultService.getSecret(VAULT_BYOK_MODEL);
    const savedKey: string = await SecureVaultService.getSecret(VAULT_BYOK_KEY);
    if (savedUrl.length > 0) {
      this.byokBaseUrl = savedUrl;
    }
    if (savedModel.length > 0) {
      this.byokModelName = savedModel;
    }
    this.hasSavedByokKey = savedKey.length > 0;

    await this.refreshCurrentGps(false);
    if (this.isLoggedIn) {
      await this.syncPushAndLocationContext();
    }
  }

  private async refreshCurrentGps(showToastFeedback: boolean): Promise<void> {
    const gps: GpsSnapshot | null = await NativeKitsService.getCurrentGps(
      this.getAbilityContext(),
      true
    );
    if (gps !== null) {
      this.lastGps = gps;
      if (gps.resolvedAddress !== undefined) {
        this.currentDistrict = gps.resolvedAddress.businessDistrict;
        this.currentGpsLabel = gps.resolvedAddress.placeName;
      } else {
        this.currentGpsLabel = `${gps.latitude.toFixed(3)}°, ${gps.longitude.toFixed(3)}°`;
      }
      LocalMemoryRepository.getInstance().updateDistancesAgainstGps(gps.latitude, gps.longitude);
      this.refreshFeed();
      if (showToastFeedback) {
        promptAction.showToast({ message: `已更新当前定位：${this.currentGpsLabel}` });
      }
    } else if (showToastFeedback) {
      promptAction.showToast({ message: '未获取到定位权限，请在系统设置中允许位置权限' });
    }
  }

  private async syncPushAndLocationContext(): Promise<void> {
    const auth: AuthService = AuthService.getInstance();
    if (!auth.isSignedIn()) {
      return;
    }
    const token: string = auth.getAccessToken();
    const sync: SyncService = SyncService.getInstance();

    const cloudSpaces: SpaceItem[] = await sync.listSpaces(token).catch(() => []);
    if (cloudSpaces.length > 0) {
      LocalMemoryRepository.getInstance().mergeCloudSpaces(cloudSpaces);
      this.refreshFeed();
    }

    const pushToken: string = await NativeKitsService.getHarmonyPushToken();
    if (pushToken.length > 0) {
      await sync.registerPushToken(token, 'harmonyos_phone', pushToken).catch(() => {});
    }

    if (this.lastGps !== null) {
      const cloudRecs: ContextRecommendation[] = await sync
        .fetchCloudContextRecommendations(
          token,
          this.lastGps.latitude,
          this.lastGps.longitude,
          this.currentDistrict
        )
        .catch(() => []);
      if (cloudRecs.length > 0) {
        this.topRecommendation = cloudRecs[0];
      }
    }
  }

  private openDetail(
    card: MemoryCard,
    fromRec: ContextRecommendation | null,
    recallQuery: string = '',
    recallPeerIds: string[] = []
  ): void {
    router.pushUrl({
      url: 'pages/MemoryDetailPage',
      params: {
        memoryId: card.memoryId,
        fromPushTitle: fromRec !== null ? fromRec.pushTitle : '',
        fromPushBody: fromRec !== null ? fromRec.pushBody : '',
        recallQuery,
        recallPeerIds,
      },
    });
  }

  private async handleNowQuickAction(card: MemoryCard, actionLabel: string): Promise<void> {
    if (actionLabel.includes('复制')) {
      const text: string = card.aiFields?.pickupOrVoucherCode ?? card.title;
      await NativeKitsService.copyToClipboard(text);
      promptAction.showToast({ message: `已复制：${text}` });
      return;
    }
    this.openDetail(card, null);
  }

  // ==================== GLOBAL SIRI ORB (LIVE AI SAVE vs ASK) ====================

  private async startGlobalOrbVoice(): Promise<void> {
    if (this.isGlobalOrbListening || this.isGlobalOrbProcessing) {
      return;
    }
    HapticFeedback.orbEngage();
    if (this.globalOrbFallbackTimerId !== -1) {
      clearTimeout(this.globalOrbFallbackTimerId);
      this.globalOrbFallbackTimerId = -1;
    }
    this.globalOrbCommitted = false;
    this.showCaptureSheet = false;
    this.showGlobalVoiceOrb = true;
    this.isGlobalOrbListening = true;
    this.isGlobalOrbProcessing = false;
    this.globalOrbText = '';
    this.globalOrbIntent = 'detecting';
    this.startWaveAnimation();

    const started: boolean = await NativeKitsService.startPressHoldVoice(
      this.getAbilityContext(),
      (partial: string) => {
        if (!this.globalOrbCommitted) {
          this.globalOrbText = partial;
          this.globalOrbIntent = ContextEngineService.classifyVoiceIntent(partial);
        }
      },
      (finalText: string) => {
        this.isGlobalOrbListening = false;
        this.stopWaveAnimation();
        if (this.globalOrbFallbackTimerId !== -1) {
          clearTimeout(this.globalOrbFallbackTimerId);
          this.globalOrbFallbackTimerId = -1;
        }
        const chosen: string = finalText.trim().length > 0 ? finalText.trim() : this.globalOrbText.trim();
        if (chosen.length > 0) {
          this.globalOrbText = chosen;
          this.executeGlobalOrbIntent(chosen);
        } else if (!this.globalOrbCommitted) {
          this.showGlobalVoiceOrb = false;
          promptAction.showToast({ message: '未听到内容，长按光球可直接说话' });
        }
      },
      (errMsg: string) => {
        this.isGlobalOrbListening = false;
        this.stopWaveAnimation();
        if (!this.globalOrbCommitted) {
          this.showGlobalVoiceOrb = false;
          promptAction.showToast({ message: errMsg });
        }
      }
    );

    if (!started) {
      this.isGlobalOrbListening = false;
      this.stopWaveAnimation();
      this.showGlobalVoiceOrb = false;
    }
  }

  private finishGlobalOrbVoice(): void {
    if (!this.isGlobalOrbListening) {
      return;
    }
    HapticFeedback.lightTap();
    NativeKitsService.finishPressHoldVoice();
    this.isGlobalOrbListening = false;
    this.stopWaveAnimation();
    this.globalOrbFallbackTimerId = setTimeout(() => {
      this.globalOrbFallbackTimerId = -1;
      if (!this.globalOrbCommitted) {
        const spoken: string = this.globalOrbText.trim();
        if (spoken.length > 0) {
          this.executeGlobalOrbIntent(spoken);
        } else {
          this.showGlobalVoiceOrb = false;
        }
      }
    }, 1200);
  }

  private async executeGlobalOrbIntent(
    spokenText: string,
    forcedIntent?: 'ask' | 'save'
  ): Promise<void> {
    if (forcedIntent === undefined && (this.globalOrbCommitted || this.isGlobalOrbProcessing)) {
      return;
    }
    this.globalOrbCommitted = true;
    this.isGlobalOrbProcessing = true;
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    const allMemories: MemoryCard[] = repo.getMemories();

    let intent: 'ask' | 'save' = forcedIntent ?? ContextEngineService.classifyVoiceIntent(spokenText);
    let aiMatchedIds: string[] = [];
    let aiDirectAnswer: string | null = null;

    if (forcedIntent === undefined) {
      const memSummaries: RouteMemorySummaryPayload[] = allMemories.slice(0, 20).map((m: MemoryCard) => {
        const s: RouteMemorySummaryPayload = {
          memoryId: m.memoryId,
          title: m.title,
          userNote: m.userNote,
          category: m.category,
          locationName: m.location?.locationName,
          capturedAt: m.capturedTimeLabel ?? m.capturedAt ?? m.updatedAtLabel,
          urgencyBadge: m.urgencyBadge,
        };
        return s;
      });
      try {
        const routeRes: RouteVoiceIntentResponse = await new ByokAiService().routeVoiceIntentViaServer(
          AppConfig.SERVER_BASE_URL,
          spokenText,
          memSummaries
        );
        intent = routeRes.intent;
        aiMatchedIds = routeRes.matchedMemoryIds;
        aiDirectAnswer = routeRes.directAnswer;
      } catch (_err) {
        // Offline fallback keeps sharpened local decision
      }
    }

    this.globalOrbIntent = intent;

    if (intent === 'ask') {
      let ans: SmartSearchAnswer | null = null;
      if (aiMatchedIds.length > 0) {
        const aiCands: ScoredRecallCandidate[] = [];
        for (let i: number = 0; i < aiMatchedIds.length; i++) {
          const found: MemoryCard | undefined = repo.getMemoryById(aiMatchedIds[i]);
          if (found !== undefined && found.lifecycle !== 'deleted') {
            const c: ScoredRecallCandidate = {
              card: found,
              score: 20 - i * 3,
              matchPercent: Math.max(70, 98 - i * 8),
            };
            aiCands.push(c);
          }
        }
        if (aiCands.length > 0) {
          ans = {
            headline: `AI 语义召回：《${aiCands[0].card.title}》`,
            detail: aiDirectAnswer ?? `为你从记忆库中找到 ${aiCands.length} 条最相关记录。`,
            matchedCards: aiCands.map((c: ScoredRecallCandidate) => c.card),
            candidates: aiCands,
            isHighConfidence: aiCands.length === 1,
          };
        }
      }

      if (ans === null) {
        ans = ContextEngineService.smartSearchMemories(spokenText, allMemories);
      }

      this.isGlobalOrbProcessing = false;
      this.showGlobalVoiceOrb = false;

      if (ans === null || ans.candidates.length === 0) {
        this.activeBottomTab = 'home';
        this.switchTopTab(1);
        this.showSearchBar = true;
        this.searchQuery = spokenText;
        this.refreshFeed();
        promptAction.showToast({ message: `暂未找到与“${spokenText}”相关的记忆` });
        return;
      }

      if (ans.isHighConfidence) {
        const topCard: MemoryCard = ans.candidates[0].card;
        const peerIds: string[] = ans.candidates
          .slice(1, 5)
          .map((c: ScoredRecallCandidate) => c.card.memoryId);
        this.openDetail(topCard, null, spokenText, peerIds);
      } else {
        this.recallQueryText = spokenText;
        this.recallResult = ans;
        this.showRecallSheet = true;
      }
      return;
    }

    // SAVE MODE: 0ms Optimistic Save + Async AI Motivation & Web Cover Enrichment
    const isRightHereMoment: boolean =
      spokenText.includes('停车') ||
      spokenText.includes('车位') ||
      spokenText.includes('车库') ||
      spokenText.includes('这里') ||
      spokenText.includes('这家') ||
      spokenText.includes('刚才');

    const rightHereLoc: LocationContext | undefined =
      isRightHereMoment && this.lastGps !== null
        ? {
            locationName: this.lastGps.resolvedAddress?.placeName ?? this.currentGpsLabel,
            businessDistrict: this.lastGps.resolvedAddress?.businessDistrict ?? this.currentDistrict,
            fullAddress: this.lastGps.resolvedAddress?.fullAddress,
            latitude: this.lastGps.latitude,
            longitude: this.lastGps.longitude,
            source: 'device_gps',
            geofenceRadiusMeters: 500,
            geofenceEnabled: true,
            distanceMeters: 0,
          }
        : undefined;

    const initialDraft: AiCaptureDraft = ContextEngineService.inferCaptureDraft('', spokenText, rightHereLoc);
    const savedCard: MemoryCard = repo.addCapturedMemory(
      initialDraft.suggestedTitle,
      spokenText,
      false,
      '',
      '',
      rightHereLoc,
      initialDraft.spaceId,
      initialDraft
    );

    this.isGlobalOrbProcessing = false;
    this.showGlobalVoiceOrb = false;
    this.activeBottomTab = 'home';
    this.switchTopTab(1);
    this.refreshFeed();

    this.lastOrbSavedId = savedCard.memoryId;
    this.lastOrbSavedTitle = savedCard.title;
    this.lastOrbSavedText = spokenText;
    this.showOrbSwitchBanner = true;
    if (this.orbSwitchBannerTimerId !== -1) {
      clearTimeout(this.orbSwitchBannerTimerId);
    }
    this.orbSwitchBannerTimerId = setTimeout(() => {
      this.showOrbSwitchBanner = false;
      this.orbSwitchBannerTimerId = -1;
    }, 5500);

    promptAction.showToast({ message: `已记住《${savedCard.title}》，AI 正在配图与查地址…` });

    const recentList: MemoryCard[] = repo
      .getActiveMemories()
      .filter((m: MemoryCard) => m.memoryId !== savedCard.memoryId)
      .slice(0, 6);
    const recentHints: RecentMemoryHintPayload[] = recentList.map((m: MemoryCard) => {
      const h: RecentMemoryHintPayload = {
        memoryId: m.memoryId,
        title: m.title,
        category: m.category,
        locationName: m.location?.locationName,
      };
      return h;
    });
    const auth: AuthService = AuthService.getInstance();

    new ByokAiService()
      .enrichMotivationViaServer(
        AppConfig.SERVER_BASE_URL,
        auth.isSignedIn() ? auth.getAccessToken() : '',
        spokenText,
        '',
        false,
        this.currentDistrict,
        recentHints
      )
      .then(async (motiveResp: MotivationEnrichResponse) => {
        const enrichedDraft: AiCaptureDraft = ContextEngineService.mergeMotivationEnrichIntoDraft(
          initialDraft,
          motiveResp,
          recentList
        );
        let localCoverUri: string = '';
        if (enrichedDraft.remoteCoverImageUrl !== undefined && enrichedDraft.remoteCoverImageUrl.length > 0) {
          localCoverUri = await NativeKitsService.downloadImageToSandbox(
            this.getAbilityContext(),
            enrichedDraft.remoteCoverImageUrl
          );
        }
        let resolvedPlaceLoc: LocationContext | undefined = rightHereLoc;
        if (
          !isRightHereMoment &&
          enrichedDraft.inferredLocationName !== undefined &&
          enrichedDraft.inferredLocationName.length >= 2
        ) {
          const geo: ForwardGeocodedPlace | null = await NativeKitsService.forwardGeocodePlace(
            enrichedDraft.inferredLocationName,
            this.currentDistrict
          );
          if (geo !== null) {
            const dist: number | undefined =
              this.lastGps !== null
                ? NativeKitsService.computeDistanceMeters(
                    this.lastGps.latitude,
                    this.lastGps.longitude,
                    geo.latitude,
                    geo.longitude
                  )
                : undefined;
            resolvedPlaceLoc = {
              locationName: geo.placeName,
              businessDistrict: geo.businessDistrict,
              fullAddress: geo.fullAddress,
              latitude: geo.latitude,
              longitude: geo.longitude,
              source: 'inferred',
              geofenceRadiusMeters: 500,
              geofenceEnabled: true,
              distanceMeters: dist,
            };
          } else {
            resolvedPlaceLoc = {
              locationName: enrichedDraft.inferredLocationName,
              businessDistrict: '目标地点',
              source: 'inferred',
              geofenceRadiusMeters: 500,
              geofenceEnabled: true,
            };
          }
        }
        repo.applyAsyncAiEnrichment(savedCard.memoryId, enrichedDraft, localCoverUri, resolvedPlaceLoc);
        this.refreshFeed();
        if (localCoverUri.length > 0) {
          promptAction.showToast({ message: `已为《${enrichedDraft.suggestedTitle}》配好实拍图` });
        }
      })
      .catch(() => {});
  }

  // ==================== CAPTURE SHEET HANDLERS ====================

  private openCaptureModal(): void {
    HapticFeedback.lightTap();
    this.capturedTitle = '直接按住说话即可，或选图自动看懂画面';
    this.capturedFileUri = '';
    this.capturedSandboxPath = '';
    this.capturedByteSize = 0;
    this.capturedOcrText = '';
    this.captureVoiceText = '';
    this.voiceLiveInterim = '';
    this.isListeningVoice = false;
    this.captureLocalOnly = false;
    this.captureLocation = null;
    this.capturedPhotoTakenAt = '';
    this.capturedPhotoTakenLabel = '';
    this.nearbyLandmarkChoices = [];
    this.isResolvingPoi = false;
    this.captureNearbyCount = 0;
    this.captureSpaceId = '';
    this.aiDraft = null;
    this.isAiAnalyzing = false;
    this.dismissAiGhost = false;
    this.showCaptureSheet = true;
  }

  private scheduleDebouncedAiGuess(): void {
    if (this.aiDebounceTimerId !== -1) {
      clearTimeout(this.aiDebounceTimerId);
    }
    this.aiDebounceTimerId = setTimeout(() => {
      this.aiDebounceTimerId = -1;
      this.triggerAiIntentGuess();
    }, 650);
  }

  private triggerAiIntentGuess(): void {
    const ocr: string = this.capturedOcrText.trim();
    const note: string = this.captureVoiceText.trim();
    if (ocr.length === 0 && note.length === 0 && this.captureLocation === null && this.capturedFileUri.length === 0) {
      this.aiDraft = null;
      return;
    }

    const locCtx: LocationContext | undefined = this.captureLocation ?? undefined;
    const instantDraft: AiCaptureDraft = ContextEngineService.inferCaptureDraft(ocr, note, locCtx);
    this.aiDraft = instantDraft;
    if (this.captureSpaceId.length === 0) {
      this.captureSpaceId = instantDraft.spaceId;
    }
    if (this.capturedFileUri.length > 0 && instantDraft.suggestedTitle.length > 0) {
      this.capturedTitle = instantDraft.suggestedTitle;
    }
    this.captureNearbyCount = LocalMemoryRepository.getInstance().findNearbyMemories(
      locCtx?.latitude,
      locCtx?.longitude,
      locCtx?.businessDistrict ?? instantDraft.inferredDistrict
    ).length;

    if (this.captureLocalOnly || ByokAiService.isLikelySensitive(ocr)) {
      this.isAiAnalyzing = false;
      return;
    }

    const seq: number = ++this.aiRequestSeq;
    this.runLiveAiEnhancement(seq, ocr, note, instantDraft);
  }

  private async runLiveAiEnhancement(
    seq: number,
    ocr: string,
    note: string,
    baseDraft: AiCaptureDraft
  ): Promise<void> {
    const aiSvc: ByokAiService = new ByokAiService();
    const savedKey: string = await SecureVaultService.getSecret(VAULT_BYOK_KEY);
    const auth: AuthService = AuthService.getInstance();
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    const recentList: MemoryCard[] = repo.getActiveMemories().slice(0, 6);
    const recentHints: RecentMemoryHintPayload[] = recentList.map((m: MemoryCard) => {
      const hint: RecentMemoryHintPayload = {
        memoryId: m.memoryId,
        title: m.title,
        category: m.category,
        locationName: m.location?.locationName,
      };
      return hint;
    });

    this.isAiAnalyzing = true;
    try {
      const hasLocal: boolean = this.capturedFileUri.length > 0;
      if (hasLocal && this.capturedSandboxPath.length > 0 && !this.captureLocalOnly) {
        const b64: string = await NativeKitsService.encodeCompressedPhotoBase64(this.capturedSandboxPath);
        if (b64.length > 0 && seq === this.aiRequestSeq && this.showCaptureSheet) {
          const visionRes: PhotoVisionResponse = await aiSvc.analyzePhotoVisionViaServer(
            AppConfig.SERVER_BASE_URL,
            b64,
            ocr,
            note,
            this.captureLocation?.locationName ?? '',
            this.capturedPhotoTakenLabel.length > 0 ? this.capturedPhotoTakenLabel : this.capturedPhotoTakenAt
          );
          if (seq === this.aiRequestSeq && this.showCaptureSheet) {
            const visionDraft: AiCaptureDraft = ContextEngineService.mergePhotoVisionIntoDraft(
              baseDraft,
              visionRes
            );
            this.aiDraft = visionDraft;
            if (visionDraft.suggestedTitle.length > 0) {
              this.capturedTitle = visionDraft.suggestedTitle;
            }
            if (visionRes.sceneDesc.length > 0 && this.capturedOcrText.length === 0) {
              this.capturedOcrText = `${visionRes.sceneDesc} ${visionRes.implicitTags.join(' ')}`.trim();
            }
            if (this.captureSpaceId.length === 0) {
              this.captureSpaceId = visionDraft.spaceId;
            }
            return;
          }
        }
      }

      if (ocr.length === 0 && note.length === 0) {
        return;
      }

      const motiveResp: MotivationEnrichResponse = await aiSvc.enrichMotivationViaServer(
        AppConfig.SERVER_BASE_URL,
        auth.isSignedIn() ? auth.getAccessToken() : '',
        note,
        ocr,
        hasLocal,
        this.currentDistrict,
        recentHints
      );

      if (seq === this.aiRequestSeq && this.showCaptureSheet) {
        let merged: AiCaptureDraft = ContextEngineService.mergeMotivationEnrichIntoDraft(
          baseDraft,
          motiveResp,
          recentList
        );
        if (savedKey.length > 0 && ocr.length > 0) {
          const cfg: ByokConfig = {
            baseUrl: this.byokBaseUrl,
            model: this.byokModelName,
            dailyLimit: 50,
            wifiOnly: false,
          };
          const extracted: ExtractedFields | null = await aiSvc
            .enhanceDirectlyWithUserKey(cfg, savedKey, ocr, note)
            .catch(() => null);
          if (extracted !== null) {
            merged = ContextEngineService.mergeCloudAiIntoDraft(merged, extracted);
          }
        }
        if (
          this.capturedFileUri.length === 0 &&
          merged.remoteCoverImageUrl !== undefined &&
          merged.remoteCoverImageUrl.length > 0
        ) {
          const downloaded: string = await NativeKitsService.downloadImageToSandbox(
            this.getAbilityContext(),
            merged.remoteCoverImageUrl
          );
          if (downloaded.length > 0 && seq === this.aiRequestSeq && this.showCaptureSheet) {
            this.capturedFileUri = downloaded;
          }
        }
        this.aiDraft = merged;
        if (merged.suggestedTitle.length > 0) {
          this.capturedTitle = merged.suggestedTitle;
        }
        if (this.captureSpaceId.length === 0) {
          this.captureSpaceId = merged.spaceId;
        }
      }
    } catch (_err) {
      // Gracefully keep instant draft
    } finally {
      if (seq === this.aiRequestSeq) {
        this.isAiAnalyzing = false;
      }
    }
  }

  private async handlePickRealPhoto(): Promise<void> {
    HapticFeedback.lightTap();
    try {
      const picked: PickedPhotoResult | null = await NativeKitsService.pickScreenshotAndRunOcr(
        this.getAbilityContext()
      );
      if (picked === null) {
        return;
      }
      this.capturedFileUri = picked.fileUri;
      this.capturedSandboxPath = picked.sandboxPath;
      this.capturedByteSize = picked.byteSize;
      this.capturedOcrText = picked.ocrText;
      this.capturedPhotoTakenAt = picked.photoTakenAt ?? '';
      this.capturedPhotoTakenLabel = picked.photoTakenLabel ?? '';
      this.nearbyLandmarkChoices = [];
      this.dismissAiGhost = false;

      if (picked.exifLocation !== undefined) {
        const exif: PhotoExifLocation = picked.exifLocation;
        const distMeters: number | undefined =
          this.lastGps !== null
            ? NativeKitsService.computeDistanceMeters(
                this.lastGps.latitude,
                this.lastGps.longitude,
                exif.latitude,
                exif.longitude
              )
            : undefined;
        this.captureLocation = {
          locationName: exif.placeName,
          businessDistrict: exif.businessDistrict,
          fullAddress: exif.fullAddress,
          latitude: exif.latitude,
          longitude: exif.longitude,
          source: 'photo_exif',
          isLandmark: false,
          photoTakenAt: this.capturedPhotoTakenAt.length > 0 ? this.capturedPhotoTakenAt : exif.takenAt,
          geofenceRadiusMeters: 500,
          geofenceEnabled: true,
          distanceMeters: distMeters,
        };
        this.isResolvingPoi = true;
        new ByokAiService()
          .resolveScenicPoiViaServer(
            AppConfig.SERVER_BASE_URL,
            exif.latitude,
            exif.longitude,
            exif.fullAddress,
            exif.businessDistrict
          )
          .then((poiRes: ResolvedPoiResponse) => {
            this.isResolvingPoi = false;
            if (!this.showCaptureSheet || this.captureLocation === null) {
              return;
            }
            const candNames: string[] = poiRes.nearbyCandidates.map((c: PoiCandidateItem) => c.name);
            this.nearbyLandmarkChoices = candNames;
            if (poiRes.isLandmark && poiRes.poiName.length > 0) {
              this.captureLocation = {
                locationName: poiRes.poiName,
                businessDistrict: poiRes.businessDistrict,
                fullAddress: poiRes.streetAddress.length > 0 ? poiRes.streetAddress : exif.fullAddress,
                latitude: exif.latitude,
                longitude: exif.longitude,
                source: 'photo_exif',
                isLandmark: true,
                nearbyLandmarkNames: candNames,
                photoTakenAt: this.capturedPhotoTakenAt.length > 0 ? this.capturedPhotoTakenAt : exif.takenAt,
                geofenceRadiusMeters: 500,
                geofenceEnabled: true,
                distanceMeters: distMeters,
              };
              this.triggerAiIntentGuess();
            }
          })
          .catch(() => {
            this.isResolvingPoi = false;
          });
      }

      if (picked.ocrText.length > 0 && ByokAiService.isLikelySensitive(picked.ocrText)) {
        this.captureLocalOnly = true;
        this.capturedTitle = picked.ocrText.split('\n')[0].slice(0, 18);
        promptAction.showToast({ message: '检测到疑似证件/验证码，已自动切换为「仅存本机」' });
      }
      this.triggerAiIntentGuess();
    } catch (_err) {
      promptAction.showToast({ message: '选图已取消' });
    }
  }

  private async handleBindCurrentGpsInCapture(): Promise<void> {
    HapticFeedback.lightTap();
    const gps: GpsSnapshot | null = await NativeKitsService.getCurrentGps(
      this.getAbilityContext(),
      true
    );
    if (gps === null) {
      promptAction.showToast({ message: '请允许定位权限以关联当前位置' });
      return;
    }
    this.lastGps = gps;
    const place: string = gps.resolvedAddress?.placeName ?? `${gps.latitude.toFixed(4)}°, ${gps.longitude.toFixed(4)}°`;
    const district: string = gps.resolvedAddress?.businessDistrict ?? this.currentDistrict;
    this.currentDistrict = district;
    this.currentGpsLabel = place;
    this.captureLocation = {
      locationName: place,
      businessDistrict: district,
      fullAddress: gps.resolvedAddress?.fullAddress,
      latitude: gps.latitude,
      longitude: gps.longitude,
      source: 'device_gps',
      geofenceRadiusMeters: 500,
      geofenceEnabled: true,
      distanceMeters: 0,
    };
    this.triggerAiIntentGuess();
  }

  private async onVoicePressDown(): Promise<void> {
    if (this.isListeningVoice) {
      return;
    }
    HapticFeedback.orbEngage();
    this.voicePrefixBeforeHold = this.captureVoiceText.trim();
    this.voiceLiveInterim = '';
    this.isListeningVoice = true;
    this.startWaveAnimation();

    const started: boolean = await NativeKitsService.startPressHoldVoice(
      this.getAbilityContext(),
      (partial: string) => {
        this.voiceLiveInterim = partial;
        this.captureVoiceText =
          this.voicePrefixBeforeHold.length > 0 ? `${this.voicePrefixBeforeHold} ${partial}` : partial;
      },
      (finalText: string) => {
        this.isListeningVoice = false;
        this.stopWaveAnimation();
        if (finalText.length > 0) {
          this.captureVoiceText =
            this.voicePrefixBeforeHold.length > 0 ? `${this.voicePrefixBeforeHold} ${finalText}` : finalText;
          this.triggerAiIntentGuess();
        }
        this.voiceLiveInterim = '';
      },
      (errMsg: string) => {
        this.isListeningVoice = false;
        this.stopWaveAnimation();
        this.voiceLiveInterim = '';
        promptAction.showToast({ message: errMsg });
      }
    );
    if (!started) {
      this.isListeningVoice = false;
      this.stopWaveAnimation();
    }
  }

  private onVoicePressUp(): void {
    if (!this.isListeningVoice) {
      return;
    }
    HapticFeedback.lightTap();
    NativeKitsService.finishPressHoldVoice();
    this.isListeningVoice = false;
    this.stopWaveAnimation();
  }

  private async handleSaveCapture(): Promise<void> {
    HapticFeedback.lightTap();
    if (this.isListeningVoice) {
      NativeKitsService.finishPressHoldVoice();
      this.isListeningVoice = false;
      this.stopWaveAnimation();
    }

    const effectiveDraft: AiCaptureDraft =
      this.aiDraft ??
      ContextEngineService.inferCaptureDraft(
        this.capturedOcrText,
        this.captureVoiceText,
        this.captureLocation ?? undefined
      );

    const cleanTitle: string =
      effectiveDraft.suggestedTitle.length > 0
        ? effectiveDraft.suggestedTitle
        : (this.captureVoiceText.trim().length > 0 ? this.captureVoiceText.trim().slice(0, 18) : '随手拾起的记忆');

    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    const card: MemoryCard = repo.addCapturedMemory(
      cleanTitle,
      this.captureVoiceText,
      this.captureLocalOnly,
      this.capturedFileUri,
      this.capturedOcrText,
      this.captureLocation ?? undefined,
      this.captureSpaceId,
      effectiveDraft,
      this.capturedPhotoTakenAt.length > 0 ? this.capturedPhotoTakenAt : undefined,
      this.capturedPhotoTakenLabel.length > 0 ? this.capturedPhotoTakenLabel : undefined
    );

    const sandboxPath: string = this.capturedSandboxPath;
    const byteSize: number = this.capturedByteSize;
    this.showCaptureSheet = false;
    this.activeBottomTab = 'home';
    this.switchTopTab(1);
    this.refreshFeed();

    if (card.privacy === 'local_only') {
      promptAction.showToast({ message: '已存入本机私密舱，绝不上传云端' });
      return;
    }

    const auth: AuthService = AuthService.getInstance();
    if (auth.isSignedIn() && auth.getDefaultSpaceId().length > 0) {
      promptAction.showToast({ message: '已保存，正在后台同步至 AWS…' });
      SyncService.getInstance()
        .syncMemoryAndImageToAws(auth.getAccessToken(), auth.getDefaultSpaceId(), card, sandboxPath, byteSize)
        .then(() => {
          promptAction.showToast({ message: '已同步至 AWS Aurora DSQL & 私有 S3' });
        })
        .catch(() => {
          promptAction.showToast({ message: '已安全存本机，联网后自动补传' });
        });
    } else {
      promptAction.showToast({ message: `已智能存档《${card.title}》` });
    }
  }

  // ==================== ACCOUNT / SPACE / BYOK HANDLERS ====================

  private async handleHuaweiLogin(): Promise<void> {
    const auth: AuthService = AuthService.getInstance();
    if (this.isLoggedIn) {
      await auth.signOutLocal();
      this.isLoggedIn = false;
      this.showAccountSheet = false;
      this.refreshFeed();
      promptAction.showToast({ message: '已退出云端登录态，本地记忆仍完整保留' });
      return;
    }
    try {
      const code: string = await NativeKitsService.requestHuaweiAuthCode(this.getAbilityContext());
      await auth.loginWithHuaweiAuthCode(code);
      this.isLoggedIn = true;
      this.showAccountSheet = false;
      promptAction.showToast({ message: '华为账号一键登录成功，已连通 AWS' });
      await this.syncPushAndLocationContext();
    } catch (_err) {
      promptAction.showToast({ message: '华为一键登录需先配置 AGC Client ID / Secret；请用下方验证码直连 AWS' });
    }
  }

  private async handleSendSmsOtp(): Promise<void> {
    if (this.smsCooldown > 0 || this.isSendingSms) {
      return;
    }
    this.isSendingSms = true;
    try {
      const res: SmsSendResult = await AuthService.getInstance().sendSmsOtp(this.smsPhoneInput);
      this.startSmsCooldown(res.cooldownSeconds > 0 ? res.cooldownSeconds : 60);
      if (res.devCode !== undefined) {
        this.smsCodeInput = res.devCode;
        promptAction.showToast({ message: `原型验证码：${res.devCode}（已自动填入）` });
      } else {
        promptAction.showToast({ message: '验证码已发送，请注意查收短信' });
      }
    } catch (_err) {
      promptAction.showToast({ message: '发送失败，请检查手机号格式或网络连接' });
    } finally {
      this.isSendingSms = false;
    }
  }

  private async handleVerifySmsOtp(): Promise<void> {
    if (this.isVerifyingSms || this.smsCodeInput.trim().length === 0) {
      promptAction.showToast({ message: '请先获取并输入验证码' });
      return;
    }
    this.isVerifyingSms = true;
    try {
      await AuthService.getInstance().verifySmsOtp(this.smsPhoneInput, this.smsCodeInput);
      this.isLoggedIn = true;
      if (this.smsTimerId !== -1) {
        clearInterval(this.smsTimerId);
        this.smsTimerId = -1;
      }
      this.smsCooldown = 0;
      this.showAccountSheet = false;
      promptAction.showToast({ message: '登录成功，已连接 AWS Aurora DSQL' });
      await this.syncPushAndLocationContext();
    } catch (_err) {
      promptAction.showToast({ message: '验证码错误或已过期' });
    } finally {
      this.isVerifyingSms = false;
    }
  }

  private async handleCreateSharedSpace(): Promise<void> {
    const name: string = this.newSpaceNameInput.trim();
    if (name.length === 0) {
      promptAction.showToast({ message: '请输入共享空间名称（如“周末聚餐”）' });
      return;
    }
    const auth: AuthService = AuthService.getInstance();
    if (!auth.isSignedIn()) {
      const localSp: SpaceItem = {
        spaceId: `space_${Date.now()}`,
        ownerId: 'me',
        name,
        spaceType: 'shared',
        memberCount: 1,
        inviteCode: `MEM${Math.floor(10000 + Math.random() * 89999)}`,
        syncVersion: Date.now(),
      };
      LocalMemoryRepository.getInstance().addSpace(localSp);
      this.newSpaceNameInput = '';
      this.showCreateJoinSheet = false;
      this.refreshFeed();
      if (localSp.inviteCode !== undefined) {
        await NativeKitsService.copyToClipboard(localSp.inviteCode);
        promptAction.showToast({ message: `已创建《${localSp.name}》，邀请码 ${localSp.inviteCode} 已复制` });
      }
      return;
    }
    try {
      const sp: SpaceItem = await SyncService.getInstance().createSpace(auth.getAccessToken(), name, 'shared');
      LocalMemoryRepository.getInstance().addSpace(sp);
      this.newSpaceNameInput = '';
      this.showCreateJoinSheet = false;
      this.refreshFeed();
      if (sp.inviteCode !== undefined) {
        await NativeKitsService.copyToClipboard(sp.inviteCode);
        promptAction.showToast({ message: `已创建《${sp.name}》，邀请码 ${sp.inviteCode} 已复制` });
      }
    } catch (_err) {
      promptAction.showToast({ message: '创建共享空间失败，请稍后重试' });
    }
  }

  private async handleJoinSharedSpace(): Promise<void> {
    const code: string = this.joinInviteCodeInput.trim();
    if (code.length < 4) {
      promptAction.showToast({ message: '请输入有效邀请码' });
      return;
    }
    const auth: AuthService = AuthService.getInstance();
    if (!auth.isSignedIn()) {
      this.showCreateJoinSheet = false;
      this.showAccountSheet = true;
      promptAction.showToast({ message: '加入他人云端共享空间前请先登录账号' });
      return;
    }
    try {
      const sp: SpaceItem = await SyncService.getInstance().joinSharedSpace(auth.getAccessToken(), code);
      LocalMemoryRepository.getInstance().addSpace(sp);
      this.joinInviteCodeInput = '';
      this.showCreateJoinSheet = false;
      this.refreshFeed();
      promptAction.showToast({ message: `已加入共享空间《${sp.name}》` });
    } catch (_err) {
      promptAction.showToast({ message: '邀请码无效或已过期' });
    }
  }

  private async handleSaveByokConfig(): Promise<void> {
    if (!this.byokBaseUrl.startsWith('https://')) {
      promptAction.showToast({ message: '安全限制：自带模型地址必须使用 HTTPS' });
      return;
    }
    await SecureVaultService.setSecret(VAULT_BYOK_URL, this.byokBaseUrl.trim());
    await SecureVaultService.setSecret(VAULT_BYOK_MODEL, this.byokModelName.trim());
    if (this.byokApiKeyInput.trim().length > 0) {
      await SecureVaultService.setSecret(VAULT_BYOK_KEY, this.byokApiKeyInput.trim());
      this.byokApiKeyInput = '';
      this.hasSavedByokKey = true;
    }
    this.showByokSheet = false;
    promptAction.showToast({ message: '自带 API Key 已加密存入鸿蒙 AssetStoreKit' });
  }

  // ==================== BUILDERS ====================

  @Builder
  private TopTabItem(tabIdx: number, label: string, badgeCount: number = 0) {
    Row({ space: 2 }) {
      Text(label)
        .fontSize(15.5)
        .fontWeight(Math.abs(this.indicatorProgress - tabIdx) < 0.5 ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(MemoraTheme.INK_PRIMARY)
        .opacity(this.computeTabOpacity(tabIdx))
        .scale({
          x: this.computeTabScale(tabIdx),
          y: this.computeTabScale(tabIdx),
        })
      if (badgeCount > 0) {
        Column()
          .width(6)
          .height(6)
          .borderRadius(3)
          .backgroundColor(MemoraTheme.ACCENT_CORAL)
          .margin({ bottom: 8 })
      }
    }
    .width(TOP_TAB_SLOT_WIDTH)
    .height(34)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .stateStyles({
      normal: {
        .scale({ x: 1, y: 1 })
      },
      pressed: {
        .scale({ x: 0.94, y: 0.94 })
      },
    })
    .onClick(() => {
      this.switchTopTab(tabIdx);
    })
  }

  @Builder
  private FeedMasonryTabContent() {
    Column() {
      if (this.selectedSpaceFilterId.length > 0) {
        Row({ space: 8 }) {
          Text(`正在看空间《${this.selectedSpaceFilterName}》`)
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_PRIMARY)
            .layoutWeight(1)
          Text('看全部 ×')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.ACCENT_CORAL)
            .onClick(() => {
              HapticFeedback.lightTap();
              this.selectedSpaceFilterId = '';
              this.selectedSpaceFilterName = '';
              this.refreshFeed();
            })
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 8, bottom: 8 })
        .margin({ left: 14, right: 14, bottom: 8 })
        .borderRadius(12)
        .backgroundColor(MemoraTheme.BG_CARD)
        .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
      }

      // Single-Row Channel Filter Pills
      Scroll() {
        Row({ space: 8 }) {
          ForEach(FILTER_PILLS, (pill: FilterPillItem) => {
            Text(pill.label)
              .fontSize(12.5)
              .fontWeight(this.activeFilter === pill.key ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(this.activeFilter === pill.key ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_SECONDARY)
              .padding({ left: 14, right: 14, top: 6, bottom: 6 })
              .borderRadius(MemoraTheme.RADIUS_PILL)
              .backgroundColor(this.activeFilter === pill.key ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_CARD)
              .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
              .animation({ duration: 160, curve: Curve.EaseOut })
              .onClick(() => {
                HapticFeedback.lightTap();
                this.activeFilter = pill.key;
                this.refreshFeed();
              })
          }, (pill: FilterPillItem) => pill.key)
        }
        .padding({ left: 14, right: 14 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .margin({ bottom: 10 })

      Scroll() {
        Column({ space: 10 }) {
          if (this.smartSearchAnswer !== null) {
            Column({ space: 5 }) {
              Row({ space: 6 }) {
                Text('✨ 拾忆直接回答')
                  .fontSize(11)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.ACCENT_MINT)
                  .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                  .borderRadius(MemoraTheme.RADIUS_PILL)
                  .backgroundColor(MemoraTheme.ACCENT_MINT_SOFT)
                Blank()
                Text('点下方卡片看原图')
                  .fontSize(11)
                  .fontColor(MemoraTheme.INK_MUTED)
              }
              .width('100%')
              Text(this.smartSearchAnswer.headline)
                .fontSize(14.5)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_PRIMARY)
                .width('100%')
              Text(this.smartSearchAnswer.detail)
                .fontSize(12.5)
                .fontColor(MemoraTheme.INK_SECONDARY)
                .lineHeight(18)
                .width('100%')
            }
            .width('100%')
            .padding(14)
            .borderRadius(14)
            .backgroundColor(MemoraTheme.BG_CARD)
            .border({ width: 1, color: '#D1FAE5' })
          } else if (this.topRecommendation !== null && this.selectedSpaceFilterId.length === 0) {
            Row({ space: 8 }) {
              Column().width(7).height(7).borderRadius(4).backgroundColor(MemoraTheme.ACCENT_MINT)
              Text(this.topRecommendation.bannerLabel)
                .fontSize(12.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_PRIMARY)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text('去此刻 ›')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_MUTED)
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .borderRadius(12)
            .backgroundColor(MemoraTheme.BG_SUBTLE)
            .onClick(() => {
              this.switchTopTab(0);
            })
          }

          if (this.leftMemories.length === 0 && this.rightMemories.length === 0) {
            Column({ space: 10 }) {
              Text('当前筛选下还没有记忆')
                .fontSize(14)
                .fontColor(MemoraTheme.INK_SECONDARY)
              Button('看全部记忆')
                .height(36)
                .fontSize(13)
                .fontColor(MemoraTheme.INK_ON_DARK)
                .backgroundColor(MemoraTheme.INK_PRIMARY)
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .onClick(() => {
                  HapticFeedback.lightTap();
                  this.activeFilter = 'all';
                  this.selectedSpaceFilterId = '';
                  this.selectedSpaceFilterName = '';
                  this.searchQuery = '';
                  this.refreshFeed();
                })
            }
            .width('100%')
            .padding({ top: 72 })
            .alignItems(HorizontalAlign.Center)
          } else {
            Row({ space: MemoraTheme.GRID_GAP }) {
              Column({ space: MemoraTheme.GRID_GAP }) {
                ForEach(this.leftMemories, (card: MemoryCard) => {
                  MemoryCardView({
                    card,
                    onCardClick: (c: MemoryCard) => {
                      this.openDetail(c, null);
                    },
                  })
                }, (card: MemoryCard) => `${card.memoryId}_${card.syncVersion}`)
              }
              .layoutWeight(1)

              Column({ space: MemoraTheme.GRID_GAP }) {
                ForEach(this.rightMemories, (card: MemoryCard) => {
                  MemoryCardView({
                    card,
                    onCardClick: (c: MemoryCard) => {
                      this.openDetail(c, null);
                    },
                  })
                }, (card: MemoryCard) => `${card.memoryId}_${card.syncVersion}`)
              }
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          }
        }
        .padding({ left: MemoraTheme.PAGE_PADDING, right: MemoraTheme.PAGE_PADDING, bottom: 20 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private SiriVoiceWaveIndicator() {
    Row({ space: 5 }) {
      Column().width(4).height(this.wavePhase % 2 === 0 ? 18 : 10).borderRadius(2).backgroundColor('#FF3B5C')
      Column().width(4).height(this.wavePhase === 1 ? 26 : 14).borderRadius(2).backgroundColor('#A855F7')
      Column().width(4).height(this.wavePhase === 2 ? 28 : 16).borderRadius(2).backgroundColor('#00B8A9')
      Column().width(4).height(this.wavePhase === 3 ? 22 : 12).borderRadius(2).backgroundColor('#3B82F6')
      Column().width(4).height(this.wavePhase % 2 === 1 ? 18 : 10).borderRadius(2).backgroundColor('#FF3B5C')
    }
    .height(30)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private CaptureSheetContent() {
    Scroll() {
      Column({ space: 12 }) {
        // 1. Visual Preview Card + PhotoViewPicker
        Row({ space: 12 }) {
          if (this.capturedFileUri.length > 0) {
            Image(this.capturedFileUri).width(58).height(58).borderRadius(12).objectFit(ImageFit.Cover)
          } else if (this.aiDraft?.remoteCoverImageUrl !== undefined && this.aiDraft.remoteCoverImageUrl.length > 0) {
            Image(this.aiDraft.remoteCoverImageUrl).width(58).height(58).borderRadius(12).objectFit(ImageFit.Cover)
          } else {
            Image($r('app.media.app_icon')).width(58).height(58).borderRadius(12).objectFit(ImageFit.Cover)
          }

          Column({ space: 4 }) {
            Text(this.capturedTitle)
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(MemoraTheme.INK_PRIMARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Row({ space: 6 }) {
              Column().width(7).height(7).borderRadius(4).backgroundColor(MemoraTheme.ACCENT_MINT)
              Text(
                this.isAiAnalyzing
                  ? 'AI 正在融合画面、位置与时间理解动机…'
                  : (this.capturedFileUri.length > 0
                      ? '已存沙箱 · 支持多模态看图 + EXIF 地标'
                      : '直接按住说话即可，或点右侧选图')
              )
                .fontSize(11.5)
                .fontColor(MemoraTheme.INK_SECONDARY)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Button('选图')
            .height(36)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .backgroundColor(MemoraTheme.INK_PRIMARY)
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .onClick(() => {
              this.handlePickRealPhoto();
            })
        }
        .width('100%')
        .padding(12)
        .borderRadius(14)
        .backgroundColor(MemoraTheme.BG_CANVAS)

        // 2. Photo EXIF Landmark + Time + 1-Tap Switcher
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            if (this.captureLocation !== null) {
              Text(
                this.captureLocation.isLandmark
                  ? '景点/地标'
                  : (this.captureLocation.source === 'photo_exif' ? '照片定位' : '当前定位')
              )
                .fontSize(10.5)
                .fontWeight(FontWeight.Bold)
                .fontColor(
                  this.captureLocation.isLandmark
                    ? '#6D28D9'
                    : (this.captureLocation.source === 'photo_exif' ? MemoraTheme.ACCENT_MINT : '#2563EB')
                )
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(
                  this.captureLocation.isLandmark
                    ? '#EDE9FE'
                    : (this.captureLocation.source === 'photo_exif' ? MemoraTheme.ACCENT_MINT_SOFT : '#EFF6FF')
                )
              Column({ space: 2 }) {
                Text(
                  this.isResolvingPoi
                    ? `${this.captureLocation.locationName}（识别景点中…）`
                    : this.captureLocation.locationName
                )
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (this.captureLocation.isLandmark && this.captureLocation.fullAddress !== undefined) {
                  Text(this.captureLocation.fullAddress)
                    .fontSize(10.5)
                    .fontColor(MemoraTheme.INK_MUTED)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            } else {
              Text('未检测到照片位置')
                .fontSize(12)
                .fontColor(MemoraTheme.INK_MUTED)
                .layoutWeight(1)
              Text('关联当前位置 ›')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_PRIMARY)
                .onClick(() => {
                  this.handleBindCurrentGpsInCapture();
                })
            }
          }
          .width('100%')

          if (this.capturedPhotoTakenLabel.length > 0 || this.capturedPhotoTakenAt.length > 0) {
            Row({ space: 6 }) {
              Text('拍摄时间')
                .fontSize(10.5)
                .fontColor(MemoraTheme.INK_SECONDARY)
                .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(MemoraTheme.BG_SUBTLE)
              Text(this.capturedPhotoTakenLabel.length > 0 ? this.capturedPhotoTakenLabel : this.capturedPhotoTakenAt)
                .fontSize(11.5)
                .fontColor(MemoraTheme.INK_PRIMARY)
            }
            .width('100%')
          }

          if (this.nearbyLandmarkChoices.length > 1) {
            Scroll() {
              Row({ space: 6 }) {
                Text('附近地标:').fontSize(11).fontColor(MemoraTheme.INK_MUTED)
                ForEach(this.nearbyLandmarkChoices, (poiName: string) => {
                  Text(poiName)
                    .fontSize(11)
                    .fontWeight(this.captureLocation?.locationName === poiName ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(this.captureLocation?.locationName === poiName ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_SECONDARY)
                    .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                    .borderRadius(MemoraTheme.RADIUS_PILL)
                    .backgroundColor(this.captureLocation?.locationName === poiName ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_CARD)
                    .onClick(() => {
                      HapticFeedback.lightTap();
                      if (this.captureLocation !== null) {
                        this.captureLocation = {
                          locationName: poiName,
                          businessDistrict: poiName,
                          fullAddress: this.captureLocation.fullAddress,
                          latitude: this.captureLocation.latitude,
                          longitude: this.captureLocation.longitude,
                          source: this.captureLocation.source,
                          isLandmark: true,
                          nearbyLandmarkNames: this.nearbyLandmarkChoices,
                          photoTakenAt: this.captureLocation.photoTakenAt,
                          geofenceRadiusMeters: 500,
                          geofenceEnabled: true,
                          distanceMeters: this.captureLocation.distanceMeters,
                        };
                        this.triggerAiIntentGuess();
                      }
                    })
                }, (poiName: string) => poiName)
              }
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
          }
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 9, bottom: 9 })
        .borderRadius(12)
        .backgroundColor(MemoraTheme.BG_CANVAS)

        // 3. AI Ghost Suggestion Card
        if (this.aiDraft !== null && !this.dismissAiGhost) {
          Column({ space: 8 }) {
            Row({ space: 6 }) {
              Text(`✨ ${this.aiDraft.scenarioLabel}`)
                .fontSize(11.5)
                .fontWeight(FontWeight.Bold)
                .fontColor('#6D28D9')
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor('#EDE9FE')
              Blank()
              Text(this.isAiAnalyzing ? '多模态理解中…' : this.aiDraft.sourceBadge)
                .fontSize(10.5)
                .fontColor(MemoraTheme.INK_MUTED)
            }
            .width('100%')

            Text(`动机洞察：${this.aiDraft.suggestedNote}`)
              .fontSize(12.5)
              .fontColor(MemoraTheme.INK_SECONDARY)
              .lineHeight(18)
              .width('100%')

            Row({ space: 8 }) {
              if (this.captureVoiceText.trim().length === 0) {
                Button('采纳填入文本框')
                  .height(30)
                  .fontSize(11.5)
                  .fontColor(MemoraTheme.INK_ON_DARK)
                  .backgroundColor(MemoraTheme.INK_PRIMARY)
                  .borderRadius(MemoraTheme.RADIUS_PILL)
                  .onClick(() => {
                    HapticFeedback.lightTap();
                    if (this.aiDraft !== null) {
                      this.captureVoiceText = this.aiDraft.suggestedNote;
                    }
                  })
              }
              Button('收起建议')
                .height(30)
                .fontSize(11.5)
                .fontColor(MemoraTheme.INK_SECONDARY)
                .backgroundColor(MemoraTheme.BG_CARD)
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .onClick(() => {
                  this.dismissAiGhost = true;
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding(12)
          .borderRadius(14)
          .backgroundColor('#F8F7FF')
          .border({ width: 1, color: '#E9E5FF' })
        }

        // 4. Live Voice Banner
        if (this.isListeningVoice) {
          Row({ space: 12 }) {
            this.SiriVoiceWaveIndicator()
            Column({ space: 2 }) {
              Text('正在聆听，松开结束输入…')
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_PRIMARY)
              Text(this.voiceLiveInterim.length > 0 ? this.voiceLiveInterim : '直接说一句备注即可')
                .fontSize(12)
                .fontColor(MemoraTheme.INK_SECONDARY)
                .maxLines(1)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .borderRadius(14)
          .backgroundColor('#F4F0FF')
        }

        // 5. Editable Voice/Text Area
        TextArea({
          text: this.captureVoiceText,
          placeholder:
            this.aiDraft !== null
              ? `不说话直接点「完成」将自动采用：${this.aiDraft.suggestedNote}`
              : '按住下方按钮说一句话，松开后直接填在这里…',
        })
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.INK_PRIMARY)
          .backgroundColor(MemoraTheme.BG_CANVAS)
          .borderRadius(14)
          .padding(12)
          .height(84)
          .width('100%')
          .onChange((val: string) => {
            this.captureVoiceText = val;
            if (val.trim().length >= 3 && !this.isListeningVoice) {
              this.scheduleDebouncedAiGuess();
            }
          })

        // 6. Space Selector Pills
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.spaces, (sp: SpaceItem) => {
              Text(sp.spaceType === 'shared' ? `共享 · ${sp.name}` : sp.name)
                .fontSize(12)
                .fontWeight(this.captureSpaceId === sp.spaceId ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.captureSpaceId === sp.spaceId ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_SECONDARY)
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(this.captureSpaceId === sp.spaceId ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_SUBTLE)
                .onClick(() => {
                  HapticFeedback.lightTap();
                  this.captureSpaceId = sp.spaceId;
                })
            }, (sp: SpaceItem) => sp.spaceId)
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')

        // 7. Local-Only Privacy Toggle
        Row() {
          Text('仅存本机 · 不上传 AWS / 不参与推送')
            .fontSize(12)
            .fontColor(MemoraTheme.INK_SECONDARY)
          Blank()
          Toggle({ type: ToggleType.Switch, isOn: this.captureLocalOnly })
            .selectedColor(MemoraTheme.INK_PRIMARY)
            .onChange((isOn: boolean) => {
              this.captureLocalOnly = isOn;
            })
        }
        .width('100%')

        // 8. Siri Press-Hold + Done Bar
        Row({ space: 10 }) {
          Row({ space: 8 }) {
            if (this.isListeningVoice) {
              this.SiriVoiceWaveIndicator()
              Text('松开结束').fontSize(15).fontWeight(FontWeight.Bold).fontColor(MemoraTheme.INK_ON_DARK)
            } else {
              Text('按住说话 · 松开即填入').fontSize(15).fontWeight(FontWeight.Medium).fontColor(MemoraTheme.INK_ON_DARK)
            }
          }
          .layoutWeight(1)
          .height(50)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .backgroundColor(this.isListeningVoice ? '#1E1B4B' : MemoraTheme.INK_PRIMARY)
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.onVoicePressDown();
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.onVoicePressUp();
            }
          })

          Button('完成')
            .width(84)
            .height(50)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_PRIMARY)
            .backgroundColor(MemoraTheme.BG_SUBTLE)
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .onClick(() => {
              this.handleSaveCapture();
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8, bottom: 26 })
    }
    .backgroundColor(MemoraTheme.BG_CARD)
  }

  @Builder
  private RankedRecallSheetWrapper() {
    RankedRecallModal({
      recallQueryText: this.recallQueryText,
      recallResult: this.recallResult,
      onSelectCard: (card: MemoryCard, peerIds: string[]) => {
        this.showRecallSheet = false;
        this.openDetail(card, null, this.recallQueryText, peerIds);
      },
      onSwitchToSave: (txt: string) => {
        this.showRecallSheet = false;
        this.executeGlobalOrbIntent(txt, 'save');
      },
    })
  }

  @Builder
  private CreateJoinSheetWrapper() {
    CreateJoinSpaceModal({
      spaceModalTab: $spaceModalTab,
      newSpaceNameInput: $newSpaceNameInput,
      joinInviteCodeInput: $joinInviteCodeInput,
      onCreateSpace: () => {
        this.handleCreateSharedSpace();
      },
      onJoinSpace: () => {
        this.handleJoinSharedSpace();
      },
    })
  }

  @Builder
  private AccountSheetWrapper() {
    AccountLoginModal({
      isLoggedIn: this.isLoggedIn,
      smsPhoneInput: $smsPhoneInput,
      smsCodeInput: $smsCodeInput,
      smsCooldown: this.smsCooldown,
      isSendingSms: this.isSendingSms,
      isVerifyingSms: this.isVerifyingSms,
      onHuaweiLogin: () => {
        this.handleHuaweiLogin();
      },
      onSendSms: () => {
        this.handleSendSmsOtp();
      },
      onVerifySms: () => {
        this.handleVerifySmsOtp();
      },
    })
  }

  @Builder
  private ByokSheetWrapper() {
    ByokConfigModal({
      byokBaseUrl: $byokBaseUrl,
      byokModelName: $byokModelName,
      byokApiKeyInput: $byokApiKeyInput,
      onSave: () => {
        this.handleSaveByokConfig();
      },
    })
  }

  // ==================== ROOT SHELL ====================

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        Stack() {
          // Home Surface (kept mounted via Visibility to preserve scroll position & zero-lag Tabs)
          Column() {
            // 1. Minimal Finger-Tracked Top Bar (此刻 | 拾忆 | 共享 + 问搜)
            Row() {
              Row() {
                Stack({ alignContent: Alignment.BottomStart }) {
                  Row() {
                    this.TopTabItem(0, '此刻', this.nowUrgentMemories.length)
                    this.TopTabItem(1, '拾忆', 0)
                    this.TopTabItem(2, '共享', 0)
                  }
                  .width(TOP_TAB_SLOT_WIDTH * 3)

                  // Continuous GPU-translated elastic indicator bar locked 1:1 to swipe & animation
                  Column()
                    .width(this.computeIndicatorWidth())
                    .height(3)
                    .borderRadius(2)
                    .backgroundColor(MemoraTheme.INK_PRIMARY)
                    .translate({ x: this.computeIndicatorOffsetX() })
                }
                .width(TOP_TAB_SLOT_WIDTH * 3)
                .height(38)
              }
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center)

              Button(this.showSearchBar ? '收起' : '问搜')
                .height(32)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_PRIMARY)
                .backgroundColor(this.showSearchBar ? MemoraTheme.BG_SUBTLE : Color.Transparent)
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .onClick(() => {
                  HapticFeedback.lightTap();
                  this.showSearchBar = !this.showSearchBar;
                  if (this.showSearchBar && this.topTabIndex !== 1) {
                    this.switchTopTab(1);
                  }
                  if (!this.showSearchBar) {
                    this.searchQuery = '';
                    this.refreshFeed();
                  }
                })
            }
            .width('100%')
            .padding({ left: 16, right: 12, top: 8, bottom: 4 })
            .backgroundColor(MemoraTheme.BG_CANVAS)

            if (this.showSearchBar) {
              Column({ space: 8 }) {
                TextInput({
                  placeholder: '直接用人话问：杭州烧烤店叫什么 / 快到期的事 / 车停在哪…',
                  text: this.searchQuery,
                })
                  .height(42)
                  .fontSize(14)
                  .backgroundColor(MemoraTheme.BG_CARD)
                  .borderRadius(MemoraTheme.RADIUS_PILL)
                  .padding({ left: 16, right: 16 })
                  .border({ width: 0.5, color: MemoraTheme.BORDER_STRONG })
                  .onChange((val: string) => {
                    this.searchQuery = val;
                    this.refreshFeed();
                  })

                Scroll() {
                  Row({ space: 6 }) {
                    ForEach(QUICK_ASK_CHIPS, (q: string) => {
                      Text(q)
                        .fontSize(11.5)
                        .fontColor(MemoraTheme.INK_SECONDARY)
                        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                        .borderRadius(MemoraTheme.RADIUS_PILL)
                        .backgroundColor(MemoraTheme.BG_SUBTLE)
                        .onClick(() => {
                          HapticFeedback.lightTap();
                          this.searchQuery = q;
                          this.refreshFeed();
                        })
                    }, (q: string) => q)
                  }
                }
                .scrollable(ScrollDirection.Horizontal)
                .scrollBar(BarState.Off)
                .width('100%')
              }
              .padding({ left: 14, right: 14, bottom: 8 })
            }

            // 2. Native Swipeable Tabs (Frame-Locked Finger Tracking + Zero-Lag Sync)
            Tabs({
              barPosition: BarPosition.Start,
              index: this.tabsMountIndex,
              controller: this.topTabsController,
            }) {
              TabContent() {
                NowRadarView({
                  currentDistrict: this.currentDistrict,
                  currentGpsLabel: this.currentGpsLabel,
                  urgentMemories: this.nowUrgentMemories,
                  nearbyMemories: this.nowNearbyMemories,
                  onOpenDetail: (card: MemoryCard) => {
                    this.openDetail(card, null);
                  },
                  onQuickAction: (card: MemoryCard, act: string) => {
                    this.handleNowQuickAction(card, act);
                  },
                  onRefreshLocation: () => {
                    this.refreshCurrentGps(true);
                  },
                })
              }

              TabContent() {
                this.FeedMasonryTabContent()
              }

              TabContent() {
                SharedStreamView({
                  sharedSpaces: this.sharedSpaces,
                  sharedMemories: this.sharedMemories,
                  selectedSharedSpaceId: this.selectedSharedSpaceId,
                  onSelectSharedSpace: (spId: string) => {
                    this.selectedSharedSpaceId = spId;
                  },
                  onOpenDetail: (card: MemoryCard) => {
                    this.openDetail(card, null);
                  },
                  onCopyInviteCode: async (sp: SpaceItem) => {
                    if (sp.inviteCode !== undefined) {
                      await NativeKitsService.copyToClipboard(sp.inviteCode);
                      promptAction.showToast({ message: `已复制邀请码：${sp.inviteCode}` });
                    }
                  },
                  onOpenCreateSpace: () => {
                    this.spaceModalTab = 'create';
                    this.showCreateJoinSheet = true;
                  },
                })
              }
            }
            .barHeight(0)
            .scrollable(true)
            .animationDuration(TOP_TAB_ANIM_MS)
            .layoutWeight(1)
            .onAreaChange((_oldVal: Area, newVal: Area) => {
              const w: number = Number(newVal.width);
              if (w > 100) {
                this.tabsViewportWidth = w;
              }
            })
            .onGestureSwipe((index: number, event: TabsAnimationEvent) => {
              const ratio: number = event.currentOffset / this.tabsViewportWidth;
              const nextProgress: number = Math.max(0, Math.min(2, index - ratio));
              this.indicatorProgress = nextProgress;
            })
            .onAnimationStart((_index: number, targetIndex: number, _event: TabsAnimationEvent) => {
              if (this.topTabIndex !== targetIndex) {
                HapticFeedback.tabSwitch();
                this.topTabIndex = targetIndex;
                this.tabsMountIndex = targetIndex;
              }
              animateTo({ duration: TOP_TAB_ANIM_MS, curve: Curve.FastOutSlowIn }, () => {
                this.indicatorProgress = targetIndex;
              });
            })
            .onChange((index: number) => {
              this.topTabIndex = index;
              this.tabsMountIndex = index;
              this.indicatorProgress = index;
            })
          }
          .width('100%')
          .height('100%')
          .visibility(this.activeBottomTab === 'home' ? Visibility.Visible : Visibility.None)

          // Dedicated Full-Screen Flagship Spaces Hub Component
          SpacesHubView({
            isLoggedIn: this.isLoggedIn,
            spaces: this.spaces,
            activeMemoryCount: this.activeMemoryCount,
            locatedMemoryCount: this.locatedMemoryCount,
            privateMemoryCount: this.privateMemoryCount,
            hasSavedByokKey: this.hasSavedByokKey,
            byokModelName: this.byokModelName,
            currentGpsLabel: this.currentGpsLabel,
            onOpenCreateSpace: (defaultTab: string) => {
              this.spaceModalTab = defaultTab;
              this.showCreateJoinSheet = true;
            },
            onOpenAccountSheet: () => {
              this.showAccountSheet = true;
            },
            onOpenByokSheet: () => {
              this.showByokSheet = true;
            },
            onSelectSpaceAlbum: (sp: SpaceItem) => {
              this.selectedSpaceFilterId = sp.spaceId;
              this.selectedSpaceFilterName = sp.name;
              this.activeFilter = 'all';
              this.activeBottomTab = 'home';
              this.switchTopTab(1);
              this.refreshFeed();
            },
            onCopySpaceInvite: async (sp: SpaceItem) => {
              if (sp.inviteCode !== undefined) {
                await NativeKitsService.copyToClipboard(sp.inviteCode);
                promptAction.showToast({ message: `已复制空间邀请码：${sp.inviteCode}` });
              }
            },
            onJumpToFilter: (filterKey: string) => {
              this.selectedSpaceFilterId = '';
              this.selectedSpaceFilterName = '';
              this.activeFilter = filterKey;
              this.activeBottomTab = 'home';
              this.switchTopTab(1);
              this.refreshFeed();
            },
            onRefreshGps: () => {
              this.refreshCurrentGps(true);
            },
          })
            .width('100%')
            .height('100%')
            .visibility(this.activeBottomTab === 'spaces' ? Visibility.Visible : Visibility.None)
        }
        .layoutWeight(1)
        .width('100%')

        // Hidden Dedicated Modal Anchors (Zero bindSheet collision across views!)
        Row() {
          Blank()
            .width(1)
            .height(0)
            .bindSheet($$this.showCreateJoinSheet, this.CreateJoinSheetWrapper(), {
              detents: [SheetSize.MEDIUM],
              preferType: SheetType.BOTTOM,
              showClose: false,
              backgroundColor: MemoraTheme.BG_CARD,
              dragBar: true,
            })
          Blank()
            .width(1)
            .height(0)
            .bindSheet($$this.showAccountSheet, this.AccountSheetWrapper(), {
              detents: [SheetSize.MEDIUM, SheetSize.LARGE],
              preferType: SheetType.BOTTOM,
              showClose: false,
              backgroundColor: MemoraTheme.BG_CARD,
              dragBar: true,
            })
          Blank()
            .width(1)
            .height(0)
            .bindSheet($$this.showByokSheet, this.ByokSheetWrapper(), {
              detents: [SheetSize.MEDIUM],
              preferType: SheetType.BOTTOM,
              showClose: false,
              backgroundColor: MemoraTheme.BG_CARD,
              dragBar: true,
            })
        }
        .height(0)

        // Flagship Minimal 3-Item Bottom Navigation Bar (拾忆 | ✦ Siri Orb | 空间)
        Row() {
          Column({ space: 3 }) {
            Text('拾忆')
              .fontSize(14)
              .fontWeight(this.activeBottomTab === 'home' ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(this.activeBottomTab === 'home' ? MemoraTheme.INK_PRIMARY : MemoraTheme.INK_MUTED)
            Column()
              .width(this.activeBottomTab === 'home' ? 16 : 0)
              .height(2.5)
              .borderRadius(2)
              .backgroundColor(MemoraTheme.INK_PRIMARY)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Center)
          .onClick(() => {
            HapticFeedback.tabSwitch();
            if (this.activeBottomTab === 'home') {
              this.selectedSpaceFilterId = '';
              this.selectedSpaceFilterName = '';
              this.activeFilter = 'all';
              this.switchTopTab(1);
              this.refreshFeed();
            } else {
              this.activeBottomTab = 'home';
            }
          })
          .bindSheet($$this.showRecallSheet, this.RankedRecallSheetWrapper(), {
            detents: [SheetSize.LARGE],
            preferType: SheetType.BOTTOM,
            showClose: false,
            backgroundColor: MemoraTheme.BG_CARD,
            dragBar: true,
          })

          // Center Siri-Inspired Memora Orb: Tap = Capture Sheet, Long-Press = AI Voice Save/Ask
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width(this.isGlobalOrbListening ? 56 : 48)
              .height(this.isGlobalOrbListening ? 56 : 48)
              .borderRadius(28)
              .backgroundColor(this.isGlobalOrbListening ? '#33FF3B5C' : '#186D28D9')
              .animation({ duration: 180, curve: Curve.EaseOut })
            Column() {
              Text('✦')
                .fontSize(22)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.isGlobalOrbListening ? '#FF3B5C' : MemoraTheme.INK_ON_DARK)
            }
            .width(44)
            .height(44)
            .borderRadius(22)
            .backgroundColor(this.isGlobalOrbListening ? '#1E1B4B' : MemoraTheme.INK_PRIMARY)
            .border({
              width: 1.5,
              color: this.isGlobalOrbListening ? '#00B8A9' : '#33FFFFFF',
            })
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
          }
          .width(64)
          .height(52)
          .stateStyles({
            normal: {
              .scale({ x: 1, y: 1 })
            },
            pressed: {
              .scale({ x: 0.92, y: 0.92 })
            },
          })
          .animation({ duration: 120, curve: Curve.EaseOut })
          .onClick(() => {
            if (this.showCaptureSheet) {
              this.showCaptureSheet = false;
            } else {
              this.openCaptureModal();
            }
          })
          .gesture(
            LongPressGesture({ repeat: false, duration: 260 })
              .onAction(() => {
                this.startGlobalOrbVoice();
              })
              .onActionEnd(() => {
                this.finishGlobalOrbVoice();
              })
              .onActionCancel(() => {
                this.finishGlobalOrbVoice();
              })
          )
          .bindSheet($$this.showCaptureSheet, this.CaptureSheetContent(), {
            detents: [SheetSize.LARGE],
            preferType: SheetType.BOTTOM,
            showClose: false,
            backgroundColor: MemoraTheme.BG_CARD,
            dragBar: true,
          })

          Column({ space: 3 }) {
            Text('空间')
              .fontSize(14)
              .fontWeight(this.activeBottomTab === 'spaces' ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(this.activeBottomTab === 'spaces' ? MemoraTheme.INK_PRIMARY : MemoraTheme.INK_MUTED)
            Column()
              .width(this.activeBottomTab === 'spaces' ? 16 : 0)
              .height(2.5)
              .borderRadius(2)
              .backgroundColor(MemoraTheme.INK_PRIMARY)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Center)
          .onClick(() => {
            HapticFeedback.tabSwitch();
            this.activeBottomTab = 'spaces';
          })
        }
        .width('100%')
        .height(60)
        .backgroundColor(MemoraTheme.BG_CARD)
        .border({ width: { top: 0.5 }, color: MemoraTheme.BORDER_HAIRLINE })
      }
      .width('100%')
      .height('100%')

      // 1-Tap SAVE -> ASK Safety Net Pill
      if (this.showOrbSwitchBanner && !this.showGlobalVoiceOrb) {
        Row({ space: 10 }) {
          Text(`已存《${this.lastOrbSavedTitle}》`)
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Text('其实是想找？去搜索 ›')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor('#5EEAD4')
            .onClick(() => {
              HapticFeedback.lightTap();
              const savedId: string = this.lastOrbSavedId;
              const qText: string = this.lastOrbSavedText;
              this.showOrbSwitchBanner = false;
              if (this.orbSwitchBannerTimerId !== -1) {
                clearTimeout(this.orbSwitchBannerTimerId);
                this.orbSwitchBannerTimerId = -1;
              }
              LocalMemoryRepository.getInstance().deleteMemory(savedId);
              this.refreshFeed();
              this.executeGlobalOrbIntent(qText, 'ask');
            })
        }
        .width('92%')
        .padding({ left: 16, right: 16, top: 11, bottom: 11 })
        .margin({ bottom: 72 })
        .borderRadius(MemoraTheme.RADIUS_PILL)
        .backgroundColor('#E616171E')
      }

      // Floating Siri Global Voice Capsule Overlay
      if (this.showGlobalVoiceOrb) {
        Column({ space: 10 }) {
          Row({ space: 10 }) {
            this.SiriVoiceWaveIndicator()
            Column({ space: 2 }) {
              Row({ space: 6 }) {
                Text(
                  this.isGlobalOrbProcessing
                    ? (this.globalOrbIntent === 'ask' ? 'AI 正在语义召回记忆…' : 'AI 正在理解动机并配图…')
                    : '正在聆听 · 松开由 AI 判断「存」或「问」'
                )
                  .fontSize(13)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.INK_ON_DARK)

                if (this.globalOrbIntent === 'ask') {
                  Text('问记忆')
                    .fontSize(10.5)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#141414')
                    .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                    .borderRadius(MemoraTheme.RADIUS_PILL)
                    .backgroundColor('#5EEAD4')
                } else if (this.globalOrbIntent === 'save') {
                  Text('存记忆')
                    .fontSize(10.5)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(MemoraTheme.INK_ON_DARK)
                    .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                    .borderRadius(MemoraTheme.RADIUS_PILL)
                    .backgroundColor('#FF3B5C')
                }
              }
              Text(
                this.globalOrbText.length > 0
                  ? this.globalOrbText
                  : '试试说：“明天去吃海底捞” 或 “杭州烧烤店叫什么？”'
              )
                .fontSize(12.5)
                .fontColor('#D1D5DB')
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
        }
        .width('92%')
        .padding({ left: 16, right: 16, top: 14, bottom: 14 })
        .margin({ bottom: 74 })
        .borderRadius(20)
        .backgroundColor('#EE16171E')
        .border({ width: 1, color: '#44A855F7' })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(MemoraTheme.BG_CANVAS)
  }
}
