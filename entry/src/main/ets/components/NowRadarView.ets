import { IBestEmpty } from '@ibestservices/ibest-ui';
import { MemoryCard } from '../model/MemoraModels';
import { HapticFeedback } from '../services/harmony/HapticFeedback';
import { MemoraTheme } from '../theme/MemoraTheme';
import { MemoryFormatters } from '../utils/MemoryFormatters';
import { MemoryPhotoImage } from './MemoryPhotoImage';

/**
 * Tab 0: 「此刻」— Proactive Context Radar View ("用户肚子里的蛔虫").
 * Distinct from the 2-column masonry library: surfaces immediately actionable
 * temporary cards (parking/pickup), approaching deadlines, and distance-sorted nearby spots.
 */
@Component
export struct NowRadarView {
  @Prop currentDistrict: string;
  @Prop currentGpsLabel: string;
  @Link urgentMemories: MemoryCard[];
  @Link nearbyMemories: MemoryCard[];

  onOpenDetail: (card: MemoryCard) => void = () => {};
  onQuickAction: (card: MemoryCard, action: string) => void = () => {};
  onRefreshLocation: () => void = () => {};

  private getTimeGreeting(): Resource {
    const h: number = new Date().getHours();
    if (h < 11) {
      return $r('app.string.now_morning');
    }
    if (h < 14) {
      return $r('app.string.now_noon');
    }
    if (h < 18) {
      return $r('app.string.now_afternoon');
    }
    return $r('app.string.now_evening');
  }

