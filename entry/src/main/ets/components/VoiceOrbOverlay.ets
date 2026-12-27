import { HapticFeedback } from '../services/harmony/HapticFeedback';
import { MemoraTheme } from '../theme/MemoraTheme';
import { SiriVoiceWaveIndicator } from './SiriVoiceWaveIndicator';

/**
 * 1-Tap SAVE -> ASK safety-net pill shown briefly after an optimistic orb voice save.
 */
@Component
export struct OrbSwitchBanner {
  @Prop savedTitle: string;
  onSwitchToAsk: () => void = () => {};

  build() {
    Row({ space: 10 }) {
      Text(`已存《${this.savedTitle}》`)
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
          this.onSwitchToAsk();
        })
    }
    .width('92%')
    .padding({ left: 16, right: 16, top: 11, bottom: 11 })
    .margin({ bottom: 72 })
    .borderRadius(MemoraTheme.RADIUS_PILL)
    .backgroundColor('#E616171E')
  }
}

/**
 * Floating Siri-inspired global voice listening/processing capsule overlay.
 */
@Component
export struct GlobalVoiceOrbCapsule {
  @Prop isProcessing: boolean;
  @Prop intent: string;
  @Prop spokenText: string;
  @Prop wavePhase: number;

  build() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        SiriVoiceWaveIndicator({ wavePhase: this.wavePhase })
        Column({ space: 2 }) {
          Row({ space: 6 }) {
            Text(
              this.isProcessing
                ? (this.intent === 'ask' ? 'AI 正在语义召回记忆…' : 'AI 正在理解动机并配图…')
                : '正在聆听 · 松开由 AI 判断「存」或「问」'
            )
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(MemoraTheme.INK_ON_DARK)

            if (this.intent === 'ask') {
              Text('问记忆')
                .fontSize(10.5)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_PRIMARY)
                .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor('#5EEAD4')
            } else if (this.intent === 'save') {
              Text('存记忆')
                .fontSize(10.5)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_ON_DARK)
                .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(MemoraTheme.ACCENT_CORAL)
            }
          }
          Text(
            this.spokenText.length > 0
              ? this.spokenText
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
