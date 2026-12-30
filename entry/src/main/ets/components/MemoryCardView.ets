import { curves } from '@kit.ArkUI';
import { MemoryCard } from '../model/MemoraModels';
import { HapticFeedback } from '../services/harmony/HapticFeedback';
import { MemoraTheme } from '../theme/MemoraTheme';
import { MemoryFormatters } from '../utils/MemoryFormatters';
import { MemoryPhotoImage } from './MemoryPhotoImage';

/**
 * Editorial 2-Column Masonry Card Component.
 * Warm gallery framing with soft ambient elevation, frosted glass badges,
 * bottom gradient scrims on photos, and tactile spring press physics.
 */
@Component
export struct MemoryCardView {
  @Prop card: MemoryCard;
  onCardClick: (card: MemoryCard) => void = () => {};

  private resolveEyebrowLabel(): string {
    if (this.card.privacy === 'local_only') {
      return 'PRIVATE';
    }
    if (this.card.visualKind === 'voucher') {
      return 'VOUCHER';
    }
    if (this.card.visualKind === 'pickup_code') {
      return 'PICKUP';
    }
    if (this.card.visualKind === 'notice_stack') {
      return 'UPDATE';
    }
    return this.card.category.toUpperCase();
  }

  @Builder
  private NonPhotoHero() {
    Column({ space: 6 }) {
      Text(this.resolveEyebrowLabel())
        .fontSize(MemoraTheme.FONT_CAPTION)
        .fontWeight(FontWeight.Bold)
        .letterSpacing(1.2)
        .fontColor(this.card.heroAccentHex)
        .opacity(0.85)
        .padding({ left: 8, right: 8, top: 2.5, bottom: 2.5 })
        .borderRadius(MemoraTheme.RADIUS_PILL)
        .backgroundColor('#14000000')

      Text(this.card.heroHeadline)
        .fontSize(
          this.card.visualKind === 'voucher' || this.card.visualKind === 'pickup_code' ? 22 : 15.5
        )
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
    .height(this.card.heroHeight)
    .padding({
      left: 12,
      right: 12,
      top: this.card.location !== undefined ? 30 : 14,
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
        if (MemoryFormatters.hasCardPhoto(this.card)) {
          MemoryPhotoImage({
            card: this.card,
            imgWidth: '100%',
            imgHeight: this.card.heroHeight,
          })
          // Subtle bottom gradient scrim so overlaid pills stay effortlessly legible
          Column()
            .width('100%')
            .height(54)
            .position({ x: 0, y: this.card.heroHeight - 54 })
            .linearGradient({
              angle: 180,
              colors: [['#00000000', 0.0], ['#6612131A', 1.0]],
            })
        } else {
          this.NonPhotoHero()
        }

        // Corner-aligned overlay pills (prevents overlap on any screen width)
        Column() {
          Row() {
            if (this.card.location !== undefined) {
              Text(
                this.card.location.distanceMeters !== undefined
                  ? `${this.card.location.businessDistrict.replace('商圈', '')} ${MemoryFormatters.formatDistance(this.card.location.distanceMeters)}`
                  : this.card.location.businessDistrict.replace('商圈', '')
              )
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
            if (this.card.urgencyBadge !== undefined) {
              Text(this.card.urgencyBadge)
                .fontSize(MemoraTheme.FONT_CAPTION)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_ON_DARK)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(MemoraTheme.CORAL_TEXT)
                .shadow({ radius: 8, color: '#44BE123C', offsetX: 0, offsetY: 3 })
            }

            Blank()

            if (this.card.relatedMemoryIds !== undefined && this.card.relatedMemoryIds.length > 0) {
              Text($r('app.string.card_related_count', this.card.relatedMemoryIds.length))
                .fontSize(MemoraTheme.FONT_CAPTION)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_ON_DARK)
                .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(MemoraTheme.BG_DARK_GLASS)
                .backgroundBlurStyle(BlurStyle.Thin)
            } else if (this.card.threadCount > 1) {
              Text($r('app.string.card_photo_count', this.card.threadCount))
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
        .height(this.card.heroHeight)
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
          Row({ space: 5 }) {
            Column()
              .width(8)
              .height(8)
              .borderRadius(4)
              .backgroundColor(
                this.card.privacy === 'local_only'
                  ? MemoraTheme.INK_MUTED
                  : (this.card.isSharedSpace ? MemoraTheme.ACCENT_MINT : MemoraTheme.INK_PRIMARY)
              )
            Text(this.card.privacy === 'local_only' ? $r('app.string.card_local_only') : this.card.spaceName)
              .fontSize(MemoraTheme.FONT_CAPTION)
              .fontColor(MemoraTheme.INK_MUTED)
              .maxLines(1)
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
