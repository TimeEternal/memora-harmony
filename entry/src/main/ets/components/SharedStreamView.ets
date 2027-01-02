import { IBestEmpty } from '@ibestservices/ibest-ui';
import { MemoryCard, SpaceItem } from '../model/MemoraModels';
import { HapticFeedback } from '../services/harmony/HapticFeedback';
import { MemoraTheme } from '../theme/MemoraTheme';
import { MemoryFormatters } from '../utils/MemoryFormatters';
import { MemoryPhotoImage } from './MemoryPhotoImage';

/**
 * Tab 2: 「共享」— Collaborative Spaces Activity Stream.
 * Distinct from personal masonry: features a horizontal shared-circle selector bar,
 * invite code quick-copy, and attributed activity cards showing what family/friends saved.
 */
@Component
export struct SharedStreamView {
  @Link sharedSpaces: SpaceItem[];
  @Link sharedMemories: MemoryCard[];
  @Prop selectedSharedSpaceId: string;

  onSelectSharedSpace: (spaceId: string) => void = () => {};
  onOpenDetail: (card: MemoryCard) => void = () => {};
  onCopyInviteCode: (sp: SpaceItem) => void = () => {};
  onOpenCreateSpace: () => void = () => {};

  private getFilteredMemories(): MemoryCard[] {
    if (this.selectedSharedSpaceId.length === 0) {
      return this.sharedMemories;
    }
    return this.sharedMemories.filter((m: MemoryCard) => m.spaceId === this.selectedSharedSpaceId);
  }

