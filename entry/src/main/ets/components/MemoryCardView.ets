import { MemoryCard } from '../model/MemoraModels';
import { HapticFeedback } from '../services/harmony/HapticFeedback';
import { MemoraTheme } from '../theme/MemoraTheme';

/**
 * Reusable Xiaohongshu x Dewu 2-Column Masonry Card Component.
 * Uses tactile press-scale stateStyles and clean visual hierarchy.
 */
@Component
export struct MemoryCardView {
  @Prop card: MemoryCard;
  onCardClick: (card: MemoryCard) => void = () => {};

  private formatDistance(meters: number): string {
    if (meters >= 1000) {
      return `${(meters / 1000).toFixed(1)}km`;
    }
    return `${meters}m`;
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.card.localImageUri.length > 0) {
          Image(this.card.localImageUri)
            .width('100%')
            .height(this.card.heroHeight)
            .objectFit(ImageFit.Cover)
        } else if (this.card.remoteImageUrl !== undefined && this.card.remoteImageUrl.length > 0) {
          Image(this.card.remoteImageUrl)
            .width('100%')
            .height(this.card.heroHeight)
            .objectFit(ImageFit.Cover)
        } else if (this.card.visualKind === 'photo_food') {
          Image($r('app.media.sample_yakiniku'))
            .width('100%')
            .height(this.card.heroHeight)
            .objectFit(ImageFit.Cover)
        } else if (this.card.visualKind === 'photo_desk') {
          Image($r('app.media.sample_desk'))
            .width('100%')
            .height(this.card.heroHeight)
            .objectFit(ImageFit.Cover)
        } else {
          Column({ space: 4 }) {
            Text(this.card.heroHeadline)
              .fontSize(
                this.card.visualKind === 'voucher' || this.card.visualKind === 'pickup_code' ? 21 : 15
              )
              .fontWeight(FontWeight.Bold)
              .fontColor(this.card.heroAccentHex)
              .textAlign(TextAlign.Center)
              .maxLines(2)
            Text(this.card.heroSubline)
              .fontSize(11)
              .fontColor(MemoraTheme.INK_SECONDARY)
              .textAlign(TextAlign.Center)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .height(this.card.heroHeight)
          .padding({ left: 10, right: 10 })
          .backgroundColor(this.card.heroBgHex)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }

        // Top-left Landmark / Location Distance Glass Pill
        if (this.card.location !== undefined) {
          Text(
            this.card.location.distanceMeters !== undefined
              ? `${this.card.location.businessDistrict.replace('商圈', '')} ${this.formatDistance(this.card.location.distanceMeters)}`
              : this.card.location.businessDistrict.replace('商圈', '')
          )
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .backgroundColor(MemoraTheme.BG_DARK_GLASS)
            .margin({ left: 8, top: 8 })
            .maxLines(1)
        }

        // Bottom-left Urgency / Temp Badge
        if (this.card.urgencyBadge !== undefined) {
          Text(this.card.urgencyBadge)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .backgroundColor(MemoraTheme.ACCENT_CORAL)
            .position({ x: 8, y: this.card.heroHeight - 26 })
        }

        // Bottom-right Linked / Thread Count
        if (this.card.relatedMemoryIds !== undefined && this.card.relatedMemoryIds.length > 0) {
          Text(`关联${this.card.relatedMemoryIds.length}`)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .padding({ left: 7, right: 7, top: 3, bottom: 3 })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .backgroundColor(MemoraTheme.BG_DARK_GLASS)
            .position({ x: '62%', y: this.card.heroHeight - 26 })
        } else if (this.card.threadCount > 1) {
          Text(`${this.card.threadCount}张`)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .padding({ left: 7, right: 7, top: 3, bottom: 3 })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .backgroundColor(MemoraTheme.BG_DARK_GLASS)
            .position({ x: '68%', y: this.card.heroHeight - 26 })
        }
      }
      .width('100%')
      .clip(true)

      Column({ space: 6 }) {
        Text(this.card.title)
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
              .width(9)
              .height(9)
              .borderRadius(5)
              .backgroundColor(
                this.card.privacy === 'local_only'
                  ? MemoraTheme.INK_MUTED
                  : (this.card.isSharedSpace ? MemoraTheme.ACCENT_MINT : MemoraTheme.INK_PRIMARY)
              )
            Text(this.card.privacy === 'local_only' ? '仅本机' : this.card.spaceName)
              .fontSize(11)
              .fontColor(MemoraTheme.INK_MUTED)
              .maxLines(1)
          }
          Blank()
          Text(this.card.updatedAtLabel)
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
    .stateStyles({
      normal: {
        .scale({ x: 1, y: 1 })
        .opacity(1)
      },
      pressed: {
        .scale({ x: 0.97, y: 0.97 })
        .opacity(0.9)
      },
    })
    .animation({ duration: 140, curve: Curve.EaseOut })
    .onClick(() => {
      HapticFeedback.lightTap();
      this.onCardClick(this.card);
    })
  }
}
