import { IBestSkeleton, IBestSwitch, IBestTag } from '@ibestservices/ibest-ui';
import { LocationContext, SpaceItem } from '../model/MemoraModels';
import { AiCaptureDraft } from '../services/harmony/ContextEngineService';
import { HapticFeedback } from '../services/harmony/HapticFeedback';
import { MemoraTheme } from '../theme/MemoraTheme';
import { FluidPlasmaOrb } from './FluidPlasmaOrb';
import { SiriVoiceWaveIndicator } from './SiriVoiceWaveIndicator';

/**
 * Multimodal Capture Sheet (FIT_CONTENT editorial composer).
 * Generous horizontal/vertical margins, custom top grabber pill, spacious composer card,
 * inline space/privacy controls, and sleek obsidian press-and-hold voice orb bar.
 */
@Component
export struct CaptureSheetView {
  @Prop capturedTitle: string;
  @Prop capturedFileUri: string;
  @Link captureVoiceText: string;
  @Prop voiceLiveInterim: string;
  @Prop isListeningVoice: boolean;
  @Prop wavePhase: number;
  @Link captureLocalOnly: boolean;
  @Prop captureLocation: LocationContext | null;
  @Prop capturedPhotoTakenAt: string;
  @Prop capturedPhotoTakenLabel: string;
  @Prop nearbyLandmarkChoices: string[];
  @Prop isResolvingPoi: boolean;
  @Link captureSpaceId: string;
  @Prop spaces: SpaceItem[];
  @Prop aiDraft: AiCaptureDraft | null;
  @Prop isAiAnalyzing: boolean;
  @Link dismissAiGhost: boolean;

  onPickPhoto: () => void = () => {};
  onBindCurrentGps: () => void = () => {};
  onSelectLandmark: (poiName: string) => void = () => {};
  onVoiceTextChange: (val: string) => void = () => {};
  onVoicePressDown: () => void = () => {};
  onVoicePressUp: () => void = () => {};
  onSave: () => void = () => {};
  onSheetDisappear: () => void = () => {};

  aboutToDisappear(): void {
    this.onSheetDisappear();
  }

  private hasPreviewImage(): boolean {
    if (this.capturedFileUri.length > 0) {
      return true;
    }
    return this.aiDraft?.remoteCoverImageUrl !== undefined && this.aiDraft.remoteCoverImageUrl.length > 0;
  }

  private resolvePreviewImage(): string {
    if (this.capturedFileUri.length > 0) {
      return this.capturedFileUri;
    }
    return this.aiDraft?.remoteCoverImageUrl ?? '';
  }

  private resolveHeaderSubtitle(): string {
    if (this.isAiAnalyzing) {
      return '正在融合画面、位置与时间理解动机…';
    }
    if (this.capturedFileUri.length > 0) {
      return '已添加图片 · 可补充一句语音备注';
    }
    return '输入文字、添加图片或长按下方说话';
  }

  private resolveLocationChipText(): string {
    if (this.captureLocation === null) {
      return '添加位置';
    }
    if (this.isResolvingPoi) {
      return `${this.captureLocation.locationName}…`;
    }
    return this.captureLocation.locationName;
  }

  private isSpaceSelected(sp: SpaceItem): boolean {
    return (
      this.captureSpaceId === sp.spaceId ||
      (this.captureSpaceId.length === 0 && sp.spaceType !== 'shared')
    );
  }

