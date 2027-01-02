import { curves } from '@kit.ArkUI';
import { MemoryCard, MemoryPrivacyConst } from '../model/MemoraModels';
import { HapticFeedback } from '../services/harmony/HapticFeedback';
import { MemoraTheme } from '../theme/MemoraTheme';
import { MemoryCardPresentation, MemoryFormatters } from '../utils/MemoryFormatters';
import { MemoryPhotoImage } from './MemoryPhotoImage';

/**
 * Editorial 2-Column Masonry Card Component.
 * Consumes memoized MemoryCardPresentation to avoid per-frame string allocation
 * and pairs color dots with explicit prefix symbols for Deuteranopia accessibility.
 */
@Component
export struct MemoryCardView {
  @Prop card: MemoryCard;
  onCardClick: (card: MemoryCard) => void = () => {};

  private pres(): MemoryCardPresentation {
    return MemoryFormatters.resolvePresentation(this.card);
  }

  @Builder
  private NonPhotoHero() {
    Column({ space: 6 }) {
      Text(this.pres().eyebrow)
        .fontSize(MemoraTheme.FONT_CAPTION)
        .fontWeight(FontWeight.Bold)
        .letterSpacing(1.2)
        .fontColor(this.card.heroAccentHex)
        .opacity(0.85)
        .padding({ left: 8, right: 8, top: 2.5, bottom: 2.5 })
        .borderRadius(MemoraTheme.RADIUS_PILL)
        .backgroundColor('#14000000')

      Text(this.card.heroHeadline)
        .fontSize(this.pres().isProminentCodeHero ? 22 : 15.5)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.card.heroAccentHex)
        .textAlign(TextAlign.Center)
        .maxLines(2)

      Text(this.card.heroSubline)
        .fontSize(MemoraTheme.FONT_CAPTION)
        .fontColor(MemoraTheme.INK_SECONDARY)
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(this.pres().clampedHeroHeight)
    .padding({
      left: 12,
      right: 12,
      top: this.pres().locationPill.length > 0 ? 30 : 14,
      bottom: 26,
    })
    .linearGradient({
      angle: 145,
      colors: [[this.card.heroBgHex, 0.0], [MemoraTheme.BG_CARD, 1.0]],
    })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.pres().hasPhoto) {
          MemoryPhotoImage({
            card: this.card,
            imgWidth: '100%',
            imgHeight: this.pres().clampedHeroHeight,
          })
          // Subtle bottom gradient scrim so overlaid pills stay effortlessly legible
          Column()
            .width('100%')
            .height(54)
            .position({ x: 0, y: this.pres().clampedHeroHeight - 54 })
            .linearGradient({
              angle: 180,
              colors: [['#00000000', 0.0], ['#6612131A', 1.0]],
            })
        } else {
          this.NonPhotoHero()
        }

        // Corner-aligned pre-formatted overlay pills
        Column() {
          Row() {
            if (this.pres().locationPill.length > 0) {
              Text(this.pres().locationPill)
                .fontSize(MemoraTheme.FONT_CAPTION)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_ON_DARK)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(MemoraTheme.BG_DARK_GLASS)
                .backgroundBlurStyle(BlurStyle.Thin)
                .border({ width: 0.5, color: '#33FFFFFF' })
                .maxLines(1)
            }
            Blank()
          }
          .width('100%')

          Row() {
            if (this.pres().urgencyPill.length > 0) {
              Text(this.pres().urgencyPill)
                .fontSize(MemoraTheme.FONT_CAPTION)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_ON_DARK)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(MemoraTheme.CORAL_TEXT)
                .shadow({ radius: 8, color: '#44BE123C', offsetX: 0, offsetY: 3 })
            }

            Blank()

            if (this.pres().relatedCount > 0) {
              Text($r('app.string.card_related_count', this.pres().relatedCount))
                .fontSize(MemoraTheme.FONT_CAPTION)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_ON_DARK)
                .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(MemoraTheme.BG_DARK_GLASS)
                .backgroundBlurStyle(BlurStyle.Thin)
            } else if (this.pres().threadCount > 1) {
              Text($r('app.string.card_photo_count', this.pres().threadCount))
                .fontSize(MemoraTheme.FONT_CAPTION)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_ON_DARK)
                .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(MemoraTheme.BG_DARK_GLASS)
                .backgroundBlurStyle(BlurStyle.Thin)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Bottom)
        }
        .width('100%')
        .height(this.pres().clampedHeroHeight)
        .padding(8)
        .justifyContent(FlexAlign.SpaceBetween)
      }
      .width('100%')
      .clip(true)

      Column({ space: 7 }) {
        Text(this.card.title)
          .fontSize(MemoraTheme.FONT_BODY)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.INK_PRIMARY)
          .lineHeight(MemoraTheme.LINE_HEIGHT_BODY)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Row() {
          Row({ space: 4 }) {
            Column()
              .width(7)
              .height(7)
              .borderRadius(4)
              .backgroundColor(
                this.card.privacy === MemoryPrivacyConst.LOCAL_ONLY
                  ? MemoraTheme.INK_MUTED
                  : (this.card.isSharedSpace ? MemoraTheme.ACCENT_MINT : MemoraTheme.INK_PRIMARY)
              )
            Text(`${this.pres().spacePrefixSymbol} ${this.pres().spaceDisplayLabel}`)
              .fontSize(MemoraTheme.FONT_CAPTION)
              .fontColor(MemoraTheme.INK_MUTED)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          Blank()
          Text(this.card.updatedAtLabel)
            .fontSize(MemoraTheme.FONT_CAPTION)
            .fontColor(MemoraTheme.INK_MUTED)
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 11, right: 11, top: 10, bottom: 12 })
    }
    .width('100%')
    .borderRadius(MemoraTheme.RADIUS_CARD)
    .backgroundColor(MemoraTheme.BG_CARD)
    .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
    .shadow({ radius: 16, color: MemoraTheme.SHADOW_CARD, offsetX: 0, offsetY: 6 })
    .clip(true)
    .stateStyles({
      normal: {
        .scale({ x: 1, y: 1 })
        .opacity(1)
      },
      pressed: {
        .scale({ x: 0.965, y: 0.965 })
        .opacity(0.92)
      },
    })
    .animation({ curve: curves.springMotion(0.35, 0.75) })
    .onClick(() => {
      HapticFeedback.lightTap();
      this.onCardClick(this.card);
    })
  }
}
