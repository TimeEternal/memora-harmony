import { curves } from '@kit.ArkUI';
import { HapticFeedback } from '../services/harmony/HapticFeedback';
import { MemoraTheme } from '../theme/MemoraTheme';
import { FluidPlasmaOrb } from './FluidPlasmaOrb';
import { SiriVoiceWaveIndicator } from './SiriVoiceWaveIndicator';

/**
 * 1-Tap SAVE -> ASK safety-net pill shown briefly after an optimistic orb voice save.
 * Styled with high-contrast light frosted glass so text stays sharp over any card or backdrop.
 */
@Component
export struct OrbSwitchBanner {
  @Prop savedTitle: string;
  onSwitchToAsk: () => void = () => {};

  build() {
    Row({ space: 10 }) {
      Column()
        .width(7)
        .height(7)
        .borderRadius(4)
        .backgroundColor(MemoraTheme.ACCENT_MINT)
      Text(`已存《${this.savedTitle}》`)
        .fontSize(12.5)
        .fontWeight(FontWeight.Medium)
        .fontColor(MemoraTheme.INK_PRIMARY)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text('其实是想找？去搜索 ›')
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(MemoraTheme.ACCENT_MINT)
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .borderRadius(MemoraTheme.RADIUS_PILL)
        .backgroundColor(MemoraTheme.ACCENT_MINT_SOFT)
        .onClick(() => {
          HapticFeedback.lightTap();
          this.onSwitchToAsk();
        })
    }
    .width('90%')
    .padding({ left: 14, right: 9, top: 9, bottom: 9 })
    .margin({ bottom: 92 })
    .borderRadius(MemoraTheme.RADIUS_PILL)
    .backgroundColor('#D9FFFFFF')
    .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
    .border({ width: 1, color: '#F0FFFFFF' })
    .shadow({ radius: 22, color: '#2212131A', offsetX: 0, offsetY: 10 })
    .transition(
      TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.32, 0.78) })
        .combine(TransitionEffect.translate({ y: 14 }))
    )
  }
}

/**
 * Floating Light Frosted-Glass Voice Stage powered by the native Canvas Fluid Plasma Orb.
 * Uses crisp dark ink typography and semantic tinted pills for effortless legibility.
 */
@Component
export struct GlobalVoiceOrbCapsule {
  @Prop isProcessing: boolean;
  @Prop intent: string;
  @Prop spokenText: string;
  @Prop wavePhase: number;

  private resolveOrbState(): string {
    if (this.isProcessing) {
      return 'thinking';
    }
    if (this.intent === 'save') {
      return 'save';
    }
    return 'ask';
  }

  private resolveHeadline(): string {
    if (this.isProcessing) {
      return this.intent === 'ask' ? '正在语义召回记忆…' : '正在理解动机并配图…';
    }
    return '正在聆听 · 松开自动判断';
  }

  private resolveBadgeText(): string {
    if (this.isProcessing) {
      return '思考中';
    }
    if (this.intent === 'save') {
      return '存记忆';
    }
    return '问记忆';
  }

  private resolveBadgeBg(): string {
    if (this.isProcessing) {
      return MemoraTheme.ACCENT_VIOLET_SOFT;
    }
    if (this.intent === 'save') {
      return MemoraTheme.ACCENT_CORAL_SOFT;
    }
    return MemoraTheme.ACCENT_MINT_SOFT;
  }

  private resolveBadgeColor(): string {
    if (this.isProcessing) {
      return MemoraTheme.ACCENT_VIOLET;
    }
    if (this.intent === 'save') {
      return '#E11D48';
    }
    return MemoraTheme.ACCENT_MINT;
  }

  build() {
    Row({ space: 12 }) {
      FluidPlasmaOrb({
        orbId: 'capsule_orb',
        orbState: this.resolveOrbState(),
        orbSize: 68,
        showRipples: false,
        darkBackdrop: false,
      })

      Column({ space: 5 }) {
        Row({ space: 6 }) {
          Text(this.resolveHeadline())
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(MemoraTheme.INK_PRIMARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          Text(this.resolveBadgeText())
            .fontSize(10.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.resolveBadgeColor())
            .padding({ left: 8, right: 8, top: 2.5, bottom: 2.5 })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .backgroundColor(this.resolveBadgeBg())
        }
        .width('100%')

        Text(
          this.spokenText.length > 0
            ? this.spokenText
            : '试试说：“明天去吃海底捞” 或 “烧烤店叫什么？”'
        )
          .fontSize(12.5)
          .fontColor('#4E525E')
          .lineHeight(17.5)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        SiriVoiceWaveIndicator({
          wavePhase: this.wavePhase,
          intent: this.isProcessing ? 'detecting' : this.intent,
        })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('92%')
    .padding({ left: 8, right: 16, top: 10, bottom: 10 })
    .margin({ bottom: 92 })
    .borderRadius(28)
    .backgroundColor('#CCFFFFFF')
    .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
    .border({ width: 1, color: '#F0FFFFFF' })
    .shadow({ radius: 28, color: '#2212131A', offsetX: 0, offsetY: 12 })
    .transition(
      TransitionEffect.OPACITY.animation({ curve: curves.springMotion(0.32, 0.76) })
        .combine(TransitionEffect.translate({ y: 20 }))
        .combine(TransitionEffect.scale({ x: 0.94, y: 0.94 }))
    )
  }
}