  build() {
    Column({ space: 16 }) {
      // 1. Intentional Centered Top Grabber Pill
      Row() {
        Column()
          .width(38)
          .height(4.5)
          .borderRadius(3)
          .backgroundColor('#DCD9D2')
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
      .justifyContent(FlexAlign.Center)

      // 2. Editorial Header Row
      Row({ space: 12 }) {
        Column({ space: 4 }) {
          Text('拾起一条记忆')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(MemoraTheme.INK_PRIMARY)
          Text(this.resolveHeaderSubtitle())
            .fontSize(12)
            .fontColor(MemoraTheme.INK_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Button('保存')
          .height(36)
          .padding({ left: 20, right: 20 })
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_ON_DARK)
          .backgroundColor(MemoraTheme.BG_OBSIDIAN)
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .onClick(() => {
            HapticFeedback.lightTap();
            this.onSave();
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 3. Spacious Unified Composer Card
      Column({ space: 12 }) {
        TextArea({
          text: this.captureVoiceText,
          placeholder:
            this.aiDraft !== null
              ? `不输入将自动采用：${this.aiDraft.suggestedNote}`
              : '记下想法、停车位、取件码或餐厅推荐…',
        })
          .fontSize(15.5)
          .fontWeight(FontWeight.Normal)
          .lineHeight(22)
          .fontColor(MemoraTheme.INK_PRIMARY)
          .placeholderColor(MemoraTheme.INK_MUTED)
          .backgroundColor(Color.Transparent)
          .padding({ left: 2, right: 2, top: 2, bottom: 2 })
          .height(98)
          .width('100%')
          .onChange((val: string) => {
            this.captureVoiceText = val;
            this.onVoiceTextChange(val);
          })

        // Optional Photo Thumbnail + EXIF Time Strip
        if (this.hasPreviewImage()) {
          Row({ space: 10 }) {
            Image(this.resolvePreviewImage())
              .width(56)
              .height(56)
              .borderRadius(12)
              .objectFit(ImageFit.Cover)
              .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })

            Column({ space: 4 }) {
              Text(this.capturedTitle)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_PRIMARY)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (this.capturedPhotoTakenLabel.length > 0 || this.capturedPhotoTakenAt.length > 0) {
                IBestTag({
                  text: this.capturedPhotoTakenLabel.length > 0
                    ? this.capturedPhotoTakenLabel
                    : this.capturedPhotoTakenAt,
                  round: true,
                  tagSize: 'small',
                  color: MemoraTheme.BG_SUBTLE,
                  textColor: MemoraTheme.INK_SECONDARY,
                })
              } else {
                Text('已存沙箱 · 支持多模态看图')
                  .fontSize(MemoraTheme.FONT_CAPTION)
                  .fontColor(MemoraTheme.INK_MUTED)
              }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
        }

        Divider().color(MemoraTheme.BORDER_HAIRLINE)

        // Attachment Toolbar Row
        Row({ space: 8 }) {
          Row({ space: 5 }) {
            Text(this.capturedFileUri.length > 0 ? '换一张图' : '添加图片')
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(MemoraTheme.INK_PRIMARY)
          }
          .height(32)
          .padding({ left: 13, right: 13 })
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .backgroundColor(MemoraTheme.BG_CARD)
          .border({ width: 0.5, color: MemoraTheme.BORDER_STRONG })
          .onClick(() => {
            HapticFeedback.lightTap();
            this.onPickPhoto();
          })

          Row({ space: 6 }) {
            Column()
              .width(6)
              .height(6)
              .borderRadius(3)
              .backgroundColor(
                this.captureLocation !== null ? MemoraTheme.ACCENT_MINT : MemoraTheme.INK_MUTED
              )
            Text(this.resolveLocationChipText())
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(
                this.captureLocation !== null ? MemoraTheme.INK_PRIMARY : MemoraTheme.INK_SECONDARY
              )
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: 160 })
          }
          .height(32)
          .padding({ left: 12, right: 12 })
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .backgroundColor(
            this.captureLocation !== null ? MemoraTheme.ACCENT_MINT_SOFT : MemoraTheme.BG_CARD
          )
          .border({
            width: 0.5,
            color: this.captureLocation !== null ? '#B7EAE4' : MemoraTheme.BORDER_STRONG,
          })
          .onClick(() => {
            if (this.captureLocation === null) {
              HapticFeedback.lightTap();
              this.onBindCurrentGps();
            }
          })

          Blank()
        }
        .width('100%')

        // Nearby Landmark Chips (when multiple EXIF POIs exist)
        if (this.nearbyLandmarkChoices.length > 1) {
          Scroll() {
            Row({ space: 6 }) {
              Text('地标').fontSize(MemoraTheme.FONT_CAPTION).fontColor(MemoraTheme.INK_MUTED)
              ForEach(this.nearbyLandmarkChoices, (poiName: string) => {
                Text(poiName)
                  .fontSize(MemoraTheme.FONT_CAPTION)
                  .fontWeight(
                    this.captureLocation?.locationName === poiName ? FontWeight.Bold : FontWeight.Normal
                  )
                  .fontColor(
                    this.captureLocation?.locationName === poiName
                      ? MemoraTheme.INK_ON_DARK
                      : MemoraTheme.INK_SECONDARY
                  )
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .borderRadius(MemoraTheme.RADIUS_PILL)
                  .backgroundColor(
                    this.captureLocation?.locationName === poiName
                      ? MemoraTheme.BG_OBSIDIAN
                      : MemoraTheme.BG_CARD
                  )
                  .onClick(() => {
                    HapticFeedback.lightTap();
                    this.onSelectLandmark(poiName);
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
      .padding(16)
      .borderRadius(20)
      .backgroundColor(MemoraTheme.BG_CANVAS)
      .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })

      // 4. Conditional AI Insight Card
      if (this.isAiAnalyzing && this.aiDraft === null) {
        Column({ space: 8 }) {
          IBestSkeleton({
            rows: 2,
            animated: true,
            loading: true,
            radius: 8,
          })
        }
        .width('100%')
        .padding(14)
        .borderRadius(16)
        .backgroundColor('#F8F7FF')
        .border({ width: 0.8, color: '#E9E5FF' })
      } else if (this.aiDraft !== null && !this.dismissAiGhost) {
        Column({ space: 8 }) {
          Row({ space: 6 }) {
            IBestTag({
              text: this.aiDraft.scenarioLabel,
              round: true,
              tagSize: 'small',
              color: MemoraTheme.ACCENT_VIOLET_SOFT,
              textColor: MemoraTheme.ACCENT_VIOLET,
            })
            Blank()
            Text(this.isAiAnalyzing ? '分析中…' : this.aiDraft.sourceBadge)
              .fontSize(MemoraTheme.FONT_CAPTION)
              .fontColor(MemoraTheme.INK_MUTED)
          }
          .width('100%')

          IBestSkeleton({
            rows: 2,
            animated: true,
            loading: this.isAiAnalyzing,
            radius: 6,
          }) {
            Text(this.aiDraft.suggestedNote)
              .fontSize(12.5)
              .fontColor(MemoraTheme.INK_SECONDARY)
              .lineHeight(18)
              .width('100%')
          }

          Row({ space: 8 }) {
            if (this.captureVoiceText.trim().length === 0) {
              Button('采纳建议')
                .height(30)
                .fontSize(MemoraTheme.FONT_CAPTION)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_ON_DARK)
                .backgroundColor(MemoraTheme.BG_OBSIDIAN)
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .onClick(() => {
                  HapticFeedback.lightTap();
                  if (this.aiDraft !== null) {
                    this.captureVoiceText = this.aiDraft.suggestedNote;
                  }
                })
            }
            Button('收起')
              .height(30)
              .fontSize(MemoraTheme.FONT_CAPTION)
              .fontColor(MemoraTheme.INK_SECONDARY)
              .backgroundColor(MemoraTheme.BG_CARD)
              .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
              .borderRadius(MemoraTheme.RADIUS_PILL)
              .onClick(() => {
                this.dismissAiGhost = true;
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding(14)
        .borderRadius(16)
        .backgroundColor('#F8F7FF')
        .border({ width: 0.8, color: '#E9E5FF' })
      }

      // 5. Clean Inline Options Section (No Double Box Clutter)
      Column({ space: 12 }) {
        Column({ space: 8 }) {
          Text('归属空间')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_SECONDARY)
            .width('100%')

          Scroll() {
            Row({ space: 8 }) {
              ForEach(this.spaces, (sp: SpaceItem) => {
                Text(sp.spaceType === 'shared' ? `共享 · ${sp.name}` : sp.name)
                  .fontSize(12.5)
                  .fontWeight(this.isSpaceSelected(sp) ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(
                    this.isSpaceSelected(sp)
                      ? MemoraTheme.INK_ON_DARK
                      : MemoraTheme.INK_SECONDARY
                  )
                  .padding({ left: 14, right: 14, top: 7, bottom: 7 })
                  .borderRadius(MemoraTheme.RADIUS_PILL)
                  .backgroundColor(
                    this.isSpaceSelected(sp) ? MemoraTheme.BG_OBSIDIAN : '#F3F1ED'
                  )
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
        }
        .width('100%')

        Divider().color('#ECEAE4')

        Row() {
          Column({ space: 2 }) {
            Text('仅存本机')
              .fontSize(13.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(MemoraTheme.INK_PRIMARY)
            Text('不上传云端，不发送给外部模型')
              .fontSize(MemoraTheme.FONT_CAPTION)
              .fontColor(MemoraTheme.INK_MUTED)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          IBestSwitch({
            value: this.captureLocalOnly,
            activeColor: MemoraTheme.BG_OBSIDIAN,
            inactiveColor: MemoraTheme.BORDER_STRONG,
            switchSize: 22,
            onChange: (val: boolean | string | number) => {
              this.captureLocalOnly = val === true;
            },
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: 2, right: 2, top: 2, bottom: 2 })

      // 6. Sleek Obsidian Press-and-Hold Voice Orb Bar
      Row({ space: 10 }) {
        FluidPlasmaOrb({
          orbId: 'capture_orb',
          orbState: this.isListeningVoice ? 'save' : 'idle',
          orbSize: 44,
          showRipples: false,
          darkBackdrop: true,
        })

        if (this.isListeningVoice) {
          SiriVoiceWaveIndicator({ wavePhase: this.wavePhase, intent: 'save' })
          Text(
            this.voiceLiveInterim.length > 0 ? this.voiceLiveInterim : '松开填入备注…'
          )
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 180 })
        } else {
          Text('按住说话 · 松开即填入')
            .fontSize(14.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
        }
      }
      .width('100%')
      .height(54)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .borderRadius(MemoraTheme.RADIUS_PILL)
      .backgroundColor(this.isListeningVoice ? '#1E1B4B' : MemoraTheme.BG_OBSIDIAN)
      .shadow({ radius: 16, color: '#2612131A', offsetX: 0, offsetY: 6 })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.onVoicePressDown();
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.onVoicePressUp();
        }
      })
    }
    .width('100%')
    .padding({ left: 24, right: 24, top: 10, bottom: 34 })
    .backgroundColor(MemoraTheme.BG_CARD)
  }
}