  @Builder
  private SharedCardHero(card: MemoryCard) {
    if (MemoryFormatters.resolvePresentation(card).hasPhoto) {
      MemoryPhotoImage({
        card,
        imgWidth: '100%',
        imgHeight: 168,
        imgRadius: 12,
      })
    } else {
      Column({ space: 4 }) {
        Text(card.heroHeadline)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(card.heroAccentHex)
        Text(card.heroSubline)
          .fontSize(12)
          .fontColor(MemoraTheme.INK_SECONDARY)
      }
      .width('100%')
      .height(110)
      .borderRadius(12)
      .backgroundColor(card.heroBgHex)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        // 1. Shared Circle Horizontal Pill Bar (Full-bleed edge-to-edge scrolling)
        Scroll() {
          Row({ space: 8 }) {
            Text('全部共享')
              .fontSize(12.5)
              .fontWeight(this.selectedSharedSpaceId.length === 0 ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(
                this.selectedSharedSpaceId.length === 0 ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_SECONDARY
              )
              .padding({ left: 14, right: 14, top: 7, bottom: 7 })
              .borderRadius(MemoraTheme.RADIUS_PILL)
              .backgroundColor(
                this.selectedSharedSpaceId.length === 0 ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_CARD
              )
              .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
              .onClick(() => {
                HapticFeedback.lightTap();
                this.onSelectSharedSpace('');
              })

            ForEach(this.sharedSpaces, (sp: SpaceItem) => {
              Row({ space: 5 }) {
                Column()
                  .width(7)
                  .height(7)
                  .borderRadius(4)
                  .backgroundColor(MemoraTheme.ACCENT_MINT)
                Text(`◎ ${sp.name} · ${sp.memberCount}人`)
                  .fontSize(12.5)
                  .fontWeight(this.selectedSharedSpaceId === sp.spaceId ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(
                    this.selectedSharedSpaceId === sp.spaceId ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_PRIMARY
                  )
              }
              .padding({ left: 12, right: 12, top: 7, bottom: 7 })
              .borderRadius(MemoraTheme.RADIUS_PILL)
              .backgroundColor(
                this.selectedSharedSpaceId === sp.spaceId ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_CARD
              )
              .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
              .onClick(() => {
                HapticFeedback.lightTap();
                this.onSelectSharedSpace(sp.spaceId);
              })
            }, (sp: SpaceItem) => sp.spaceId)

            Text('+ 新建共享')
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(MemoraTheme.ACCENT_MINT)
              .padding({ left: 12, right: 12, top: 7, bottom: 7 })
              .borderRadius(MemoraTheme.RADIUS_PILL)
              .backgroundColor(MemoraTheme.ACCENT_MINT_SOFT)
              .onClick(() => {
                HapticFeedback.lightTap();
                this.onOpenCreateSpace();
              })
          }
          .padding({ left: MemoraTheme.PAGE_PADDING, right: MemoraTheme.PAGE_PADDING })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')

        Column({ space: 14 }) {
          // 2. Active Shared Space Invite Ribbon (when a specific shared space is selected)
        if (this.selectedSharedSpaceId.length > 0) {
          ForEach(
            this.sharedSpaces.filter((s: SpaceItem) => s.spaceId === this.selectedSharedSpaceId),
            (activeSp: SpaceItem) => {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text(`《${activeSp.name}》协作空间`)
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                  Text(`成员 ${activeSp.memberCount} 人 · 邀请码 ${activeSp.inviteCode ?? '未生成'}`)
                    .fontSize(MemoraTheme.FONT_CAPTION)
                    .fontColor(MemoraTheme.INK_MUTED)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Button('复制邀请码')
                  .height(32)
                  .fontSize(12)
                  .fontColor(MemoraTheme.INK_ON_DARK)
                  .backgroundColor(MemoraTheme.INK_PRIMARY)
                  .borderRadius(MemoraTheme.RADIUS_PILL)
                  .onClick(() => {
                    HapticFeedback.lightTap();
                    this.onCopyInviteCode(activeSp);
                  })
              }
              .width('100%')
              .padding(12)
              .borderRadius(14)
              .backgroundColor(MemoraTheme.BG_CARD)
              .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
            },
            (s: SpaceItem) => s.spaceId
          )
        }

        // 3. Collaborative Activity Stream Cards
        if (this.getFilteredMemories().length === 0) {
          Column() {
            IBestEmpty({
              description: '这个共享空间还没有记忆\n长按底部光球或选图，自动同步给家人和朋友',
              descriptionColor: MemoraTheme.INK_MUTED,
              imageSize: 96,
            })
          }
          .width('100%')
          .padding({ top: 16, bottom: 20 })
          .borderRadius(MemoraTheme.RADIUS_CARD)
          .backgroundColor(MemoraTheme.BG_CARD)
          .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
        } else {
          ForEach(this.getFilteredMemories(), (card: MemoryCard) => {
            Column({ space: 10 }) {
              // Attribution Header
              Row({ space: 8 }) {
                Column() {
                  Text('我')
                    .fontSize(MemoraTheme.FONT_CAPTION)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(MemoraTheme.INK_ON_DARK)
                }
                .width(24)
                .height(24)
                .borderRadius(12)
                .backgroundColor(MemoraTheme.ACCENT_MINT)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)

                Text(`分享到《${card.spaceName}》`)
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                Blank()
                Text(card.updatedAtLabel)
                  .fontSize(MemoraTheme.FONT_CAPTION)
                  .fontColor(MemoraTheme.INK_MUTED)
              }
              .width('100%')

              this.SharedCardHero(card)

              Column({ space: 4 }) {
                Text(card.title)
                  .fontSize(15.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                  .width('100%')
                Text(card.userNote)
                  .fontSize(13)
                  .fontColor(MemoraTheme.INK_SECONDARY)
                  .lineHeight(19)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
              }
              .width('100%')

              if (card.location !== undefined) {
                Row({ space: 6 }) {
                  Text(`📍 ${card.location.locationName}`)
                    .fontSize(MemoraTheme.FONT_CAPTION)
                    .fontColor(MemoraTheme.INK_SECONDARY)
                    .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                    .borderRadius(MemoraTheme.RADIUS_PILL)
                    .backgroundColor(MemoraTheme.BG_SUBTLE)
                  if (card.motivationTag !== undefined && card.motivationTag.length > 0) {
                    Text(card.motivationTag)
                      .fontSize(MemoraTheme.FONT_CAPTION)
                      .fontColor(MemoraTheme.ACCENT_VIOLET)
                      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                      .borderRadius(MemoraTheme.RADIUS_PILL)
                      .backgroundColor(MemoraTheme.ACCENT_VIOLET_SOFT)
                  }
                }
                .width('100%')
              }
            }
            .width('100%')
            .padding(14)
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
          }, (card: MemoryCard) => `shared_${card.memoryId}_${card.syncVersion}`)
        }
        }
        .width('100%')
        .padding({ left: MemoraTheme.PAGE_PADDING, right: MemoraTheme.PAGE_PADDING })
      }
      .padding({ top: 4, bottom: MemoraTheme.DOCK_BOTTOM_CLEARANCE })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
  }
}