  @Builder
  private CardThumbnail(card: MemoryCard) {
    if (MemoryFormatters.hasCardPhoto(card)) {
      MemoryPhotoImage({
        card,
        imgWidth: 56,
        imgHeight: 56,
        imgRadius: 12,
      })
    } else {
      Column({ space: 2 }) {
        Text(MemoryFormatters.getCardBadgeTitle(card))
          .fontSize(13.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(card.heroAccentHex)
          .maxLines(1)
        if (MemoryFormatters.getCardBadgeSub(card).length > 0) {
          Text(MemoryFormatters.getCardBadgeSub(card))
            .fontSize(MemoraTheme.FONT_CAPTION)
            .fontWeight(FontWeight.Medium)
            .fontColor(card.heroAccentHex)
            .opacity(0.85)
            .maxLines(1)
        }
      }
      .width(56)
      .height(56)
      .borderRadius(12)
      .backgroundColor(card.heroBgHex)
      .border({ width: 0.5, color: '#14000000' })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
  }

  private cardContext(card: MemoryCard, isUrgent: boolean): string {
    const place = card.location?.locationName || card.userNote;
    if (!isUrgent || card.location?.distanceMeters === undefined) {
      return place;
    }
    const distance = MemoryFormatters.formatDistance(card.location.distanceMeters, '');
    return place.length > 0 ? `${distance} · ${place}` : distance;
  }

  @Builder
  private ActionableCardRow(card: MemoryCard, accentTag: ResourceStr, isUrgent: boolean) {
    Row({ space: 12 }) {
      this.CardThumbnail(card)

      Column({ space: 4 }) {
        Row({ space: 6 }) {
          Text(accentTag)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(isUrgent ? MemoraTheme.CORAL_TEXT : MemoraTheme.MINT_TEXT)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .backgroundColor(isUrgent ? MemoraTheme.ACCENT_CORAL_SOFT : MemoraTheme.ACCENT_MINT_SOFT)

          if (card.motivationTag !== undefined && card.motivationTag.length > 0) {
            Text(card.motivationTag)
              .layoutWeight(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontSize(12)
              .fontColor(MemoraTheme.INK_MUTED)
              .maxLines(1)
          }
        }

        Text(card.title)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Text(this.cardContext(card, isUrgent))
          .fontSize(12)
          .fontColor(MemoraTheme.INK_SECONDARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Button(card.primaryActionLabel)
        .height(MemoraTheme.ACTION_HEIGHT)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(MemoraTheme.INK_ON_DARK)
        .backgroundColor(MemoraTheme.INK_PRIMARY)
        .borderRadius(MemoraTheme.RADIUS_PILL)
        .onClick(() => {
          HapticFeedback.lightTap();
          this.onQuickAction(card, card.primaryActionLabel);
        })
    }
    .width('100%')
    .padding(12)
    .borderRadius(MemoraTheme.RADIUS_CARD)
    .backgroundColor(MemoraTheme.BG_CARD)
    .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
    .shadow({ radius: 14, color: MemoraTheme.SHADOW_CARD, offsetX: 0, offsetY: 5 })
    .stateStyles({
      normal: {
        .scale({ x: 1, y: 1 })
      },
      pressed: {
        .scale({ x: 0.98, y: 0.98 })
      },
    })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .onClick(() => {
      HapticFeedback.lightTap();
      this.onOpenDetail(card);
    })
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        // 1. Live Context Radar Hero Card (Carbon Obsidian Theme — immediately distinct from 拾忆!)
        Column({ space: 12 }) {
          Row({ space: 8 }) {
            Column()
              .width(8)
              .height(8)
              .borderRadius(4)
              .backgroundColor(MemoraTheme.ACCENT_MINT)
            Text($r('app.string.now_district', this.currentDistrict))
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(MemoraTheme.INK_ON_DARK)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text($r('app.string.now_refresh'))
              .height(MemoraTheme.ACTION_HEIGHT)
              .fontSize(12)
              .fontColor(MemoraTheme.INK_MUTED_ON_DARK)
              .onClick(() => {
                HapticFeedback.lightTap();
                this.onRefreshLocation();
              })
          }
          .width('100%')

          Text(this.getTimeGreeting())
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .width('100%')

          Row({ space: 10 }) {
            Column({ space: 2 }) {
              Text(`${this.urgentMemories.length}`)
                .fontSize(19)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.CORAL_ON_DARK)
              Text($r('app.string.now_todos'))
                .fontSize(12)
                .fontColor(MemoraTheme.INK_MUTED_ON_DARK)
            }
            .layoutWeight(1)
            .padding({ top: 8, bottom: 8 })
            .borderRadius(12)
            .backgroundColor(MemoraTheme.BG_STAT_ON_DARK)

            Column({ space: 2 }) {
              Text(`${this.nearbyMemories.length}`)
                .fontSize(19)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.MINT_ON_DARK)
              Text($r('app.string.now_nearby'))
                .fontSize(12)
                .fontColor(MemoraTheme.INK_MUTED_ON_DARK)
            }
            .layoutWeight(1)
            .padding({ top: 8, bottom: 8 })
            .borderRadius(12)
            .backgroundColor(MemoraTheme.BG_STAT_ON_DARK)
          }
          .width('100%')
        }
        .width('100%')
        .padding(18)
        .borderRadius(22)
        .linearGradient({
          angle: 135,
          colors: [[MemoraTheme.RADAR_START, 0.0], [MemoraTheme.RADAR_MIDDLE, 0.56], [MemoraTheme.RADAR_END, 1.0]],
        })
        .border({ width: 0.8, color: MemoraTheme.BORDER_ON_DARK })
        .shadow({ radius: 26, color: MemoraTheme.SHADOW_RADAR, offsetX: 0, offsetY: 12 })

        // 2. Section A: Immediate Action (Temporary Parking / Pickup / Deadlines)
        if (this.urgentMemories.length > 0) {
          Column({ space: 10 }) {
            Row() {
              Text($r('app.string.now_urgent_title'))
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_PRIMARY)
              Blank()
              Text($r('app.string.now_count', this.urgentMemories.length))
                .fontSize(12)
                .fontColor(MemoraTheme.INK_MUTED)
            }
            .width('100%')

            ForEach(this.urgentMemories, (card: MemoryCard) => {
              this.ActionableCardRow(
                card,
                card.urgencyBadge ?? (card.lifecycle === 'temp' ? $r('app.string.now_temp') : $r('app.string.now_pending')),
                true
              )
            }, (card: MemoryCard) => `now_urg_${card.memoryId}_${card.syncVersion}_${card.location?.distanceMeters}`)
          }
          .width('100%')
        }

        // 3. Section B: Nearby Memories Sorted by Distance
        Column({ space: 10 }) {
          Row() {
            Text($r('app.string.now_nearby_title'))
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(MemoraTheme.INK_PRIMARY)
            Blank()
            Text(this.currentGpsLabel)
              .fontSize(12)
              .fontColor(MemoraTheme.INK_MUTED)
              .maxLines(1)
              .constraintSize({ maxWidth: 150 })
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')

          if (this.nearbyMemories.length === 0) {
            Column() {
              IBestEmpty({
                description: this.urgentMemories.length > 0 ? $r('app.string.now_other_empty') :
                  $r('app.string.now_empty'),
                descriptionColor: MemoraTheme.INK_MUTED,
                imageSize: 96,
              })
            }
            .width('100%')
            .padding({ top: 12, bottom: 16 })
            .borderRadius(MemoraTheme.RADIUS_CARD)
            .backgroundColor(MemoraTheme.BG_CARD)
            .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
          } else {
            ForEach(this.nearbyMemories, (card: MemoryCard) => {
              this.ActionableCardRow(
                card,
                MemoryFormatters.formatDistance(card.location?.distanceMeters, this.getUIContext().getHostContext()!.resourceManager.getStringSync($r('app.string.now_geofence').id)),
                false
              )
            }, (card: MemoryCard) => `now_near_${card.memoryId}_${card.syncVersion}_${card.location?.distanceMeters}`)
          }
        }
        .width('100%')
      }
      .padding({ left: MemoraTheme.PAGE_PADDING, right: MemoraTheme.PAGE_PADDING, top: 4, bottom: MemoraTheme.DOCK_BOTTOM_CLEARANCE })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
  }
}
