import { common } from '@kit.AbilityKit';
import { promptAction, router } from '@kit.ArkUI';
import { AppConfig } from '../config/AppConfig';
import {
  ContextRecommendation,
  MemoryCard,
  SpaceItem,
  VoiceParsePreview,
} from '../model/MemoraModels';
import { ByokAiService } from '../services/ai/ByokAiService';
import { AuthService, SmsSendResult } from '../services/auth/AuthService';
import { ContextEngineService } from '../services/harmony/ContextEngineService';
import {
  GpsSnapshot,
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

const VAULT_BYOK_URL = 'memora_byok_base_url';
const VAULT_BYOK_MODEL = 'memora_byok_model';
const VAULT_BYOK_KEY = 'memora_byok_api_key';

@Entry
@Component
struct Index {
  @State activeTopTab: string = 'feed'; // now | feed | shared
  @State activeFilter: string = 'all';
  @State showSearchBar: boolean = false;
  @State searchQuery: string = '';
  @State currentDistrict: string = '西湖商圈';

  @State memories: MemoryCard[] = [];
  @State spaces: SpaceItem[] = [];
  @State topRecommendation: ContextRecommendation | null = null;

  // Voice-First Quick Capture Sheet state
  @State showCaptureSheet: boolean = false;
  @State capturedTitle: string = '未选择图片（点右侧选图）';
  @State capturedFileUri: string = '';
  @State capturedSandboxPath: string = '';
  @State capturedByteSize: number = 0;
  @State capturedOcrText: string = '';
  @State captureVoiceText: string = '';
  @State voiceLiveInterim: string = '';
  @State isListeningVoice: boolean = false;
  @State wavePhase: number = 0;
  @State captureLocalOnly: boolean = false;

  // Spaces, Account (Huawei ID + SMS OTP) & BYOK Sheet state
  @State showSpaceSheet: boolean = false;
  @State isLoggedIn: boolean = false;
  @State showSmsLogin: boolean = true;
  @State smsPhoneInput: string = '+8613800138000';
  @State smsCodeInput: string = '';
  @State smsCooldown: number = 0;
  @State isSendingSms: boolean = false;
  @State isVerifyingSms: boolean = false;

  // Shared Space creation / join inputs
  @State newSpaceNameInput: string = '';
  @State joinInviteCodeInput: string = '';

  // BYOK config
  @State showByokPanel: boolean = false;
  @State byokBaseUrl: string = 'https://openrouter.ai/api/v1';
  @State byokModelName: string = '~z-ai/glm-latest:free';
  @State byokApiKeyInput: string = '';
  @State hasSavedByokKey: boolean = false;

  private lastGps: GpsSnapshot | null = null;
  private smsTimerId: number = -1;
  private waveTimerId: number = -1;
  private voicePrefixBeforeHold: string = '';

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

    if (this.isLoggedIn) {
      await this.syncPushAndLocationContext();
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
      this.spaces = cloudSpaces;
    }

    const pushToken: string = await NativeKitsService.getHarmonyPushToken();
    if (pushToken.length > 0) {
      await sync.registerPushToken(token, 'harmonyos_phone', pushToken).catch(() => {});
    }

    const gps: GpsSnapshot | null = await NativeKitsService.getCurrentGps(this.getAbilityContext());
    if (gps !== null) {
      this.lastGps = gps;
      const cloudRecs: ContextRecommendation[] = await sync
        .fetchCloudContextRecommendations(token, gps.latitude, gps.longitude, this.currentDistrict)
        .catch(() => []);
      if (cloudRecs.length > 0) {
        this.topRecommendation = cloudRecs[0];
      }
    }
  }

  private refreshFeed(): void {
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    if (!this.isLoggedIn || this.spaces.length === 0) {
      this.spaces = repo.getSpaces();
    }
    this.memories = repo.searchMemories(this.searchQuery, this.activeTopTab, this.activeFilter);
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

  private openDetail(card: MemoryCard, fromRec: ContextRecommendation | null): void {
    router.pushUrl({
      url: 'pages/MemoryDetailPage',
      params: {
        memoryId: card.memoryId,
        fromPushTitle: fromRec !== null ? fromRec.pushTitle : '',
        fromPushBody: fromRec !== null ? fromRec.pushBody : '',
      },
    });
  }

  private openCaptureModal(): void {
    this.capturedTitle = '点右侧「选图」从相册挑一张截图';
    this.capturedFileUri = '';
    this.capturedSandboxPath = '';
    this.capturedByteSize = 0;
    this.capturedOcrText = '';
    this.captureVoiceText = '';
    this.voiceLiveInterim = '';
    this.isListeningVoice = false;
    this.captureLocalOnly = false;
    this.showCaptureSheet = true;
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
      if (picked.ocrText.length > 0) {
        this.capturedTitle = picked.ocrText.split('\n')[0].slice(0, 18);
        if (ByokAiService.isLikelySensitive(picked.ocrText)) {
          this.captureLocalOnly = true;
          promptAction.showToast({ message: '检测到疑似证件/验证码，已自动切换为「仅存本机」' });
        } else {
          promptAction.showToast({ message: '选图成功，端侧离线 OCR 已完成' });
        }
      } else {
        this.capturedTitle = '相册拾起的图片';
        promptAction.showToast({ message: '已安全复制原图到本地沙箱' });
      }
    } catch (_err) {
      promptAction.showToast({ message: '选图已取消' });
    }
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
  }

  private async handleSaveCapture(): Promise<void> {
    if (this.isListeningVoice) {
      NativeKitsService.finishPressHoldVoice();
      this.isListeningVoice = false;
      this.stopWaveAnimation();
    }

    const cleanTitle: string =
      this.capturedFileUri.length > 0
        ? this.capturedTitle
        : (this.captureVoiceText.trim().length > 0 ? this.captureVoiceText.trim().slice(0, 16) : '随手拾起的记忆');

    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    const card: MemoryCard = repo.addCapturedMemory(
      cleanTitle,
      this.captureVoiceText,
      this.captureLocalOnly,
      this.capturedFileUri,
      this.capturedOcrText,
      this.lastGps?.latitude,
      this.lastGps?.longitude
    );

    const sandboxPath: string = this.capturedSandboxPath;
    const byteSize: number = this.capturedByteSize;
    this.showCaptureSheet = false;
    this.refreshFeed();

    if (card.privacy === 'local_only') {
      promptAction.showToast({ message: '已存入本机私密舱，绝不上传云端' });
      return;
    }

    const auth: AuthService = AuthService.getInstance();
    if (auth.isSignedIn() && auth.getDefaultSpaceId().length > 0) {
      promptAction.showToast({ message: '已保存，正在后台同步至 AWS…' });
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
      promptAction.showToast({ message: '已拾起并关联地点，登录后自动云端备份' });
    }
  }

  private async handleHuaweiLogin(): Promise<void> {
    const auth: AuthService = AuthService.getInstance();
    if (this.isLoggedIn) {
      await auth.signOutLocal();
      this.isLoggedIn = false;
      this.refreshFeed();
      promptAction.showToast({ message: '已退出云端登录态，本地记忆仍完整保留' });
      return;
    }

    try {
      const code: string = await NativeKitsService.requestHuaweiAuthCode(this.getAbilityContext());
      await auth.loginWithHuaweiAuthCode(code);
      this.isLoggedIn = true;
      promptAction.showToast({ message: '华为账号一键登录成功，已连通 AWS' });
      await this.syncPushAndLocationContext();
    } catch (_err) {
      this.showSmsLogin = true;
      promptAction.showToast({
        message: '华为一键登录需先配置 AGC Client ID / Secret；你可先用下方验证码直连 AWS 实测',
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
      this.showSmsLogin = false;
      this.clearSmsTimer();
      this.smsCooldown = 0;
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
      promptAction.showToast({ message: '请先登录账号再创建云端共享空间' });
      return;
    }
    try {
      const sp: SpaceItem = await SyncService.getInstance().createSpace(
        auth.getAccessToken(),
        name,
        'shared'
      );
      this.newSpaceNameInput = '';
      this.spaces = [sp, ...this.spaces];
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
      promptAction.showToast({ message: '请先登录账号再加入共享空间' });
      return;
    }
    try {
      const sp: SpaceItem = await SyncService.getInstance().joinSharedSpace(
        auth.getAccessToken(),
        code
      );
      this.joinInviteCodeInput = '';
      this.spaces = [sp, ...this.spaces];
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
    this.showByokPanel = false;
    promptAction.showToast({ message: '自带 API Key 已加密存入鸿蒙 AssetStoreKit' });
  }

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

        if (card.location !== undefined && card.location.distanceMeters !== undefined) {
          Text(`${card.location.businessDistrict.replace('商圈', '')} ${card.location.distanceMeters}m`)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .backgroundColor(MemoraTheme.BG_DARK_GLASS)
            .margin({ left: 8, top: 8 })
        }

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

        if (card.threadCount > 1) {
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
              .width(12)
              .height(12)
              .borderRadius(6)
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
    Column({ space: 14 }) {
      // Compact Selected Photo Card + Real System PhotoViewPicker Trigger
      Row({ space: 12 }) {
        if (this.capturedFileUri.length > 0) {
          Image(this.capturedFileUri)
            .width(56)
            .height(56)
            .borderRadius(12)
            .objectFit(ImageFit.Cover)
        } else {
          Image($r('app.media.app_icon'))
            .width(56)
            .height(56)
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
            Text(this.capturedFileUri.length > 0 ? '已存本机沙箱 · 离线 OCR 就绪' : '支持原图沙箱保存 + 自动识别文字')
              .fontSize(11.5)
              .fontColor(MemoraTheme.INK_SECONDARY)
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

      // Siri-style Live Voice Banner when holding button
      if (this.isListeningVoice) {
        Row({ space: 12 }) {
          this.SiriVoiceWaveIndicator()
          Column({ space: 2 }) {
            Text('正在聆听，松开结束输入…')
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(MemoraTheme.INK_PRIMARY)
            Text(this.voiceLiveInterim.length > 0 ? this.voiceLiveInterim : '直接说“带爸妈去西湖边有包间”或“提前一天预约”')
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

      // Large Hero Voice Transcription TextArea (Always Editable)
      TextArea({
        text: this.captureVoiceText,
        placeholder: '按住下方按钮说一句话，松开后文字会直接填在这里…',
      })
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(MemoraTheme.INK_PRIMARY)
        .backgroundColor(MemoraTheme.BG_CANVAS)
        .borderRadius(14)
        .padding(12)
        .height(92)
        .width('100%')
        .onChange((val: string) => {
          this.captureVoiceText = val;
        })

      // Auto-Inferred Location & Space Pills
      this.InferredChipsRow(ContextEngineService.inferFromVoiceSentence(this.captureVoiceText))

      // Local-Only Privacy Toggle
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

      // Siri-Style Press-and-Hold Pill + Done Button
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
    .backgroundColor(MemoraTheme.BG_CARD)
  }

  @Builder
  private InferredChipsRow(preview: VoiceParsePreview) {
    Row({ space: 8 }) {
      Text(preview.inferredHint)
        .fontSize(11.5)
        .fontColor(MemoraTheme.INK_SECONDARY)
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .borderRadius(MemoraTheme.RADIUS_PILL)
        .backgroundColor(MemoraTheme.BG_SUBTLE)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)

      Text(`放入《${preview.inferredSpaceName}》`)
        .fontSize(11.5)
        .fontColor(MemoraTheme.INK_SECONDARY)
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .borderRadius(MemoraTheme.RADIUS_PILL)
        .backgroundColor(MemoraTheme.BG_SUBTLE)
    }
    .width('100%')
  }

  @Builder
  private SpaceAndAccountSheet() {
    Scroll() {
      Column({ space: 14 }) {
        Text('空间、账号与自带 Key')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
          .width('100%')

        // Live AWS Account Login Card (Huawei Account Kit + SMS OTP with 60s disabled cooldown)
        Column({ space: 10 }) {
          Row() {
            Column({ space: 3 }) {
              Text(this.isLoggedIn ? '已连接 AWS Aurora DSQL & S3' : '游客本地体验中')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_PRIMARY)
              Text(this.isLoggedIn ? `线上区域：${AppConfig.AWS_REGION}` : '登录后开启云同步、共享空间与位置推送')
                .fontSize(11.5)
                .fontColor(MemoraTheme.INK_MUTED)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Button(this.isLoggedIn ? '退出登录' : '华为一键登录')
              .height(34)
              .fontSize(12)
              .fontColor(MemoraTheme.INK_ON_DARK)
              .backgroundColor(this.isLoggedIn ? MemoraTheme.INK_SECONDARY : MemoraTheme.INK_PRIMARY)
              .borderRadius(MemoraTheme.RADIUS_PILL)
              .onClick(() => {
                this.handleHuaweiLogin();
              })
          }
          .width('100%')

          if (!this.isLoggedIn) {
            Row() {
              Text(this.showSmsLogin ? '手机验证码登录（直连 AWS 线上）' : '展开手机验证码登录 ›')
                .fontSize(12)
                .fontColor(MemoraTheme.INK_SECONDARY)
                .onClick(() => {
                  this.showSmsLogin = !this.showSmsLogin;
                })
            }
            .width('100%')
          }

          if (this.showSmsLogin && !this.isLoggedIn) {
            Column({ space: 8 }) {
              Row({ space: 8 }) {
                TextInput({ placeholder: '手机号如 +8613800138000', text: this.smsPhoneInput })
                  .layoutWeight(1)
                  .height(40)
                  .fontSize(13)
                  .backgroundColor(MemoraTheme.BG_CARD)
                  .borderRadius(10)
                  .onChange((v: string) => {
                    this.smsPhoneInput = v;
                  })

                // Disabled grayed-out 60s cooldown button
                Button(
                  this.isSendingSms
                    ? '发送中…'
                    : (this.smsCooldown > 0 ? `${this.smsCooldown}s 后重发` : '发验证码')
                )
                  .height(40)
                  .fontSize(12)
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
                  .borderRadius(10)
                  .onClick(() => {
                    this.handleSendSmsOtp();
                  })
              }
              .width('100%')

              Row({ space: 8 }) {
                TextInput({ placeholder: '输入 6 位验证码', text: this.smsCodeInput })
                  .layoutWeight(1)
                  .height(40)
                  .fontSize(13)
                  .backgroundColor(MemoraTheme.BG_CARD)
                  .borderRadius(10)
                  .onChange((v: string) => {
                    this.smsCodeInput = v;
                  })
                Button(this.isVerifyingSms ? '登录中…' : '验证登录')
                  .height(40)
                  .fontSize(12)
                  .enabled(!this.isVerifyingSms)
                  .fontColor(MemoraTheme.INK_ON_DARK)
                  .backgroundColor(this.isVerifyingSms ? '#9CA3AF' : MemoraTheme.INK_PRIMARY)
                  .borderRadius(10)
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
        .padding(14)
        .borderRadius(14)
        .backgroundColor(MemoraTheme.BG_CANVAS)

        // Spaces List + Real Create / Join Shared Space
        Column({ space: 8 }) {
          ForEach(this.spaces, (sp: SpaceItem) => {
            Row() {
              Column({ space: 2 }) {
                Text(sp.name)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                Text(
                  sp.spaceType === 'shared'
                    ? `共享空间 · 邀请码 ${sp.inviteCode ?? '未生成'}（点此复制）`
                    : '个人默认空间 · 支持仅本机私密舱'
                )
                  .fontSize(11.5)
                  .fontColor(MemoraTheme.INK_MUTED)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Text(sp.spaceType === 'shared' ? '共享' : '个人')
                .fontSize(11)
                .fontColor(sp.spaceType === 'shared' ? MemoraTheme.ACCENT_MINT : MemoraTheme.INK_SECONDARY)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(sp.spaceType === 'shared' ? MemoraTheme.ACCENT_MINT_SOFT : MemoraTheme.BG_SUBTLE)
            }
            .width('100%')
            .padding(12)
            .borderRadius(12)
            .backgroundColor(MemoraTheme.BG_CANVAS)
            .onClick(async () => {
              if (sp.inviteCode !== undefined) {
                await NativeKitsService.copyToClipboard(sp.inviteCode);
                promptAction.showToast({ message: `已复制邀请码：${sp.inviteCode}` });
              }
            })
          }, (sp: SpaceItem) => sp.spaceId)

          // Create Shared Space
          Row({ space: 8 }) {
            TextInput({ placeholder: '新建共享空间名（如：家庭出游）', text: this.newSpaceNameInput })
              .layoutWeight(1)
              .height(38)
              .fontSize(12.5)
              .backgroundColor(MemoraTheme.BG_CANVAS)
              .borderRadius(10)
              .onChange((v: string) => {
                this.newSpaceNameInput = v;
              })
            Button('新建共享')
              .height(38)
              .fontSize(12)
              .fontColor(MemoraTheme.INK_ON_DARK)
              .backgroundColor(MemoraTheme.INK_PRIMARY)
              .borderRadius(10)
              .onClick(() => {
                this.handleCreateSharedSpace();
              })
          }
          .width('100%')

          // Join Shared Space via Invite Code
          Row({ space: 8 }) {
            TextInput({ placeholder: '输入 8 位共享邀请码加入', text: this.joinInviteCodeInput })
              .layoutWeight(1)
              .height(38)
              .fontSize(12.5)
              .backgroundColor(MemoraTheme.BG_CANVAS)
              .borderRadius(10)
              .onChange((v: string) => {
                this.joinInviteCodeInput = v;
              })
            Button('加入')
              .height(38)
              .fontSize(12)
              .fontColor(MemoraTheme.INK_PRIMARY)
              .backgroundColor(MemoraTheme.BG_SUBTLE)
              .borderRadius(10)
              .onClick(() => {
                this.handleJoinSharedSpace();
              })
          }
          .width('100%')
        }
        .width('100%')

        // BYOK Config Section
        Column({ space: 10 }) {
          Row() {
            Column({ space: 2 }) {
              Text('自带 API Key（端侧直连 · AssetStoreKit 加密）')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_PRIMARY)
              Text(
                this.hasSavedByokKey
                  ? `已配置密钥 · 模型 ${this.byokModelName}`
                  : `未配置密钥 · 原型免费通道 ${this.byokModelName}`
              )
                .fontSize(11.5)
                .fontColor(MemoraTheme.INK_MUTED)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Text(this.showByokPanel ? '收起' : '配置 ›')
              .fontSize(12)
              .fontColor(MemoraTheme.INK_PRIMARY)
          }
          .width('100%')
          .onClick(() => {
            this.showByokPanel = !this.showByokPanel;
          })

          if (this.showByokPanel) {
            Column({ space: 8 }) {
              TextInput({ placeholder: 'HTTPS 接口地址', text: this.byokBaseUrl })
                .height(38)
                .fontSize(12.5)
                .backgroundColor(MemoraTheme.BG_CARD)
                .borderRadius(10)
                .onChange((v: string) => {
                  this.byokBaseUrl = v;
                })
              TextInput({ placeholder: '模型 ID', text: this.byokModelName })
                .height(38)
                .fontSize(12.5)
                .backgroundColor(MemoraTheme.BG_CARD)
                .borderRadius(10)
                .onChange((v: string) => {
                  this.byokModelName = v;
                })
              TextInput({ placeholder: '输入你的 API Key（加密存本机，不回显）', text: this.byokApiKeyInput })
                .type(InputType.Password)
                .height(38)
                .fontSize(12.5)
                .backgroundColor(MemoraTheme.BG_CARD)
                .borderRadius(10)
                .onChange((v: string) => {
                  this.byokApiKeyInput = v;
                })
              Button('加密保存到本机')
                .width('100%')
                .height(40)
                .fontSize(13)
                .fontColor(MemoraTheme.INK_ON_DARK)
                .backgroundColor(MemoraTheme.INK_PRIMARY)
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .onClick(() => {
                  this.handleSaveByokConfig();
                })
            }
            .width('100%')
          }
        }
        .width('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor(MemoraTheme.BG_CANVAS)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8, bottom: 30 })
    }
    .backgroundColor(MemoraTheme.BG_CARD)
  }

  build() {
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

        Button(this.showSearchBar ? '收起' : '搜')
          .height(32)
          .fontSize(13)
          .fontColor(MemoraTheme.INK_PRIMARY)
          .backgroundColor(Color.Transparent)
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

      if (this.showSearchBar) {
        TextInput({ placeholder: '搜口语备注、店名、烤肉、爸妈、取件码…', text: this.searchQuery })
          .height(40)
          .fontSize(14)
          .backgroundColor(MemoraTheme.BG_CARD)
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .padding({ left: 16, right: 16 })
          .margin({ left: 14, right: 14, bottom: 8 })
          .onChange((val: string) => {
            this.searchQuery = val;
            this.refreshFeed();
          })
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

      // 3. Main Feed: Thin Mind-Reader Strip + 2-Column Masonry Grid
      Scroll() {
        Column({ space: 10 }) {
          if (this.topRecommendation !== null && this.searchQuery.length === 0) {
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
            Column({ space: 8 }) {
              Text('当前筛选下没有匹配的记忆')
                .fontSize(14)
                .fontColor(MemoraTheme.INK_SECONDARY)
              Button('清除筛选看全部')
                .height(34)
                .fontSize(12.5)
                .fontColor(MemoraTheme.INK_ON_DARK)
                .backgroundColor(MemoraTheme.INK_PRIMARY)
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .onClick(() => {
                  this.activeFilter = 'all';
                  this.activeTopTab = 'feed';
                  this.searchQuery = '';
                  this.refreshFeed();
                })
            }
            .width('100%')
            .padding({ top: 64 })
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

      // 4. Xiaohongshu-style Minimal 3-Button Bottom Bar
      // CRITICAL FIX: Each bindSheet is attached to its OWN distinct component node (no overwrite!)
      Row() {
        Column({ space: 2 }) {
          Text('拾忆')
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(MemoraTheme.INK_PRIMARY)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
        .onClick(() => {
          this.activeTopTab = 'feed';
          this.activeFilter = 'all';
          this.refreshFeed();
        })

        // Capture Sheet bound directly to the "+" Button
        Button('+')
          .width(52)
          .height(38)
          .fontSize(24)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.INK_ON_DARK)
          .backgroundColor(MemoraTheme.INK_PRIMARY)
          .borderRadius(12)
          .onClick(() => {
            this.openCaptureModal();
          })
          .bindSheet($$this.showCaptureSheet, this.CaptureSheetContent(), {
            detents: [SheetSize.MEDIUM, SheetSize.LARGE],
            preferType: SheetType.BOTTOM,
            showClose: false,
            backgroundColor: MemoraTheme.BG_CARD,
            dragBar: true,
          })

        // Space/Account Sheet bound directly to the "空间" Column
        Column({ space: 2 }) {
          Text('空间')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_MUTED)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
        .onClick(() => {
          this.showSpaceSheet = true;
        })
        .bindSheet($$this.showSpaceSheet, this.SpaceAndAccountSheet(), {
          detents: [SheetSize.LARGE],
          preferType: SheetType.BOTTOM,
          showClose: false,
          backgroundColor: MemoraTheme.BG_CARD,
          dragBar: true,
        })
      }
      .width('100%')
      .height(58)
      .backgroundColor(MemoraTheme.BG_CARD)
      .border({ width: { top: 0.5 }, color: MemoraTheme.BORDER_HAIRLINE })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(MemoraTheme.BG_CANVAS)
  }
}
