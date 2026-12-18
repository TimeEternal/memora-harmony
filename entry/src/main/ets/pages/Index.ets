import { common } from '@kit.AbilityKit';
import { promptAction, router } from '@kit.ArkUI';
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
  ScoredRecallCandidate,
  SmartSearchAnswer,
} from '../services/harmony/ContextEngineService';
import {
  ForwardGeocodedPlace,
  GpsSnapshot,
  NativeKitsService,
  PhotoExifLocation,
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

@Entry
@Component
struct Index {
  // Primary Bottom Navigation: 'home' (拾忆) | 'spaces' (空间)
  @State activeBottomTab: string = 'home';

  // Home Feed States
  @State activeTopTab: string = 'feed'; // now | feed | shared
  @State activeFilter: string = 'all';
  @State selectedSpaceFilterId: string = '';
  @State selectedSpaceFilterName: string = '';
  @State showSearchBar: boolean = false;
  @State searchQuery: string = '';
  @State smartSearchAnswer: SmartSearchAnswer | null = null;
  @State currentDistrict: string = '西湖商圈';
  @State currentGpsLabel: string = '未定位';

  @State memories: MemoryCard[] = [];
  @State spaces: SpaceItem[] = [];
  @State topRecommendation: ContextRecommendation | null = null;

  // Voice + EXIF GPS + AI Ghost-Draft Quick Capture Sheet state
  @State showCaptureSheet: boolean = false;
  @State capturedTitle: string = '点右侧「选图」从相册挑一张照片或截图';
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

  // Global Siri Orb Long-Press Overlay (SAVE vs ASK auto-router) & Ranked Recall Sheet
  @State showGlobalVoiceOrb: boolean = false;
  @State isGlobalOrbListening: boolean = false;
  @State isGlobalOrbProcessing: boolean = false;
  @State globalOrbText: string = '';
  @State globalOrbIntent: string = 'detecting'; // 'detecting' | 'ask' | 'save'
  @State showRecallSheet: boolean = false;
  @State recallResult: SmartSearchAnswer | null = null;
  @State recallQueryText: string = '';
  @State lastOrbSavedId: string = '';
  @State lastOrbSavedTitle: string = '';
  @State lastOrbSavedText: string = '';
  @State showOrbSwitchBanner: boolean = false;

  // Dedicated Focused Sheets for Spaces Hub (Zero inline form clutter!)
  @State showCreateJoinSheet: boolean = false;
  @State spaceModalTab: string = 'create'; // 'create' | 'join'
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
    this.clearSmsTimer();
    this.stopWaveAnimation();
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
    NativeKitsService.shutdownVoiceEngine();
  }

  private getAbilityContext(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  private clearSmsTimer(): void {
    if (this.smsTimerId !== -1) {
      clearInterval(this.smsTimerId);
      this.smsTimerId = -1;
    }
  }

  private startSmsCooldown(seconds: number): void {
    this.clearSmsTimer();
    this.smsCooldown = seconds;
    this.smsTimerId = setInterval(() => {
      if (this.smsCooldown <= 1) {
        this.smsCooldown = 0;
        this.clearSmsTimer();
      } else {
        this.smsCooldown -= 1;
      }
    }, 1000);
  }

  private startWaveAnimation(): void {
    this.stopWaveAnimation();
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

  private formatDistance(meters: number): string {
    if (meters >= 1000) {
      return `${(meters / 1000).toFixed(1)}km`;
    }
    return `${meters}m`;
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

    // Fetch current device GPS even in local guest mode so distances & fallback location work!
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
      this.spaces = LocalMemoryRepository.getInstance().getSpaces();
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

  private refreshFeed(): void {
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    this.spaces = repo.getSpaces();

    if (this.searchQuery.trim().length > 0) {
      const smartAns: SmartSearchAnswer | null = ContextEngineService.smartSearchMemories(
        this.searchQuery,
        repo.getMemories()
      );
      this.smartSearchAnswer = smartAns;
      if (smartAns !== null) {
        this.memories = smartAns.matchedCards;
      } else {
        this.memories = repo.searchMemories(
          this.searchQuery,
          this.activeTopTab,
          this.activeFilter,
          this.selectedSpaceFilterId
        );
      }
    } else {
      this.smartSearchAnswer = null;
      this.memories = repo.searchMemories(
        '',
        this.activeTopTab,
        this.activeFilter,
        this.selectedSpaceFilterId
      );
    }

    this.topRecommendation = ContextEngineService.computeTopRecommendation(
      repo.getMemories(),
      this.currentDistrict
    );
  }

  private getLeftColumnMemories(): MemoryCard[] {
    const list: MemoryCard[] = [];
    for (let i: number = 0; i < this.memories.length; i++) {
      if (i % 2 === 0) {
        list.push(this.memories[i]);
      }
    }
    return list;
  }

  private getRightColumnMemories(): MemoryCard[] {
    const list: MemoryCard[] = [];
    for (let i: number = 0; i < this.memories.length; i++) {
      if (i % 2 === 1) {
        list.push(this.memories[i]);
      }
    }
    return list;
  }

  private getLeftSpaces(): SpaceItem[] {
    const list: SpaceItem[] = [];
    for (let i: number = 0; i < this.spaces.length; i++) {
      if (i % 2 === 0) {
        list.push(this.spaces[i]);
      }
    }
    return list;
  }

  private getRightSpaces(): SpaceItem[] {
    const list: SpaceItem[] = [];
    for (let i: number = 0; i < this.spaces.length; i++) {
      if (i % 2 === 1) {
        list.push(this.spaces[i]);
      }
    }
    return list;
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

  private clearGlobalOrbFallbackTimer(): void {
    if (this.globalOrbFallbackTimerId !== -1) {
      clearTimeout(this.globalOrbFallbackTimerId);
      this.globalOrbFallbackTimerId = -1;
    }
  }

  /**
   * Global Siri Orb Long-Press: directly listen without opening any form,
   * auto-classify ASK vs SAVE in real time, and commit EXACTLY ONCE on final ASR result!
   */
  private async startGlobalOrbVoice(): Promise<void> {
    if (this.isGlobalOrbListening || this.isGlobalOrbProcessing) {
      return;
    }
    this.clearGlobalOrbFallbackTimer();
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
        this.clearGlobalOrbFallbackTimer();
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
        this.clearGlobalOrbFallbackTimer();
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
    NativeKitsService.finishPressHoldVoice();
    this.isGlobalOrbListening = false;
    this.stopWaveAnimation();
    // Wait for CoreSpeechKit's final complete sentence via onFinalText (NEVER commit truncated partials!).
    // Safety fallback fires ONLY if onFinalText fails to arrive within 1200ms.
    this.clearGlobalOrbFallbackTimer();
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
    this.clearGlobalOrbFallbackTimer();
    this.isGlobalOrbProcessing = true;
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    const allMemories: MemoryCard[] = repo.getMemories();

    // Use LIVE AWS AI (OpenRouter) to genuinely decide SAVE vs ASK + semantic recall!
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
        const aiSvcRoute: ByokAiService = new ByokAiService();
        const routeRes: RouteVoiceIntentResponse = await aiSvcRoute.routeVoiceIntentViaServer(
          AppConfig.SERVER_BASE_URL,
          spokenText,
          memSummaries
        );
        intent = routeRes.intent;
        aiMatchedIds = routeRes.matchedMemoryIds;
        aiDirectAnswer = routeRes.directAnswer;
      } catch (_err) {
        // Offline / timeout -> keep sharpened local classifier decision cleanly
      }
    }

    this.globalOrbIntent = intent;

    if (intent === 'ask') {
      // Combine AI semantic matches with local smart search so recall is both intelligent and rock-solid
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

    // SAVE MODE: Only attach user's current GPS for RIGHT-HERE moments (parking / "刚才" / "这里").
    // Future plans like "明天去吃海底捞" must NOT steal home/office GPS — instead we forward-geocode the real place!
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

    const initialDraft: AiCaptureDraft = ContextEngineService.inferCaptureDraft(
      '',
      spokenText,
      rightHereLoc
    );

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
    this.refreshFeed();

    // Show 5-second one-tap "Actually I wanted to ASK" switch banner so misclassifications are zero-friction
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

    promptAction.showToast({
      message: `已记住《${savedCard.title}》，AI 正在配图与查地址…`,
    });

    // Background live enrichment: AI motivation + download cover photo into local sandbox + forward-geocode real place!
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
    const aiSvc: ByokAiService = new ByokAiService();

    aiSvc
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

        // 1. Download cover image to local sandbox so Image() ALWAYS displays reliably!
        let localCoverUri: string = '';
        if (enrichedDraft.remoteCoverImageUrl !== undefined && enrichedDraft.remoteCoverImageUrl.length > 0) {
          localCoverUri = await NativeKitsService.downloadImageToSandbox(
            this.getAbilityContext(),
            enrichedDraft.remoteCoverImageUrl
          );
        }

        // 2. Forward-geocode the real restaurant/place name if not a right-here moment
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

        repo.applyAsyncAiEnrichment(
          savedCard.memoryId,
          enrichedDraft,
          localCoverUri,
          resolvedPlaceLoc
        );
        this.refreshFeed();

        if (localCoverUri.length > 0 || enrichedDraft.remoteCoverImageUrl !== undefined) {
          promptAction.showToast({
            message: `已为《${enrichedDraft.suggestedTitle}》配好实拍图`,
          });
        } else if (enrichedDraft.matchedRecentMemoryTitle !== undefined) {
          promptAction.showToast({
            message: `已自动关联记忆《${enrichedDraft.matchedRecentMemoryTitle}》`,
          });
        }
      })
      .catch(() => {
        // Already saved cleanly on device
      });
  }

  private openCaptureModal(): void {
    this.capturedTitle = '直接按住说话即可，无需先选图';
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

  /**
   * Run instant 0ms on-device scenario guess + parallel live AI understanding (BYOK / AWS OpenRouter).
   */
  private triggerAiIntentGuess(): void {
    const ocr: string = this.capturedOcrText.trim();
    const note: string = this.captureVoiceText.trim();
    if (ocr.length === 0 && note.length === 0 && this.captureLocation === null) {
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

    // Recompute nearby memory count whenever location or inferred district updates
    const nearby: MemoryCard[] = LocalMemoryRepository.getInstance().findNearbyMemories(
      locCtx?.latitude,
      locCtx?.longitude,
      locCtx?.businessDistrict ?? instantDraft.inferredDistrict
    );
    this.captureNearbyCount = nearby.length;

    // Never call any cloud AI if content is sensitive or local-only
    if (this.captureLocalOnly || ByokAiService.isLikelySensitive(ocr)) {
      this.isAiAnalyzing = false;
      return;
    }

    if (ocr.length === 0 && note.length === 0) {
      return;
    }

    // Fire async live AI call (BYOK first, then AWS OpenRouter free channel if signed in)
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

      // Path A: User picked a local non-sensitive photo -> Run TRUE Multimodal Vision (Qwen3.8-Flash-Next / GLM-4V)!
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
              // Persist visual scene description so even zero-text photos are searchable later!
              this.capturedOcrText = `${visionRes.sceneDesc} ${visionRes.implicitTags.join(' ')}`.trim();
            }
            if (this.captureSpaceId.length === 0) {
              this.captureSpaceId = visionDraft.spaceId;
            }
            return;
          }
        }
      }

      // Path B: Voice/text-first capture -> Live Motivation + Auto Recent Link + Auto Web Cover Image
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

        // If user also saved BYOK key and we have OCR text, enrich structured fields directly via BYOK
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

        // Download AI web cover into local sandbox so Image() preview & saved card display 100% reliably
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
        if (
          this.captureLocation === null &&
          merged.inferredLocationName !== undefined &&
          merged.inferredLocationName.length > 0
        ) {
          this.captureLocation = {
            locationName: merged.inferredLocationName,
            businessDistrict: merged.inferredDistrict ?? this.currentDistrict,
            source: 'inferred',
            geofenceRadiusMeters: 500,
            geofenceEnabled: true,
          };
        }
      }
    } catch (_err) {
      // Gracefully keep instant on-device draft without interrupting user flow
    } finally {
      if (seq === this.aiRequestSeq) {
        this.isAiAnalyzing = false;
      }
    }
  }

  private async handlePickRealPhoto(): Promise<void> {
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

      // 1. Prioritize Photo EXIF GPS + upgrade raw street ("xx区xx弄xx号") -> Scenic Landmark POI!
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
        promptAction.showToast({
          message: `已读出照片定位与时间，正在匹配景点/地标…`,
        });

        // Upgrade street number -> real scenic landmark / POI via AWS Overpass/Nominatim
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
              promptAction.showToast({ message: `已识别为地标「${poiRes.poiName}」` });
            }
          })
          .catch(() => {
            this.isResolvingPoi = false;
          });
      } else if (this.lastGps !== null) {
        // Fallback: bind current device GPS if photo has no EXIF GPS (e.g. screenshot)
        this.captureLocation = {
          locationName: this.lastGps.resolvedAddress?.placeName ?? this.currentGpsLabel,
          businessDistrict: this.lastGps.resolvedAddress?.businessDistrict ?? this.currentDistrict,
          fullAddress: this.lastGps.resolvedAddress?.fullAddress,
          latitude: this.lastGps.latitude,
          longitude: this.lastGps.longitude,
          source: 'device_gps',
          geofenceRadiusMeters: 500,
          geofenceEnabled: true,
          distanceMeters: 0,
        };
      }

      if (picked.ocrText.length > 0 && ByokAiService.isLikelySensitive(picked.ocrText)) {
        this.captureLocalOnly = true;
        this.capturedTitle = picked.ocrText.split('\n')[0].slice(0, 18);
        promptAction.showToast({ message: '检测到疑似证件/验证码，已自动切换为「仅存本机」' });
      } else if (picked.exifLocation === undefined) {
        promptAction.showToast({
          message: picked.ocrText.length > 0 ? '选图成功，AI 正在理解图内信息…' : '已安全保存原图，按住可补一句话',
        });
      }

      this.triggerAiIntentGuess();
    } catch (_err) {
      promptAction.showToast({ message: '选图已取消' });
    }
  }

  private async handleBindCurrentGpsInCapture(): Promise<void> {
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
    promptAction.showToast({ message: `已关联当前位置：${place}` });
  }

  /**
   * Siri-style Press-and-Hold: TouchType.Down starts real mic capture (recognitionMode=0),
   * TouchType.Up / Cancel finalizes and commits recognized text directly into captureVoiceText.
   */
  private async onVoicePressDown(): Promise<void> {
    if (this.isListeningVoice) {
      return;
    }
    this.voicePrefixBeforeHold = this.captureVoiceText.trim();
    this.voiceLiveInterim = '';
    this.isListeningVoice = true;
    this.startWaveAnimation();

    const started: boolean = await NativeKitsService.startPressHoldVoice(
      this.getAbilityContext(),
      (partial: string) => {
        this.voiceLiveInterim = partial;
        this.captureVoiceText =
          this.voicePrefixBeforeHold.length > 0
            ? `${this.voicePrefixBeforeHold} ${partial}`
            : partial;
      },
      (finalText: string) => {
        this.isListeningVoice = false;
        this.stopWaveAnimation();
        if (finalText.length > 0) {
          this.captureVoiceText =
            this.voicePrefixBeforeHold.length > 0
              ? `${this.voicePrefixBeforeHold} ${finalText}`
              : finalText;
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
    NativeKitsService.finishPressHoldVoice();
    this.isListeningVoice = false;
    this.stopWaveAnimation();
    this.triggerAiIntentGuess();
  }

  private async handleSaveCapture(): Promise<void> {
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
        : (this.captureVoiceText.trim().length > 0
            ? this.captureVoiceText.trim().slice(0, 18)
            : '随手拾起的记忆');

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
    const linkedCount: number = card.relatedMemoryIds !== undefined ? card.relatedMemoryIds.length : 0;
    this.showCaptureSheet = false;
    this.activeBottomTab = 'home';
    this.refreshFeed();

    if (card.privacy === 'local_only') {
      promptAction.showToast({ message: '已存入本机私密舱，绝不上传云端' });
      return;
    }

    const auth: AuthService = AuthService.getInstance();
    if (auth.isSignedIn() && auth.getDefaultSpaceId().length > 0) {
      promptAction.showToast({
        message: linkedCount > 0 ? `已保存并关联 ${linkedCount} 条附近记忆，同步 AWS 中…` : '已保存，正在后台同步至 AWS…',
      });
      SyncService.getInstance()
        .syncMemoryAndImageToAws(
          auth.getAccessToken(),
          auth.getDefaultSpaceId(),
          card,
          sandboxPath,
          byteSize
        )
        .then(() => {
          promptAction.showToast({ message: '已同步至 AWS Aurora DSQL & 私有 S3' });
        })
        .catch(() => {
          promptAction.showToast({ message: '已安全存本机，联网后自动补传' });
        });
    } else {
      const locMsg: string =
        card.location?.source === 'photo_exif'
          ? `已按照片位置「${card.location.locationName}」保存`
          : '已智能归档到拾忆';
      promptAction.showToast({
        message: linkedCount > 0 ? `${locMsg}，并自动关联 ${linkedCount} 条附近记忆` : locMsg,
      });
    }
  }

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
      promptAction.showToast({
        message: '华为一键登录需先配置 AGC Client ID / Secret；请先用下方验证码直连 AWS',
      });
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
      this.clearSmsTimer();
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
      // Allow instant local prototype shared space creation so user can test immediately!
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
        promptAction.showToast({ message: `已创建《${localSp.name}》，登录后自动同步云端` });
      }
      return;
    }
    try {
      const sp: SpaceItem = await SyncService.getInstance().createSpace(
        auth.getAccessToken(),
        name,
        'shared'
      );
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
      const sp: SpaceItem = await SyncService.getInstance().joinSharedSpace(
        auth.getAccessToken(),
        code
      );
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

  // ==================== HOME FEED BUILDERS ====================

  @Builder
  private TopTabItem(tabKey: string, label: string) {
    Column({ space: 4 }) {
      Text(label)
        .fontSize(this.activeTopTab === tabKey ? 17 : 15)
        .fontWeight(this.activeTopTab === tabKey ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.activeTopTab === tabKey ? MemoraTheme.INK_PRIMARY : MemoraTheme.INK_MUTED)
      Column()
        .width(18)
        .height(2.5)
        .borderRadius(2)
        .backgroundColor(this.activeTopTab === tabKey ? MemoraTheme.INK_PRIMARY : Color.Transparent)
    }
    .padding({ left: 10, right: 10, top: 4, bottom: 2 })
    .onClick(() => {
      this.activeTopTab = tabKey;
      this.refreshFeed();
    })
  }

  @Builder
  private MasonryCard(card: MemoryCard) {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        if (card.localImageUri.length > 0) {
          Image(card.localImageUri)
            .width('100%')
            .height(card.heroHeight)
            .objectFit(ImageFit.Cover)
        } else if (card.remoteImageUrl !== undefined && card.remoteImageUrl.length > 0) {
          Image(card.remoteImageUrl)
            .width('100%')
            .height(card.heroHeight)
            .objectFit(ImageFit.Cover)
        } else if (card.visualKind === 'photo_food') {
          Image($r('app.media.sample_yakiniku'))
            .width('100%')
            .height(card.heroHeight)
            .objectFit(ImageFit.Cover)
        } else if (card.visualKind === 'photo_desk') {
          Image($r('app.media.sample_desk'))
            .width('100%')
            .height(card.heroHeight)
            .objectFit(ImageFit.Cover)
        } else {
          Column({ space: 4 }) {
            Text(card.heroHeadline)
              .fontSize(card.visualKind === 'voucher' || card.visualKind === 'pickup_code' ? 22 : 15)
              .fontWeight(FontWeight.Bold)
              .fontColor(card.heroAccentHex)
              .textAlign(TextAlign.Center)
              .maxLines(2)
            Text(card.heroSubline)
              .fontSize(11)
              .fontColor(MemoraTheme.INK_SECONDARY)
              .textAlign(TextAlign.Center)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .height(card.heroHeight)
          .padding({ left: 10, right: 10 })
          .backgroundColor(card.heroBgHex)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }

        // Top-left Location / Photo EXIF Pill
        if (card.location !== undefined) {
          Text(
            card.location.distanceMeters !== undefined
              ? `${card.location.businessDistrict.replace('商圈', '')} ${this.formatDistance(card.location.distanceMeters)}`
              : card.location.businessDistrict.replace('商圈', '')
          )
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .backgroundColor(MemoraTheme.BG_DARK_GLASS)
            .margin({ left: 8, top: 8 })
            .maxLines(1)
        }

        // Bottom-left Urgency / Temp Badge
        if (card.urgencyBadge !== undefined) {
          Text(card.urgencyBadge)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .backgroundColor(MemoraTheme.ACCENT_CORAL)
            .position({ x: 8, y: card.heroHeight - 26 })
        }

        // Bottom-right Thread / Linked count badge
        if (card.relatedMemoryIds !== undefined && card.relatedMemoryIds.length > 0) {
          Text(`关联${card.relatedMemoryIds.length}`)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .padding({ left: 7, right: 7, top: 3, bottom: 3 })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .backgroundColor(MemoraTheme.BG_DARK_GLASS)
            .position({ x: '62%', y: card.heroHeight - 26 })
        } else if (card.threadCount > 1) {
          Text(`${card.threadCount}张`)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .padding({ left: 7, right: 7, top: 3, bottom: 3 })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .backgroundColor(MemoraTheme.BG_DARK_GLASS)
            .position({ x: '68%', y: card.heroHeight - 26 })
        }
      }
      .width('100%')
      .clip(true)

      Column({ space: 6 }) {
        Text(card.title)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.INK_PRIMARY)
          .lineHeight(19)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Row() {
          Row({ space: 5 }) {
            Column()
              .width(10)
              .height(10)
              .borderRadius(5)
              .backgroundColor(
                card.privacy === 'local_only'
                  ? MemoraTheme.INK_MUTED
                  : (card.isSharedSpace ? MemoraTheme.ACCENT_MINT : MemoraTheme.INK_PRIMARY)
              )
            Text(card.privacy === 'local_only' ? '仅本机' : card.spaceName)
              .fontSize(11)
              .fontColor(MemoraTheme.INK_MUTED)
              .maxLines(1)
          }
          Blank()
          Text(card.updatedAtLabel)
            .fontSize(11)
            .fontColor(MemoraTheme.INK_MUTED)
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 10, bottom: 11 })
    }
    .width('100%')
    .borderRadius(MemoraTheme.RADIUS_CARD)
    .backgroundColor(MemoraTheme.BG_CARD)
    .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
    .clip(true)
    .onClick(() => {
      this.openDetail(card, null);
    })
  }

  @Builder
  private HomeFeedView() {
    Column() {
      // 1. Minimal Top Bar: 此刻 | 拾忆 | 共享 + Search Toggle
      Row() {
        Row({ space: 4 }) {
          this.TopTabItem('now', '此刻')
          this.TopTabItem('feed', '拾忆')
          this.TopTabItem('shared', '共享')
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
            this.showSearchBar = !this.showSearchBar;
            if (!this.showSearchBar) {
              this.searchQuery = '';
              this.refreshFeed();
            }
          })
      }
      .width('100%')
      .padding({ left: 16, right: 12, top: 10, bottom: 6 })
      .backgroundColor(MemoraTheme.BG_CANVAS)

      // Active Space Scope Chip (when entered from Spaces Hub)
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

      // Natural-Language Smart Search Bar + Quick Question Chips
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

      // 2. Single-Row Channel Filter Pills
      Scroll() {
        Row({ space: 8 }) {
          ForEach(FILTER_PILLS, (pill: FilterPillItem) => {
            Text(pill.label)
              .fontSize(12.5)
              .fontWeight(this.activeFilter === pill.key ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.activeFilter === pill.key ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_SECONDARY)
              .padding({ left: 14, right: 14, top: 6, bottom: 6 })
              .borderRadius(MemoraTheme.RADIUS_PILL)
              .backgroundColor(this.activeFilter === pill.key ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_CARD)
              .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
              .onClick(() => {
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

      // 3. Main Feed: Smart Search Direct Answer OR Thin Mind-Reader Strip + 2-Column Masonry Grid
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
              Column()
                .width(7)
                .height(7)
                .borderRadius(4)
                .backgroundColor(MemoraTheme.ACCENT_MINT)
              Text(this.topRecommendation.bannerLabel)
                .fontSize(12.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_PRIMARY)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text('›')
                .fontSize(16)
                .fontColor(MemoraTheme.INK_MUTED)
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .borderRadius(12)
            .backgroundColor(MemoraTheme.BG_SUBTLE)
            .onClick(() => {
              if (this.topRecommendation !== null) {
                const target: MemoryCard | undefined =
                  LocalMemoryRepository.getInstance().getMemoryById(this.topRecommendation.targetMemoryId);
                if (target !== undefined) {
                  this.openDetail(target, this.topRecommendation);
                }
              }
            })
          }

          if (this.memories.length === 0) {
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
                  this.activeFilter = 'all';
                  this.activeTopTab = 'feed';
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
                ForEach(this.getLeftColumnMemories(), (card: MemoryCard) => {
                  this.MasonryCard(card)
                }, (card: MemoryCard) => `${card.memoryId}_${card.syncVersion}`)
              }
              .layoutWeight(1)

              Column({ space: MemoraTheme.GRID_GAP }) {
                ForEach(this.getRightColumnMemories(), (card: MemoryCard) => {
                  this.MasonryCard(card)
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
    .layoutWeight(1)
    .width('100%')
  }

  // ==================== FLAGSHIP SPACES HUB (XIAOHONGSHU x DEWU x APPLE PHOTOS) ====================

  @Builder
  private SpaceAlbumCard(sp: SpaceItem) {
    Column() {
      // Visual Cover Zone
      Stack({ alignContent: Alignment.TopStart }) {
        if (LocalMemoryRepository.getInstance().getSpaceCoverCard(sp.spaceId)?.localImageUri.length) {
          Image(LocalMemoryRepository.getInstance().getSpaceCoverCard(sp.spaceId)!.localImageUri)
            .width('100%')
            .height(106)
            .objectFit(ImageFit.Cover)
        } else if (sp.spaceId === 'space_dining') {
          Image($r('app.media.sample_yakiniku'))
            .width('100%')
            .height(106)
            .objectFit(ImageFit.Cover)
        } else if (sp.spaceId === 'space_home') {
          Image($r('app.media.sample_desk'))
            .width('100%')
            .height(106)
            .objectFit(ImageFit.Cover)
        } else {
          // Clean Dewu editorial monochrome cover for Personal / New shared space
          Column() {
            Text(sp.name.slice(0, 2))
              .fontSize(32)
              .fontWeight(FontWeight.Bold)
              .fontColor(sp.spaceType === 'shared' ? '#0D9488' : '#3F434D')
              .opacity(0.28)
          }
          .width('100%')
          .height(106)
          .backgroundColor(sp.spaceType === 'shared' ? '#E6F7F5' : '#ECEEF3')
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }

        // Top-left Glass Type Pill
        Text(sp.spaceType === 'shared' ? `共享 · ${sp.memberCount}人` : '个人空间')
          .fontSize(10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.INK_ON_DARK)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .backgroundColor(sp.spaceType === 'shared' ? '#B3009E90' : MemoraTheme.BG_DARK_GLASS)
          .margin({ left: 8, top: 8 })

        // Bottom-right Count Pill
        Text(`${LocalMemoryRepository.getInstance().getSpaceMemoryCount(sp.spaceId)} 条`)
          .fontSize(10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.INK_ON_DARK)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .backgroundColor(MemoraTheme.BG_DARK_GLASS)
          .position({ x: '64%', y: 78 })
      }
      .width('100%')
      .height(106)
      .clip(true)

      // Clean White Album Meta Footer
      Column({ space: 8 }) {
        Text(sp.name)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Row() {
          // Member avatar stack
          Row() {
            Column() {
              Text('我')
                .fontSize(9.5)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_ON_DARK)
            }
            .width(20)
            .height(20)
            .borderRadius(10)
            .backgroundColor(MemoraTheme.INK_PRIMARY)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)

            if (sp.spaceType === 'shared') {
              Column() {
                Text('TA')
                  .fontSize(8.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.INK_ON_DARK)
              }
              .width(20)
              .height(20)
              .borderRadius(10)
              .backgroundColor(MemoraTheme.ACCENT_MINT)
              .border({ width: 1.5, color: MemoraTheme.BG_CARD })
              .margin({ left: -6 })
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
            }
          }

          Blank()

          if (sp.spaceType === 'shared' && sp.inviteCode !== undefined) {
            Text(`码 ${sp.inviteCode}`)
              .fontSize(10.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(MemoraTheme.INK_SECONDARY)
              .padding({ left: 7, right: 7, top: 3, bottom: 3 })
              .borderRadius(MemoraTheme.RADIUS_PILL)
              .backgroundColor(MemoraTheme.BG_SUBTLE)
              .onClick(async () => {
                await NativeKitsService.copyToClipboard(sp.inviteCode!);
                promptAction.showToast({ message: `已复制空间邀请码：${sp.inviteCode}` });
              })
          } else {
            Text('默认')
              .fontSize(11)
              .fontColor(MemoraTheme.INK_MUTED)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 12 })
    }
    .width('100%')
    .borderRadius(16)
    .backgroundColor(MemoraTheme.BG_CARD)
    .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
    .clip(true)
    .onClick(() => {
      this.selectedSpaceFilterId = sp.spaceId;
      this.selectedSpaceFilterName = sp.name;
      this.activeTopTab = 'feed';
      this.activeFilter = 'all';
      this.activeBottomTab = 'home';
      this.refreshFeed();
    })
  }

  @Builder
  private SpacesHubView() {
    Column() {
      // 1. Clean Flagship Top Navigation Bar
      Row() {
        Text('空间')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
        Blank()
        Button('+ 新建 / 加入')
          .height(34)
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.INK_ON_DARK)
          .backgroundColor(MemoraTheme.INK_PRIMARY)
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .onClick(() => {
            this.spaceModalTab = 'create';
            this.showCreateJoinSheet = true;
          })
          .bindSheet($$this.showCreateJoinSheet, this.CreateJoinSpaceSheet(), {
            detents: [SheetSize.MEDIUM],
            preferType: SheetType.BOTTOM,
            showClose: false,
            backgroundColor: MemoraTheme.BG_CARD,
            dragBar: true,
          })
      }
      .width('100%')
      .padding({ left: 18, right: 16, top: 14, bottom: 10 })
      .backgroundColor(MemoraTheme.BG_CANVAS)

      Scroll() {
        Column({ space: 18 }) {
          // 2. Profile & Cloud Sync Hero Card (Dewu / Apple Style)
          Column({ space: 16 }) {
            Row({ space: 14 }) {
              // Carbon-black Avatar Circle with Subtle Mint Online Ring
              Stack({ alignContent: Alignment.BottomEnd }) {
                Image($r('app.media.app_icon'))
                  .width(54)
                  .height(54)
                  .borderRadius(16)
                  .objectFit(ImageFit.Cover)
                Column()
                  .width(14)
                  .height(14)
                  .borderRadius(7)
                  .backgroundColor(this.isLoggedIn ? MemoraTheme.ACCENT_MINT : '#CBD5E1')
                  .border({ width: 2.5, color: MemoraTheme.BG_CARD })
              }

              Column({ space: 4 }) {
                Text(this.isLoggedIn ? '拾忆云端账户' : '本机体验模式')
                  .fontSize(17)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                Text(
                  this.isLoggedIn
                    ? `AWS Aurora DSQL · ${AppConfig.AWS_REGION} 实时同步`
                    : '登录同步共享空间、多端备份与位置推送'
                )
                  .fontSize(12)
                  .fontColor(MemoraTheme.INK_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Button(this.isLoggedIn ? '账号 ›' : '去登录')
                .height(34)
                .fontSize(12.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.isLoggedIn ? MemoraTheme.INK_PRIMARY : MemoraTheme.INK_ON_DARK)
                .backgroundColor(this.isLoggedIn ? MemoraTheme.BG_SUBTLE : MemoraTheme.INK_PRIMARY)
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .onClick(() => {
                  this.showAccountSheet = true;
                })
                .bindSheet($$this.showAccountSheet, this.AccountLoginSheet(), {
                  detents: [SheetSize.MEDIUM, SheetSize.LARGE],
                  preferType: SheetType.BOTTOM,
                  showClose: false,
                  backgroundColor: MemoraTheme.BG_CARD,
                  dragBar: true,
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Divider().color(MemoraTheme.BORDER_HAIRLINE)

            // 3-Column Live Metrics Strip
            Row() {
              Column({ space: 3 }) {
                Text(`${LocalMemoryRepository.getInstance().getActiveMemories().length}`)
                  .fontSize(20)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                Text('有效记忆')
                  .fontSize(11.5)
                  .fontColor(MemoraTheme.INK_MUTED)
              }
              .layoutWeight(1)
              .onClick(() => {
                this.selectedSpaceFilterId = '';
                this.selectedSpaceFilterName = '';
                this.activeFilter = 'all';
                this.activeBottomTab = 'home';
                this.refreshFeed();
              })

              Column()
                .width(0.5)
                .height(26)
                .backgroundColor(MemoraTheme.BORDER_HAIRLINE)

              Column({ space: 3 }) {
                Text(`${this.spaces.length}`)
                  .fontSize(20)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                Text('协作空间')
                  .fontSize(11.5)
                  .fontColor(MemoraTheme.INK_MUTED)
              }
              .layoutWeight(1)

              Column()
                .width(0.5)
                .height(26)
                .backgroundColor(MemoraTheme.BORDER_HAIRLINE)

              Column({ space: 3 }) {
                Text(`${LocalMemoryRepository.getInstance().getLocatedMemoryCount()}`)
                  .fontSize(20)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.ACCENT_MINT)
                Text('已关联地点')
                  .fontSize(11.5)
                  .fontColor(MemoraTheme.INK_MUTED)
              }
              .layoutWeight(1)
              .onClick(() => {
                this.activeFilter = 'nearby';
                this.activeBottomTab = 'home';
                this.refreshFeed();
              })
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .borderRadius(18)
          .backgroundColor(MemoraTheme.BG_CARD)
          .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })

          // 3. Visual Spaces Album Section (2-Column Grid)
          Column({ space: 12 }) {
            Row() {
              Text('我的空间专辑')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_PRIMARY)
              Blank()
              Text('邀请码加入 ›')
                .fontSize(12.5)
                .fontColor(MemoraTheme.INK_SECONDARY)
                .onClick(() => {
                  this.spaceModalTab = 'join';
                  this.showCreateJoinSheet = true;
                })
            }
            .width('100%')

            Row({ space: 12 }) {
              Column({ space: 12 }) {
                ForEach(this.getLeftSpaces(), (sp: SpaceItem) => {
                  this.SpaceAlbumCard(sp)
                }, (sp: SpaceItem) => `${sp.spaceId}_${sp.syncVersion}`)
              }
              .layoutWeight(1)

              Column({ space: 12 }) {
                ForEach(this.getRightSpaces(), (sp: SpaceItem) => {
                  this.SpaceAlbumCard(sp)
                }, (sp: SpaceItem) => `${sp.spaceId}_${sp.syncVersion}`)

                // Xiaohongshu-style "+ Create Shared Space" Card Tile
                Column({ space: 6 }) {
                  Text('+')
                    .fontSize(26)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_SECONDARY)
                  Text('新建共享空间')
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_SECONDARY)
                  Text('和家人朋友一起存')
                    .fontSize(11)
                    .fontColor(MemoraTheme.INK_MUTED)
                }
                .width('100%')
                .height(166)
                .borderRadius(16)
                .backgroundColor(MemoraTheme.BG_CARD)
                .border({ width: 1, style: BorderStyle.Dashed, color: MemoraTheme.BORDER_STRONG })
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .onClick(() => {
                  this.spaceModalTab = 'create';
                  this.showCreateJoinSheet = true;
                })
              }
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          }
          .width('100%')

          // 4. Clean Grouped Settings Card (Apple / WeChat / Dewu Minimalism)
          Column({ space: 8 }) {
            Text('安全与智能能力')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(MemoraTheme.INK_SECONDARY)
              .width('100%')

            Column() {
              // Row 1: Local Private Vault
              Row({ space: 12 }) {
                Column() {
                  Text('密')
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                }
                .width(34)
                .height(34)
                .borderRadius(10)
                .backgroundColor(MemoraTheme.BG_SUBTLE)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)

                Column({ space: 2 }) {
                  Text('本地私密舱')
                    .fontSize(14.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                  Text('身份证、验证码仅存本机，绝不上云')
                    .fontSize(11.5)
                    .fontColor(MemoraTheme.INK_MUTED)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text(`${LocalMemoryRepository.getInstance().getPrivateMemoryCount()} 条 ›`)
                  .fontSize(12.5)
                  .fontColor(MemoraTheme.INK_MUTED)
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 14, bottom: 14 })
              .onClick(() => {
                this.activeFilter = 'private';
                this.selectedSpaceFilterId = '';
                this.activeBottomTab = 'home';
                this.refreshFeed();
              })

              Divider().color(MemoraTheme.BORDER_HAIRLINE).margin({ left: 60 })

              // Row 2: AI Understanding & BYOK Key (opens dedicated BYOK Sheet)
              Row({ space: 12 }) {
                Column() {
                  Text('AI')
                    .fontSize(12)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(MemoraTheme.ACCENT_MINT)
                }
                .width(34)
                .height(34)
                .borderRadius(10)
                .backgroundColor(MemoraTheme.ACCENT_MINT_SOFT)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)

                Column({ space: 2 }) {
                  Text('AI 理解与自带 Key (BYOK)')
                    .fontSize(14.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                  Text(
                    this.hasSavedByokKey
                      ? `已加密存储 · ${this.byokModelName}`
                      : 'AssetStoreKit 硬件加密 · 当前使用免费原型通道'
                  )
                    .fontSize(11.5)
                    .fontColor(MemoraTheme.INK_MUTED)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text(this.hasSavedByokKey ? '已配置 ›' : '配置 ›')
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.hasSavedByokKey ? MemoraTheme.ACCENT_MINT : MemoraTheme.INK_SECONDARY)
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 14, bottom: 14 })
              .onClick(() => {
                this.showByokSheet = true;
              })
              .bindSheet($$this.showByokSheet, this.ByokConfigSheet(), {
                detents: [SheetSize.MEDIUM],
                preferType: SheetType.BOTTOM,
                showClose: false,
                backgroundColor: MemoraTheme.BG_CARD,
                dragBar: true,
              })

              Divider().color(MemoraTheme.BORDER_HAIRLINE).margin({ left: 60 })

              // Row 3: Photo EXIF GPS & Geofence Radar
              Row({ space: 12 }) {
                Column() {
                  Text('位')
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#2563EB')
                }
                .width(34)
                .height(34)
                .borderRadius(10)
                .backgroundColor('#EFF6FF')
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)

                Column({ space: 2 }) {
                  Text('照片 EXIF 定位与商圈围栏')
                    .fontSize(14.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                  Text(`当前感知：${this.currentGpsLabel}（点此刷新）`)
                    .fontSize(11.5)
                    .fontColor(MemoraTheme.INK_MUTED)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text('刷新 ›')
                  .fontSize(12.5)
                  .fontColor(MemoraTheme.INK_SECONDARY)
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 14, bottom: 14 })
              .onClick(() => {
                this.refreshCurrentGps(true);
              })
            }
            .width('100%')
            .borderRadius(16)
            .backgroundColor(MemoraTheme.BG_CARD)
            .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
          }
          .width('100%')
        }
        .padding({ left: 16, right: 16, top: 4, bottom: 28 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .layoutWeight(1)
    .width('100%')
  }

  // ==================== CAPTURE SHEET (PHOTO EXIF GPS + AI GHOST SUGGESTION + SIRI VOICE) ====================

  @Builder
  private SiriVoiceWaveIndicator() {
    Row({ space: 5 }) {
      Column()
        .width(4)
        .height(this.wavePhase % 2 === 0 ? 18 : 10)
        .borderRadius(2)
        .backgroundColor('#FF3B5C')
      Column()
        .width(4)
        .height(this.wavePhase === 1 ? 26 : 14)
        .borderRadius(2)
        .backgroundColor('#A855F7')
      Column()
        .width(4)
        .height(this.wavePhase === 2 ? 28 : 16)
        .borderRadius(2)
        .backgroundColor('#00B8A9')
      Column()
        .width(4)
        .height(this.wavePhase === 3 ? 22 : 12)
        .borderRadius(2)
        .backgroundColor('#3B82F6')
      Column()
        .width(4)
        .height(this.wavePhase % 2 === 1 ? 18 : 10)
        .borderRadius(2)
        .backgroundColor('#FF3B5C')
    }
    .height(30)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private CaptureSheetContent() {
    Scroll() {
      Column({ space: 12 }) {
        // 1. Smart Visual Preview Card (Local Photo OR AI Auto-Fetched Web Cover OR App Icon)
        Row({ space: 12 }) {
          if (this.capturedFileUri.length > 0) {
            Image(this.capturedFileUri)
              .width(58)
              .height(58)
              .borderRadius(12)
              .objectFit(ImageFit.Cover)
          } else if (
            this.aiDraft?.remoteCoverImageUrl !== undefined &&
            this.aiDraft.remoteCoverImageUrl.length > 0
          ) {
            Image(this.aiDraft.remoteCoverImageUrl)
              .width(58)
              .height(58)
              .borderRadius(12)
              .objectFit(ImageFit.Cover)
          } else {
            Image($r('app.media.app_icon'))
              .width(58)
              .height(58)
              .borderRadius(12)
              .objectFit(ImageFit.Cover)
          }

          Column({ space: 4 }) {
            Text(this.capturedTitle)
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(MemoraTheme.INK_PRIMARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Row({ space: 6 }) {
              Column()
                .width(7)
                .height(7)
                .borderRadius(4)
                .backgroundColor(MemoraTheme.ACCENT_MINT)
              Text(
                this.capturedFileUri.length > 0
                  ? (this.captureLocation?.source === 'photo_exif'
                      ? '已读取照片 EXIF 定位 + 端侧 OCR'
                      : '已存沙箱 · 端侧 OCR & AI 已就绪')
                  : (this.aiDraft?.imageSourceLabel !== undefined
                      ? `${this.aiDraft.imageSourceLabel} · 已自动匹配视觉封面`
                      : (this.isAiAnalyzing
                          ? 'AI 正在理解动机并为你找配图…'
                          : '说出店名或想法，自动关联照片或联网配图'))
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

        // 2. Photo EXIF Scenic Landmark + Shooting Time Association Card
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
                } else if (this.captureNearbyCount > 0) {
                  Text(`自动关联附近 ${this.captureNearbyCount} 条记忆`)
                    .fontSize(11)
                    .fontColor(MemoraTheme.ACCENT_MINT)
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

          // Photo EXIF Shooting Time + Holiday Tag
          if (this.capturedPhotoTakenLabel.length > 0 || this.capturedPhotoTakenAt.length > 0) {
            Row({ space: 6 }) {
              Text('拍摄时间')
                .fontSize(10.5)
                .fontWeight(FontWeight.Medium)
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

          // 1-Tap Nearby Scenic Landmark Switcher Chips (when multiple POIs are adjacent)
          if (this.nearbyLandmarkChoices.length > 1) {
            Scroll() {
              Row({ space: 6 }) {
                Text('附近地标:')
                  .fontSize(11)
                  .fontColor(MemoraTheme.INK_MUTED)
                ForEach(this.nearbyLandmarkChoices, (poiName: string) => {
                  Text(poiName)
                    .fontSize(11)
                    .fontWeight(
                      this.captureLocation?.locationName === poiName ? FontWeight.Bold : FontWeight.Normal
                    )
                    .fontColor(
                      this.captureLocation?.locationName === poiName
                        ? MemoraTheme.INK_ON_DARK
                        : MemoraTheme.INK_SECONDARY
                    )
                    .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                    .borderRadius(MemoraTheme.RADIUS_PILL)
                    .backgroundColor(
                      this.captureLocation?.locationName === poiName
                        ? MemoraTheme.INK_PRIMARY
                        : MemoraTheme.BG_CARD
                    )
                    .onClick(() => {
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

        // 3. AI Ghost Suggestion Card ("隐输入"：AI 读懂图 + 话，猜测你要干嘛，一键采纳或直接点完成生效)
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
              Text(this.isAiAnalyzing ? 'AI 深度理解中…' : this.aiDraft.sourceBadge)
                .fontSize(10.5)
                .fontColor(MemoraTheme.INK_MUTED)
            }
            .width('100%')

            Text(`动机洞察：${this.aiDraft.suggestedNote}`)
              .fontSize(12.5)
              .fontColor(MemoraTheme.INK_SECONDARY)
              .lineHeight(18)
              .width('100%')

            if (this.aiDraft.matchedRecentMemoryTitle !== undefined) {
              Text(`已自动关联刚存记忆：《${this.aiDraft.matchedRecentMemoryTitle}》`)
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.ACCENT_MINT)
                .width('100%')
            } else if (this.aiDraft.remoteCoverImageUrl !== undefined) {
              Text('未选图 · 已根据你说的店名/内容自动联网配图')
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor('#2563EB')
                .width('100%')
            }

            Row({ space: 8 }) {
              if (this.captureVoiceText.trim().length === 0) {
                Button('采纳填入文本框')
                  .height(30)
                  .fontSize(11.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(MemoraTheme.INK_ON_DARK)
                  .backgroundColor(MemoraTheme.INK_PRIMARY)
                  .borderRadius(MemoraTheme.RADIUS_PILL)
                  .onClick(() => {
                    if (this.aiDraft !== null) {
                      this.captureVoiceText = this.aiDraft.suggestedNote;
                      promptAction.showToast({ message: '已填入，可继续修改或直接保存' });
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

        // 4. Siri-style Live Voice Banner when holding button
        if (this.isListeningVoice) {
          Row({ space: 12 }) {
            this.SiriVoiceWaveIndicator()
            Column({ space: 2 }) {
              Text('正在聆听，松开结束输入…')
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_PRIMARY)
              Text(
                this.voiceLiveInterim.length > 0
                  ? this.voiceLiveInterim
                  : '说一句如“停在B2-086车位”或“带爸妈周末来吃”'
              )
                .fontSize(12)
                .fontColor(MemoraTheme.INK_SECONDARY)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .borderRadius(14)
          .backgroundColor('#F4F0FF')
          .border({ width: 1, color: '#DDD6FE' })
        }

        // 5. Large Editable Voice/Text Input (Placeholder dynamically mirrors AI ghost guess!)
        TextArea({
          text: this.captureVoiceText,
          placeholder:
            this.aiDraft !== null
              ? `不说话直接点「完成」将自动采用：${this.aiDraft.suggestedNote}`
              : '按住下方按钮说一句话，松开后直接填在这里（也可留空让 AI 猜）…',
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

        // 6. Quick Target Space Pills (Auto-selected by AI, 1-tap override)
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.spaces, (sp: SpaceItem) => {
              Text(sp.spaceType === 'shared' ? `共享 · ${sp.name}` : sp.name)
                .fontSize(12)
                .fontWeight(this.captureSpaceId === sp.spaceId ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(
                  this.captureSpaceId === sp.spaceId ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_SECONDARY
                )
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(
                  this.captureSpaceId === sp.spaceId ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_SUBTLE
                )
                .onClick(() => {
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

        // 8. Siri-Style Press-and-Hold Pill + Done Button
        Row({ space: 10 }) {
          Row({ space: 8 }) {
            if (this.isListeningVoice) {
              this.SiriVoiceWaveIndicator()
              Text('松开结束')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_ON_DARK)
            } else {
              Text('按住说话 · 松开即填入')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_ON_DARK)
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

  // ==================== FOCUSED MODAL SHEETS FOR SPACES HUB ====================

  @Builder
  private CreateJoinSpaceSheet() {
    Column({ space: 16 }) {
      // Clean Segmented Switcher
      Row({ space: 6 }) {
        Button('新建共享空间')
          .layoutWeight(1)
          .height(38)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.spaceModalTab === 'create' ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_SECONDARY)
          .backgroundColor(this.spaceModalTab === 'create' ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_SUBTLE)
          .borderRadius(10)
          .onClick(() => {
            this.spaceModalTab = 'create';
          })
        Button('邀请码加入')
          .layoutWeight(1)
          .height(38)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.spaceModalTab === 'join' ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_SECONDARY)
          .backgroundColor(this.spaceModalTab === 'join' ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_SUBTLE)
          .borderRadius(10)
          .onClick(() => {
            this.spaceModalTab = 'join';
          })
      }
      .width('100%')

      if (this.spaceModalTab === 'create') {
        Column({ space: 12 }) {
          Text('和家人、伴侣或朋友共用一个空间，截图与地点自动同步。')
            .fontSize(13)
            .fontColor(MemoraTheme.INK_SECONDARY)
            .width('100%')
          TextInput({ placeholder: '空间名称，如：周末探店 / 云南旅行 / 装修灵感', text: this.newSpaceNameInput })
            .height(46)
            .fontSize(15)
            .backgroundColor(MemoraTheme.BG_CANVAS)
            .borderRadius(12)
            .padding({ left: 14, right: 14 })
            .onChange((v: string) => {
              this.newSpaceNameInput = v;
            })
          Button('创建并复制邀请码')
            .width('100%')
            .height(46)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .backgroundColor(MemoraTheme.INK_PRIMARY)
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .onClick(() => {
              this.handleCreateSharedSpace();
            })
        }
        .width('100%')
      } else {
        Column({ space: 12 }) {
          Text('输入朋友分享给你的 8 位空间邀请码即可加入协作。')
            .fontSize(13)
            .fontColor(MemoraTheme.INK_SECONDARY)
            .width('100%')
          TextInput({ placeholder: '输入邀请码（如 MEMORA88）', text: this.joinInviteCodeInput })
            .height(46)
            .fontSize(15)
            .backgroundColor(MemoraTheme.BG_CANVAS)
            .borderRadius(12)
            .padding({ left: 14, right: 14 })
            .onChange((v: string) => {
              this.joinInviteCodeInput = v;
            })
          Button('立即加入空间')
            .width('100%')
            .height(46)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .backgroundColor(MemoraTheme.INK_PRIMARY)
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .onClick(() => {
              this.handleJoinSharedSpace();
            })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 28 })
    .backgroundColor(MemoraTheme.BG_CARD)
  }

  @Builder
  private AccountLoginSheet() {
    Column({ space: 16 }) {
      Column({ space: 4 }) {
        Text(this.isLoggedIn ? '已连接拾忆云端服务' : '登录拾忆云同步')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
        Text(
          this.isLoggedIn
            ? `AWS Aurora DSQL & 私有 S3（${AppConfig.AWS_REGION}）`
            : '开启多端云同步、共享空间协作与位置主动提醒'
        )
          .fontSize(12.5)
          .fontColor(MemoraTheme.INK_MUTED)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')

      if (this.isLoggedIn) {
        Button('退出云端登录（保留本机记忆）')
          .width('100%')
          .height(46)
          .fontSize(14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.ACCENT_CORAL)
          .backgroundColor(MemoraTheme.ACCENT_CORAL_SOFT)
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .onClick(() => {
            this.handleHuaweiLogin();
          })
      } else {
        // Hero Huawei ID Login Button
        Button('华为账号一键登录')
          .width('100%')
          .height(48)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_ON_DARK)
          .backgroundColor('#CE0E2D')
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .onClick(() => {
            this.handleHuaweiLogin();
          })

        Row({ space: 10 }) {
          Divider().layoutWeight(1).color(MemoraTheme.BORDER_HAIRLINE)
          Text('或手机号验证码登录')
            .fontSize(11.5)
            .fontColor(MemoraTheme.INK_MUTED)
          Divider().layoutWeight(1).color(MemoraTheme.BORDER_HAIRLINE)
        }
        .width('100%')

        Column({ space: 10 }) {
          Row({ space: 8 }) {
            TextInput({ placeholder: '手机号如 +8613800138000', text: this.smsPhoneInput })
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .backgroundColor(MemoraTheme.BG_CANVAS)
              .borderRadius(12)
              .padding({ left: 12, right: 12 })
              .onChange((v: string) => {
                this.smsPhoneInput = v;
              })

            Button(
              this.isSendingSms
                ? '发送中…'
                : (this.smsCooldown > 0 ? `${this.smsCooldown}s 后重发` : '发验证码')
            )
              .height(44)
              .fontSize(12.5)
              .enabled(this.smsCooldown === 0 && !this.isSendingSms)
              .fontColor(
                this.smsCooldown > 0 || this.isSendingSms
                  ? '#9CA3AF'
                  : MemoraTheme.INK_PRIMARY
              )
              .backgroundColor(
                this.smsCooldown > 0 || this.isSendingSms
                  ? '#E5E7EB'
                  : MemoraTheme.BG_CARD
              )
              .border({
                width: 1,
                color: this.smsCooldown > 0 || this.isSendingSms ? '#E5E7EB' : MemoraTheme.BORDER_STRONG,
              })
              .borderRadius(12)
              .onClick(() => {
                this.handleSendSmsOtp();
              })
          }
          .width('100%')

          Row({ space: 8 }) {
            TextInput({ placeholder: '输入 6 位验证码', text: this.smsCodeInput })
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .backgroundColor(MemoraTheme.BG_CANVAS)
              .borderRadius(12)
              .padding({ left: 12, right: 12 })
              .onChange((v: string) => {
                this.smsCodeInput = v;
              })

            Button(this.isVerifyingSms ? '登录中…' : '验证登录')
              .height(44)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .enabled(!this.isVerifyingSms)
              .fontColor(MemoraTheme.INK_ON_DARK)
              .backgroundColor(this.isVerifyingSms ? '#9CA3AF' : MemoraTheme.INK_PRIMARY)
              .borderRadius(12)
              .onClick(() => {
                this.handleVerifySmsOtp();
              })
          }
          .width('100%')
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 28 })
    .backgroundColor(MemoraTheme.BG_CARD)
  }

  @Builder
  private ByokConfigSheet() {
    Column({ space: 12 }) {
      Column({ space: 3 }) {
        Text('自带 AI 密钥 (BYOK)')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
        Text('密钥仅加密存在本机鸿蒙 AssetStoreKit，端侧直连模型，永不经过拾忆服务器。')
          .fontSize(12)
          .fontColor(MemoraTheme.INK_MUTED)
          .lineHeight(17)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')

      TextInput({ placeholder: 'HTTPS 接口地址（如 OpenRouter）', text: this.byokBaseUrl })
        .height(42)
        .fontSize(13.5)
        .backgroundColor(MemoraTheme.BG_CANVAS)
        .borderRadius(12)
        .padding({ left: 12, right: 12 })
        .onChange((v: string) => {
          this.byokBaseUrl = v;
        })
      TextInput({ placeholder: '模型 ID', text: this.byokModelName })
        .height(42)
        .fontSize(13.5)
        .backgroundColor(MemoraTheme.BG_CANVAS)
        .borderRadius(12)
        .padding({ left: 12, right: 12 })
        .onChange((v: string) => {
          this.byokModelName = v;
        })
      TextInput({ placeholder: '输入你的 API Key（加密存储，不回显）', text: this.byokApiKeyInput })
        .type(InputType.Password)
        .height(42)
        .fontSize(13.5)
        .backgroundColor(MemoraTheme.BG_CANVAS)
        .borderRadius(12)
        .padding({ left: 12, right: 12 })
        .onChange((v: string) => {
          this.byokApiKeyInput = v;
        })

      Button('加密保存到本机')
        .width('100%')
        .height(46)
        .fontSize(14.5)
        .fontWeight(FontWeight.Medium)
        .fontColor(MemoraTheme.INK_ON_DARK)
        .backgroundColor(MemoraTheme.INK_PRIMARY)
        .borderRadius(MemoraTheme.RADIUS_PILL)
        .onClick(() => {
          this.handleSaveByokConfig();
        })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 28 })
    .backgroundColor(MemoraTheme.BG_CARD)
  }

  @Builder
  private RankedRecallSheetContent() {
    Scroll() {
      Column({ space: 14 }) {
        if (this.recallResult !== null && this.recallResult.candidates.length > 0) {
          // Header: Question + AI Direct Answer
          Column({ space: 4 }) {
            Row({ space: 6 }) {
              Text('✦ AI 动机召回')
                .fontSize(11.5)
                .fontWeight(FontWeight.Bold)
                .fontColor('#6D28D9')
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor('#EDE9FE')
              Text(`“${this.recallQueryText}”`)
                .fontSize(12)
                .fontColor(MemoraTheme.INK_MUTED)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              Text('其实是想存 ›')
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_PRIMARY)
                .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(MemoraTheme.BG_SUBTLE)
                .onClick(() => {
                  const textToSave: string = this.recallQueryText;
                  this.showRecallSheet = false;
                  this.executeGlobalOrbIntent(textToSave, 'save');
                })
            }
            .width('100%')

            Text(this.recallResult.headline)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(MemoraTheme.INK_PRIMARY)
              .width('100%')
            Text(this.recallResult.detail)
              .fontSize(12.5)
              .fontColor(MemoraTheme.INK_SECONDARY)
              .lineHeight(18)
              .width('100%')
          }
          .width('100%')

          // #1 Top-Scored Large Hero Card
          Column() {
            Stack({ alignContent: Alignment.TopStart }) {
              if (this.recallResult.candidates[0].card.localImageUri.length > 0) {
                Image(this.recallResult.candidates[0].card.localImageUri)
                  .width('100%')
                  .height(190)
                  .objectFit(ImageFit.Cover)
              } else if (
                this.recallResult.candidates[0].card.remoteImageUrl !== undefined &&
                this.recallResult.candidates[0].card.remoteImageUrl.length > 0
              ) {
                Image(this.recallResult.candidates[0].card.remoteImageUrl)
                  .width('100%')
                  .height(190)
                  .objectFit(ImageFit.Cover)
              } else if (this.recallResult.candidates[0].card.visualKind === 'photo_food') {
                Image($r('app.media.sample_yakiniku'))
                  .width('100%')
                  .height(190)
                  .objectFit(ImageFit.Cover)
              } else if (this.recallResult.candidates[0].card.visualKind === 'photo_desk') {
                Image($r('app.media.sample_desk'))
                  .width('100%')
                  .height(190)
                  .objectFit(ImageFit.Cover)
              } else {
                Column({ space: 6 }) {
                  Text(this.recallResult.candidates[0].card.heroHeadline)
                    .fontSize(24)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.recallResult.candidates[0].card.heroAccentHex)
                  Text(this.recallResult.candidates[0].card.heroSubline)
                    .fontSize(12)
                    .fontColor(MemoraTheme.INK_SECONDARY)
                }
                .width('100%')
                .height(164)
                .backgroundColor(this.recallResult.candidates[0].card.heroBgHex)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
              }

              Text(`最相关 · 匹配度 ${this.recallResult.candidates[0].matchPercent}%`)
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_ON_DARK)
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor('#CC141414')
                .margin({ left: 10, top: 10 })
            }
            .width('100%')
            .clip(true)

            Column({ space: 4 }) {
              Text(this.recallResult.candidates[0].card.title)
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_PRIMARY)
                .width('100%')
              Text(this.recallResult.candidates[0].card.userNote)
                .fontSize(13)
                .fontColor(MemoraTheme.INK_SECONDARY)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
            .width('100%')
            .padding(14)
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor(MemoraTheme.BG_CANVAS)
          .border({ width: 1, color: MemoraTheme.BORDER_STRONG })
          .clip(true)
          .onClick(() => {
            const top: MemoryCard = this.recallResult!.candidates[0].card;
            const peers: string[] = this.recallResult!.candidates
              .slice(1, 5)
              .map((c: ScoredRecallCandidate) => c.card.memoryId);
            this.showRecallSheet = false;
            this.openDetail(top, null, this.recallQueryText, peers);
          })

          // #2, #3, #4... Ranked Compact Thumbnails Below
          if (this.recallResult.candidates.length > 1) {
            Column({ space: 8 }) {
              Text('其他可能相关的记忆（按相关度排序）')
                .fontSize(12.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_MUTED)
                .width('100%')

              ForEach(this.recallResult.candidates.slice(1), (cand: ScoredRecallCandidate) => {
                Row({ space: 12 }) {
                  if (cand.card.localImageUri.length > 0) {
                    Image(cand.card.localImageUri)
                      .width(50)
                      .height(50)
                      .borderRadius(10)
                      .objectFit(ImageFit.Cover)
                  } else if (cand.card.remoteImageUrl !== undefined && cand.card.remoteImageUrl.length > 0) {
                    Image(cand.card.remoteImageUrl)
                      .width(50)
                      .height(50)
                      .borderRadius(10)
                      .objectFit(ImageFit.Cover)
                  } else if (cand.card.visualKind === 'photo_food') {
                    Image($r('app.media.sample_yakiniku'))
                      .width(50)
                      .height(50)
                      .borderRadius(10)
                      .objectFit(ImageFit.Cover)
                  } else if (cand.card.visualKind === 'photo_desk') {
                    Image($r('app.media.sample_desk'))
                      .width(50)
                      .height(50)
                      .borderRadius(10)
                      .objectFit(ImageFit.Cover)
                  } else {
                    Column() {
                      Text(cand.card.title.slice(0, 2))
                        .fontSize(12)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(MemoraTheme.INK_PRIMARY)
                    }
                    .width(50)
                    .height(50)
                    .borderRadius(10)
                    .backgroundColor(MemoraTheme.BG_SUBTLE)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                  }

                  Column({ space: 3 }) {
                    Text(cand.card.title)
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(MemoraTheme.INK_PRIMARY)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(cand.card.location?.locationName ?? cand.card.userNote)
                      .fontSize(12)
                      .fontColor(MemoraTheme.INK_MUTED)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  Text(`${cand.matchPercent}%`)
                    .fontSize(11.5)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(MemoraTheme.ACCENT_MINT)
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .borderRadius(MemoraTheme.RADIUS_PILL)
                    .backgroundColor(MemoraTheme.ACCENT_MINT_SOFT)
                }
                .width('100%')
                .padding(10)
                .borderRadius(14)
                .backgroundColor(MemoraTheme.BG_CANVAS)
                .onClick(() => {
                  const peers: string[] = this.recallResult!.candidates
                    .filter((item: ScoredRecallCandidate) => item.card.memoryId !== cand.card.memoryId)
                    .slice(0, 4)
                    .map((item: ScoredRecallCandidate) => item.card.memoryId);
                  this.showRecallSheet = false;
                  this.openDetail(cand.card, null, this.recallQueryText, peers);
                })
              }, (cand: ScoredRecallCandidate) => cand.card.memoryId)
            }
            .width('100%')
          }
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8, bottom: 28 })
    }
    .backgroundColor(MemoraTheme.BG_CARD)
  }

  // ==================== ROOT SHELL ====================

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        if (this.activeBottomTab === 'home') {
          this.HomeFeedView()
        } else {
          this.SpacesHubView()
        }

        // Flagship Minimal 3-Item Bottom Navigation Bar (拾忆 | ✦ Siri Orb | 空间)
        Row() {
          Column({ space: 3 }) {
            Text('拾忆')
              .fontSize(14)
              .fontWeight(this.activeBottomTab === 'home' ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(this.activeBottomTab === 'home' ? MemoraTheme.INK_PRIMARY : MemoraTheme.INK_MUTED)
            Column()
              .width(16)
              .height(2.5)
              .borderRadius(2)
              .backgroundColor(this.activeBottomTab === 'home' ? MemoraTheme.INK_PRIMARY : Color.Transparent)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Center)
          .onClick(() => {
            if (this.activeBottomTab === 'home') {
              this.selectedSpaceFilterId = '';
              this.selectedSpaceFilterName = '';
              this.activeFilter = 'all';
              this.refreshFeed();
            } else {
              this.activeBottomTab = 'home';
            }
          })
          .bindSheet($$this.showRecallSheet, this.RankedRecallSheetContent(), {
            detents: [SheetSize.LARGE],
            preferType: SheetType.BOTTOM,
            showClose: false,
            backgroundColor: MemoraTheme.BG_CARD,
            dragBar: true,
          })

          // Center Siri-Inspired Memora Orb:
          // - Tap (< 260ms): toggle/open Capture Sheet
          // - Long-Press (>= 260ms): instant global voice SAVE vs ASK!
          Stack({ alignContent: Alignment.Center }) {
            // Subtle outer glow ring
            Column()
              .width(this.isGlobalOrbListening ? 56 : 48)
              .height(this.isGlobalOrbListening ? 56 : 48)
              .borderRadius(28)
              .backgroundColor(this.isGlobalOrbListening ? '#33FF3B5C' : '#186D28D9')
            // Core obsidian Siri orb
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
              .width(16)
              .height(2.5)
              .borderRadius(2)
              .backgroundColor(this.activeBottomTab === 'spaces' ? MemoraTheme.INK_PRIMARY : Color.Transparent)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Center)
          .onClick(() => {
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

      // 1-Tap SAVE -> ASK Safety Net Pill (appears for 5.5s after Siri Orb saves)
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

      // Floating Siri-Style Global Voice Capsule Overlay (Appears while long-pressing the Orb!)
      if (this.showGlobalVoiceOrb) {
        Column({ space: 10 }) {
          Row({ space: 10 }) {
            this.SiriVoiceWaveIndicator()
            Column({ space: 2 }) {
              Row({ space: 6 }) {
                Text(
                  this.isGlobalOrbProcessing
                    ? (this.globalOrbIntent === 'ask' ? '正在召回最相关的记忆…' : '正在理解动机并为你配图…')
                    : '正在聆听 · 松开自动判断「存」或「问」'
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
                  : '试试说：“海底捞很好吃周末想吃” 或 “杭州烧烤店叫什么？”'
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
