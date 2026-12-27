import { LocationContext, SpaceItem } from '../model/MemoraModels';
import { AiCaptureDraft } from '../services/harmony/ContextEngineService';
import { HapticFeedback } from '../services/harmony/HapticFeedback';
import { MemoraTheme } from '../theme/MemoraTheme';
import { SiriVoiceWaveIndicator } from './SiriVoiceWaveIndicator';

/**
 * Multimodal Capture Sheet (Photo Picker + EXIF Landmark/Time + AI Ghost Draft + Press-and-Hold Voice).
 * Extracted from Index.ets for clean separation of concerns and predictable sheet lifecycle cleanup.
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

  build() {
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
              this.onPickPhoto();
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
                    ? MemoraTheme.ACCENT_VIOLET
                    : (this.captureLocation.source === 'photo_exif' ? MemoraTheme.ACCENT_MINT : MemoraTheme.ACCENT_BLUE)
                )
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(
                  this.captureLocation.isLandmark
                    ? MemoraTheme.ACCENT_VIOLET_SOFT
                    : (this.captureLocation.source === 'photo_exif'
                        ? MemoraTheme.ACCENT_MINT_SOFT
                        : MemoraTheme.ACCENT_BLUE_SOFT)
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
                  this.onBindCurrentGps();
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
                    .fontColor(
                      this.captureLocation?.locationName === poiName
                        ? MemoraTheme.INK_ON_DARK
                        : MemoraTheme.INK_SECONDARY
                    )
                    .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                    .borderRadius(MemoraTheme.RADIUS_PILL)
                    .backgroundColor(
                      this.captureLocation?.locationName === poiName ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_CARD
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
                .fontColor(MemoraTheme.ACCENT_VIOLET)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(MemoraTheme.ACCENT_VIOLET_SOFT)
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
            SiriVoiceWaveIndicator({ wavePhase: this.wavePhase })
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
            this.onVoiceTextChange(val);
          })

        // 6. Space Selector Pills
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
              SiriVoiceWaveIndicator({ wavePhase: this.wavePhase })
              Text('松开结束').fontSize(15).fontWeight(FontWeight.Bold).fontColor(MemoraTheme.INK_ON_DARK)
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
              this.onSave();
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8, bottom: 26 })
    }
    .backgroundColor(MemoraTheme.BG_CARD)
  }
}
