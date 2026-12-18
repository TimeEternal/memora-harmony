import { promptAction, router } from '@kit.ArkUI';
import {
  ContextRecommendation,
  MemoryCard,
  SpaceItem,
  VoiceParsePreview,
} from '../model/MemoraModels';
import { ContextEngineService } from '../services/harmony/ContextEngineService';
import { LocalMemoryRepository } from '../services/storage/LocalMemoryRepository';
import { MemoraTheme } from '../theme/MemoraTheme';

interface FilterPillItem {
  key: string;
  label: string;
}

interface CapturePreset {
  title: string;
  defaultVoice: string;
}

const FILTER_PILLS: FilterPillItem[] = [
  { key: 'all', label: '全部' },
  { key: 'nearby', label: '附近' },
  { key: 'booking', label: '待预约' },
  { key: 'dining', label: '探店' },
  { key: 'pickup', label: '取件' },
  { key: 'private', label: '私密' },
];

const CAPTURE_PRESETS: CapturePreset[] = [
  {
    title: '山屿手打拉面',
    defaultVoice: '下次来万象城逛街顺便吃这家，朋友说豚骨汤很浓',
  },
  {
    title: '温泉双人平日券',
    defaultVoice: '元旦前要提前一天预约，不然过期作废',
  },
  {
    title: '业主群改期通知',
    defaultVoice: '物业刚发的改期通知，覆盖掉之前周五那个',
  },
];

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

  // Voice-First Quick Capture Sheet state (Matches Center Screen of Showcase)
  @State showCaptureSheet: boolean = false;
  @State capturePresetIndex: number = 0;
  @State captureVoiceText: string = '';
  @State isListeningVoice: boolean = false;
  @State captureLocalOnly: boolean = false;

  // Spaces & Account / BYOK Sheet state
  @State showSpaceSheet: boolean = false;
  @State byokModelName: string = '~z-ai/glm-latest:free';
  @State isLoggedIn: boolean = false;

  aboutToAppear(): void {
    this.refreshFeed();
  }

  onPageShow(): void {
    this.refreshFeed();
  }

  private refreshFeed(): void {
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    this.spaces = repo.getSpaces();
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
    this.capturePresetIndex = 0;
    this.captureVoiceText = CAPTURE_PRESETS[0].defaultVoice;
    this.isListeningVoice = false;
    this.captureLocalOnly = false;
    this.showCaptureSheet = true;
  }

  private handleVoiceButtonClick(): void {
    this.isListeningVoice = !this.isListeningVoice;
    if (this.isListeningVoice) {
      this.captureVoiceText = CAPTURE_PRESETS[this.capturePresetIndex].defaultVoice;
      promptAction.showToast({ message: '已模拟端侧语音转文字（接入 Core Speech Kit 后实时听写）' });
      this.isListeningVoice = false;
    }
  }

  private handleSaveCapture(): void {
    const preset: CapturePreset = CAPTURE_PRESETS[this.capturePresetIndex];
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    repo.addCapturedMemory(preset.title, this.captureVoiceText, this.captureLocalOnly);
    this.showCaptureSheet = false;
    this.refreshFeed();
    promptAction.showToast({
      message: this.captureLocalOnly ? '已安全存入本机私密舱' : '已拾起并自动关联地点与空间',
    });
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
      // Visual Hero Area (Photo / Voucher / Stacked Notice)
      Stack({ alignContent: Alignment.TopStart }) {
        Column({ space: 4 }) {
          Text(card.heroHeadline)
            .fontSize(card.visualKind === 'voucher' || card.visualKind === 'pickup_code' ? 22 : 15)
            .fontWeight(FontWeight.Bold)
            .fontColor(card.visualKind === 'photo_food' ? MemoraTheme.INK_ON_DARK : card.heroAccentHex)
            .textAlign(TextAlign.Center)
            .maxLines(2)
          Text(card.heroSubline)
            .fontSize(11)
            .fontColor(card.visualKind === 'photo_food' ? '#E5E7EB' : MemoraTheme.INK_SECONDARY)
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

        // Top-left frosted location pill (like Xiaohongshu photo badge)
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

        // Bottom-left coral urgency badge (e.g. "剩2天预约")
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

        // Bottom-right thread count badge ("2张")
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

      // Crisp 2-line title + minimal bottom metadata row (Xiaohongshu x Dewu density)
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
          Row({ space: 4 }) {
            Circle({ width: 14, height: 14 })
              .fill(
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
  private CaptureSheetContent() {
    Column({ space: 16 }) {
      // Quick sample switcher (simulates selecting a screenshot from PhotoViewPicker)
      Row({ space: 8 }) {
        ForEach(CAPTURE_PRESETS, (item: CapturePreset, index: number) => {
          Button(item.title)
            .layoutWeight(1)
            .height(30)
            .fontSize(11)
            .fontColor(this.capturePresetIndex === index ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_SECONDARY)
            .backgroundColor(this.capturePresetIndex === index ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_SUBTLE)
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .onClick(() => {
              this.capturePresetIndex = index;
              this.captureVoiceText = item.defaultVoice;
            })
        })
      }
      .width('100%')

      // Compact Selected Image Preview Card
      Row({ space: 12 }) {
        Column() {
          Text('图')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(MemoraTheme.INK_ON_DARK)
        }
        .width(52)
        .height(52)
        .borderRadius(12)
        .backgroundColor('#2B1F1B')
        .justifyContent(FlexAlign.Center)

        Column({ space: 4 }) {
          Text(CAPTURE_PRESETS[this.capturePresetIndex].title)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(MemoraTheme.INK_PRIMARY)
          Row({ space: 5 }) {
            Circle({ width: 7, height: 7 }).fill(MemoraTheme.ACCENT_MINT)
            Text('已存本地')
              .fontSize(12)
              .fontColor(MemoraTheme.INK_SECONDARY)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .padding(12)
      .borderRadius(14)
      .backgroundColor(MemoraTheme.BG_CANVAS)

      // Large Hero Voice Transcription Text (Matches Center Screen of Showcase)
      TextArea({
        text: this.captureVoiceText,
        placeholder: '按住下方按钮说一句话，例如“下次来万象城顺便吃这家”…',
      })
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(MemoraTheme.INK_PRIMARY)
        .backgroundColor(Color.Transparent)
        .height(84)
        .width('100%')
        .onChange((val: string) => {
          this.captureVoiceText = val;
        })

      // Auto-Inferred Location & Space Pills (Zero Manual Forms)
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

      // Bottom Carbon-Black Voice Pill + Done Button
      Row({ space: 10 }) {
        Button(this.isListeningVoice ? '正在听写…' : '按住说一句')
          .layoutWeight(1)
          .height(48)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.INK_ON_DARK)
          .backgroundColor(MemoraTheme.INK_PRIMARY)
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .onClick(() => {
            this.handleVoiceButtonClick();
          })

        Button('完成')
          .width(82)
          .height(48)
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
    .padding({ left: 20, right: 20, top: 8, bottom: 24 })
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
    Column({ space: 14 }) {
      Text('空间、账号与自带 Key 设置')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(MemoraTheme.INK_PRIMARY)
        .width('100%')

      // Huawei Account Kit / OTP Login Banner (Non-blocking)
      Row() {
        Column({ space: 3 }) {
          Text(this.isLoggedIn ? '已登录华为账号 · AWS 同步中' : '游客本地体验中')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(MemoraTheme.INK_PRIMARY)
          Text(this.isLoggedIn ? '非私密图已加密同步，支持共享空间' : '开启云备份或共享空间时再一键登录')
            .fontSize(12)
            .fontColor(MemoraTheme.INK_MUTED)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Button(this.isLoggedIn ? '已同步' : '华为一键登录')
          .height(34)
          .fontSize(12)
          .fontColor(MemoraTheme.INK_ON_DARK)
          .backgroundColor(this.isLoggedIn ? MemoraTheme.ACCENT_MINT : MemoraTheme.INK_PRIMARY)
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .onClick(() => {
            this.isLoggedIn = !this.isLoggedIn;
            promptAction.showToast({
              message: this.isLoggedIn ? '已切换至已登录云同步态（对接 Account Kit）' : '已切回本地匿名态',
            });
          })
      }
      .width('100%')
      .padding(14)
      .borderRadius(14)
      .backgroundColor(MemoraTheme.BG_CANVAS)

      // Spaces List (Personal + Shared)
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
                  ? `共享空间 · ${sp.memberCount} 人 · 邀请码 ${sp.inviteCode ?? ''}`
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
        }, (sp: SpaceItem) => sp.spaceId)
      }
      .width('100%')

      // BYOK / Free OpenRouter Status Row
      Row() {
        Column({ space: 2 }) {
          Text('AI 增强模型（BYOK / 原型免费通道）')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_PRIMARY)
          Text(`当前：${this.byokModelName}（敏感图永不外发）`)
            .fontSize(11.5)
            .fontColor(MemoraTheme.INK_MUTED)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text('配置 ›')
          .fontSize(12)
          .fontColor(MemoraTheme.INK_PRIMARY)
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor(MemoraTheme.BG_CANVAS)
      .onClick(() => {
        promptAction.showToast({ message: '支持在 AssetStoreKit 中安全填入自带 OpenRouter / OpenAI Key' });
      })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 26 })
    .backgroundColor(MemoraTheme.BG_CARD)
  }

  build() {
    Column() {
      // 1. Minimal Top Bar: 此刻 | 拾忆 | 共享 + Search Toggle (Matches Left Screen of Showcase)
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

      // Expandable Clean Search Input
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

      // 3. Main Scrollable Feed: Thin Mind-Reader Location Strip + 2-Column Masonry Grid
      Scroll() {
        Column({ space: 10 }) {
          // Ultra-thin Proactive "Mind-Reader" Location Banner
          if (this.topRecommendation !== null && this.searchQuery.length === 0) {
            Row({ space: 8 }) {
              Circle({ width: 7, height: 7 }).fill(MemoraTheme.ACCENT_MINT)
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

          // 2-Column Xiaohongshu x Dewu Masonry Grid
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
              // Left Masonry Column
              Column({ space: MemoraTheme.GRID_GAP }) {
                ForEach(this.getLeftColumnMemories(), (card: MemoryCard) => {
                  this.MasonryCard(card)
                }, (card: MemoryCard) => `${card.memoryId}_${card.syncVersion}`)
              }
              .layoutWeight(1)

              // Right Masonry Column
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

      // 4. Xiaohongshu-style Minimal 3-Button Bottom Bar: 拾忆 | [ + ] | 空间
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

        // Centered Carbon-Black Rounded Square "+" Capture Button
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
      }
      .width('100%')
      .height(58)
      .backgroundColor(MemoraTheme.BG_CARD)
      .border({ width: { top: 0.5 }, color: MemoraTheme.BORDER_HAIRLINE })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(MemoraTheme.BG_CANVAS)
    .bindSheet($$this.showCaptureSheet, this.CaptureSheetContent(), {
      detents: [SheetSize.MEDIUM, SheetSize.LARGE],
      backgroundColor: MemoraTheme.BG_CARD,
      dragBar: true,
    })
    .bindSheet($$this.showSpaceSheet, this.SpaceAndAccountSheet(), {
      detents: [SheetSize.MEDIUM],
      backgroundColor: MemoraTheme.BG_CARD,
      dragBar: true,
    })
  }
}
