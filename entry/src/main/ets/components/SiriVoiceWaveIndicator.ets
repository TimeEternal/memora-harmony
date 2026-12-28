/**
 * Smooth 7-bar Siri-inspired organic audio waveform indicator.
 * Shared by CaptureSheetView and VoiceOrbOverlay with dynamic intent color shifting.
 */
@Component
export struct SiriVoiceWaveIndicator {
  @Prop wavePhase: number = 0;
  @Prop intent: string = 'detecting';

  private resolveBarColor(index: number): string {
    if (this.intent === 'ask') {
      const askPalette: string[] = [
        '#0D9488', '#14B8A6', '#5EEAD4', '#38BDF8', '#2DD4BF', '#0EA5E9', '#14B8A6',
      ];
      return askPalette[index % askPalette.length];
    }
    if (this.intent === 'save') {
      const savePalette: string[] = [
        '#F43F5E', '#FB7185', '#FB923C', '#E879F9', '#A855F7', '#F43F5E', '#FB923C',
      ];
      return savePalette[index % savePalette.length];
    }
    const auroraPalette: string[] = [
      '#7C3AED', '#A855F7', '#2DD4BF', '#38BDF8', '#F43F5E', '#14B8A6', '#8B5CF6',
    ];
    return auroraPalette[index % auroraPalette.length];
  }

  private resolveBarHeight(index: number): number {
    const envelopes: number[] = [0.55, 0.78, 0.96, 1.0, 0.9, 0.74, 0.52];
    const osc: number = Math.abs(Math.sin(this.wavePhase * 1.15 + index * 0.9));
    return Math.round(7 + (19 * osc + 5) * envelopes[index]);
  }

  build() {
    Row({ space: 3.5 }) {
      ForEach([0, 1, 2, 3, 4, 5, 6], (idx: number) => {
        Column()
          .width(3.5)
          .height(this.resolveBarHeight(idx))
          .borderRadius(2)
          .backgroundColor(this.resolveBarColor(idx))
          .animation({ duration: 220, curve: Curve.EaseInOut })
      }, (idx: number) => `${idx}`)
    }
    .height(32)
    .alignItems(VerticalAlign.Center)
  }
}
