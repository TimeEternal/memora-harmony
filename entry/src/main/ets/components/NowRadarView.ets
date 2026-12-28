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

  private getTimeGreeting(): string {
    const h: number = new Date().getHours();
    if (h < 11) {
      return '上午好 · 帮你盯紧今天的待办与预约';
    }
    if (h < 14) {
      return '午间好 · 看看附近收藏的餐厅与取件';
    }
    if (h < 18) {
      return '下午好 · 下班前记得顺手处理临时卡片';
    }
    return '傍晚好 · 适合安排晚饭打卡与顺路取件';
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
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(card.heroAccentHex)
            .opacity(0.72)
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

  @Builder
  private ActionableCardRow(card: MemoryCard, accentTag: string, isUrgent: boolean) {
    Row({ space: 12 }) {
      this.CardThumbnail(card)

      Column({ space: 4 }) {
        Row({ space: 6 }) {
          Text(accentTag)
            .fontSize(10.5)
            .fontWeight(FontWeight.Bold)
            .fontColor(isUrgent ? MemoraTheme.ACCENT_CORAL : MemoraTheme.ACCENT_MINT)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .backgroundColor(isUrgent ? MemoraTheme.ACCENT_CORAL_SOFT : MemoraTheme.ACCENT_MINT_SOFT)

          if (card.motivationTag !== undefined && card.motivationTag.length > 0) {
            Text(card.motivationTag)
              .fontSize(10.5)
              .fontColor(MemoraTheme.INK_MUTED)
              .maxLines(1)
          }
        }

        Text(card.title)
          .fontSize(14.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Text(card.location?.locationName ?? card.userNote)
          .fontSize(12)
          .fontColor(MemoraTheme.INK_SECONDARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Button(card.primaryActionLabel)
        .height(32)
        .fontSize(12)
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
            Text(`此刻感知 · ${this.currentDistrict}`)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(MemoraTheme.INK_ON_DARK)
            Blank()
            Text('刷新定位 ›')
              .fontSize(11.5)
              .fontColor('#A1A6B3')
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
                .fontColor('#FF6B81')
              Text('待办 / 临时')
                .fontSize(11)
                .fontColor('#A1A6B3')
            }
            .layoutWeight(1)
            .padding({ top: 8, bottom: 8 })
            .borderRadius(12)
            .backgroundColor('#1FFFFFFF')

            Column({ space: 2 }) {
              Text(`${this.nearbyMemories.length}`)
                .fontSize(19)
                .fontWeight(FontWeight.Bold)
                .fontColor('#5EEAD4')
              Text('附近记忆')
                .fontSize(11)
                .fontColor('#A1A6B3')
            }
            .layoutWeight(1)
            .padding({ top: 8, bottom: 8 })
            .borderRadius(12)
            .backgroundColor('#1FFFFFFF')
          }
          .width('100%')
        }
        .width('100%')
        .padding(18)
        .borderRadius(22)
        .linearGradient({
          angle: 135,
          colors: [['#121420', 0.0], ['#1D1930', 0.56], ['#122226', 1.0]],
        })
        .border({ width: 0.8, color: '#26FFFFFF' })
        .shadow({ radius: 26, color: '#2B12131A', offsetX: 0, offsetY: 12 })

        // 2. Section A: Immediate Action (Temporary Parking / Pickup / Deadlines)
        if (this.urgentMemories.length > 0) {
          Column({ space: 10 }) {
            Row() {
              Text('立刻处理 · 临时与临近截止')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_PRIMARY)
              Blank()
              Text(`${this.urgentMemories.length} 项`)
                .fontSize(12)
                .fontColor(MemoraTheme.INK_MUTED)
            }
            .width('100%')

            ForEach(this.urgentMemories, (card: MemoryCard) => {
              this.ActionableCardRow(
                card,
                card.urgencyBadge ?? (card.lifecycle === 'temp' ? '临时卡片' : '待处理'),
                true
              )
            }, (card: MemoryCard) => `now_urg_${card.memoryId}_${card.syncVersion}`)
          }
          .width('100%')
        }

        // 3. Section B: Nearby Memories Sorted by Distance
        Column({ space: 10 }) {
          Row() {
            Text('你附近的记忆 · 按距离排序')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(MemoraTheme.INK_PRIMARY)
            Blank()
            Text(this.currentGpsLabel)
              .fontSize(11.5)
              .fontColor(MemoraTheme.INK_MUTED)
              .maxLines(1)
              .constraintSize({ maxWidth: 150 })
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')

          if (this.nearbyMemories.length === 0) {
            Column() {
              IBestEmpty({
                description: '附近还没有关联地点的记忆\n拍张带定位的照片或长按光球说一句，到达附近会自动浮现',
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
                MemoryFormatters.formatDistance(card.location?.distanceMeters, '已开围栏'),
                false
              )
            }, (card: MemoryCard) => `now_near_${card.memoryId}_${card.syncVersion}`)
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
