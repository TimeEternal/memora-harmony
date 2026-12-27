/**
 * Animated 5-bar Siri-style audio waveform indicator shared by CaptureSheetView and VoiceOrbOverlay.
 */
@Component
export struct SiriVoiceWaveIndicator {
  @Prop wavePhase: number = 0;

  build() {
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
}
