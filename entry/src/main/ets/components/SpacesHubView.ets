import { IBestCell, IBestCellGroup, IBestTag } from '@ibestservices/ibest-ui';
import { MemoryCard, SpaceItem } from '../model/MemoraModels';
import { HapticFeedback } from '../services/harmony/HapticFeedback';
import { LocalMemoryRepository } from '../services/storage/LocalMemoryRepository';
import { MemoraTheme } from '../theme/MemoraTheme';

/**
 * Bottom Tab 2: 「空间」— Editorial Spaces Album & Security Hub.
 * Warm alabaster surfaces, circular monogram avatar, corner-aligned overlay pills,
 * and generous dock scroll clearance.
 */
@Component
export struct SpacesHubView {
  @Prop isLoggedIn: boolean;
  @Prop spaces: SpaceItem[];
  @Prop activeMemoryCount: number;
  @Prop locatedMemoryCount: number;
  @Prop privateMemoryCount: number;
  @Prop hasSavedByokKey: boolean;
  @Prop byokModelName: string;
  @Prop currentGpsLabel: string;

  onOpenCreateSpace: (defaultTab: string) => void = () => {};
  onOpenAccountSheet: () => void = () => {};
  onOpenByokSheet: () => void = () => {};
  onSelectSpaceAlbum: (sp: SpaceItem) => void = () => {};
  onCopySpaceInvite: (sp: SpaceItem) => void = () => {};
  onJumpToFilter: (filterKey: string) => void = () => {};
  onRefreshGps: () => void = () => {};

  private getLeftSpaces(): SpaceItem[] {
    const out: SpaceItem[] = [];
    for (let i: number = 0; i < this.spaces.length; i++) {
      if (i % 2 === 0) {
        out.push(this.spaces[i]);
      }
    }
    return out;
  }

  private getRightSpaces(): SpaceItem[] {
    const out: SpaceItem[] = [];
    for (let i: number = 0; i < this.spaces.length; i++) {
      if (i % 2 === 1) {
        out.push(this.spaces[i]);
      }
    }
    return out;
  }

  private getSpaceCoverPhotoUri(spaceId: string): string {
    const cover: MemoryCard | undefined = LocalMemoryRepository.getInstance().getSpaceCoverCard(spaceId);
    if (cover === undefined) {
      return '';
    }
    if (cover.localImageUri.length > 0) {
      return cover.localImageUri;
    }
    if (cover.remoteImageUrl !== undefined && cover.remoteImageUrl.length > 0) {
      return cover.remoteImageUrl;
    }
    return '';
  }

  private hasSpaceCoverImage(sp: SpaceItem): boolean {
    return (
      this.getSpaceCoverPhotoUri(sp.spaceId).length > 0 ||
      sp.spaceId === 'space_dining' ||
      sp.spaceId === 'space_home'
    );
  }

  private resolveSpaceCoverImage(sp: SpaceItem): string | Resource {
    const uri: string = this.getSpaceCoverPhotoUri(sp.spaceId);
    if (uri.length > 0) {
      return uri;
    }
    if (sp.spaceId === 'space_dining') {
      return $r('app.media.sample_yakiniku');
    }
    return $r('app.media.sample_desk');
  }

  @Builder
  private GeometricEmblem(isShared: boolean) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(42)
        .height(42)
        .borderRadius(21)
        .backgroundColor(isShared ? '#260D9488' : '#14141812')
        .border({
          width: 1,
          color: isShared ? '#380D9488' : '#1F141418',
        })
      if (isShared) {
        Row() {
          Column()
            .width(12)
            .height(12)
            .borderRadius(6)
            .backgroundColor(MemoraTheme.ACCENT_MINT)
            .opacity(0.65)
          Column()
            .width(12)
            .height(12)
            .borderRadius(6)
            .backgroundColor('#2DD4BF')
            .opacity(0.8)
            .margin({ left: -5 })
        }
      } else {
        Column()
          .width(12)
          .height(12)
          .borderRadius(4)
          .rotate({ angle: 45 })
          .backgroundColor('#575B66')
          .opacity(0.55)
      }
    }
    .width(48)
    .height(48)
  }

  @Builder
  private SpaceAlbumCard(sp: SpaceItem) {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.hasSpaceCoverImage(sp)) {
          Image(this.resolveSpaceCoverImage(sp))
            .width('100%')
            .height(108)
            .objectFit(ImageFit.Cover)
          Column()
            .width('100%')
            .height(50)
            .position({ x: 0, y: 58 })
            .linearGradient({
              angle: 180,
              colors: [['#00000000', 0.0], ['#6612131A', 1.0]],
            })
        } else {
          Column() {
            this.GeometricEmblem(sp.spaceType === 'shared')
          }
          .width('100%')
          .height(108)
          .linearGradient({
            angle: 140,
            colors: sp.spaceType === 'shared'
              ? [['#E2F5F2', 0.0], ['#F3FAF9', 1.0]]
              : [['#ECE8E1', 0.0], ['#F6F4F0', 1.0]],
          })
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }

        // Corner-aligned overlay pills (zero hardcoded percentage coordinates)
        Column() {
          Row() {
            Text(sp.spaceType === 'shared' ? `共享 · ${sp.memberCount}人` : '个人')
              .fontSize(MemoraTheme.FONT_CAPTION)
              .fontWeight(FontWeight.Medium)
              .fontColor(MemoraTheme.INK_ON_DARK)
              .padding({ left: 8, right: 8, top: 3.5, bottom: 3.5 })
              .borderRadius(MemoraTheme.RADIUS_PILL)
              .backgroundColor(sp.spaceType === 'shared' ? '#B30D9488' : '#8012131A')
              .backgroundBlurStyle(BlurStyle.Thin)
            Blank()
          }
          .width('100%')

          Row() {
            Blank()
            Text(`${LocalMemoryRepository.getInstance().getSpaceMemoryCount(sp.spaceId)} 条`)
              .fontSize(MemoraTheme.FONT_CAPTION)
              .fontWeight(FontWeight.Medium)
              .fontColor(MemoraTheme.INK_ON_DARK)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(MemoraTheme.RADIUS_PILL)
              .backgroundColor('#8012131A')
              .backgroundBlurStyle(BlurStyle.Thin)
          }
          .width('100%')
        }
        .width('100%')
        .height(108)
        .padding(8)
        .justifyContent(FlexAlign.SpaceBetween)
      }
      .width('100%')
      .height(108)
      .clip(true)

      Column({ space: 8 }) {
        Text(sp.name)
          .fontSize(14.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Row() {
          Row() {
            Column() {
              Text('我')
                .fontSize(MemoraTheme.FONT_CAPTION)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_ON_DARK)
            }
            .width(20)
            .height(20)
            .borderRadius(10)
            .backgroundColor(MemoraTheme.INK_PRIMARY)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)

            if (sp.spaceType === 'shared') {
              Column() {
                Text('TA')
                  .fontSize(8.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.INK_ON_DARK)
              }
              .width(20)
              .height(20)
              .borderRadius(10)
              .backgroundColor(MemoraTheme.ACCENT_MINT)
              .border({ width: 1.5, color: MemoraTheme.BG_CARD })
              .margin({ left: -6 })
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
            }
          }

          Blank()

          if (sp.spaceType === 'shared' && sp.inviteCode !== undefined) {
            Text(`码 ${sp.inviteCode}`)
              .fontSize(MemoraTheme.FONT_CAPTION)
              .fontWeight(FontWeight.Medium)
              .fontColor(MemoraTheme.INK_SECONDARY)
              .padding({ left: 7, right: 7, top: 3, bottom: 3 })
              .borderRadius(MemoraTheme.RADIUS_PILL)
              .backgroundColor(MemoraTheme.BG_SUBTLE)
              .onClick(() => {
                HapticFeedback.lightTap();
                this.onCopySpaceInvite(sp);
              })
          } else {
            Text('默认')
              .fontSize(MemoraTheme.FONT_CAPTION)
              .fontColor(MemoraTheme.INK_MUTED)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 12 })
    }
    .width('100%')
    .borderRadius(MemoraTheme.RADIUS_CARD)
    .backgroundColor(MemoraTheme.BG_CARD)
    .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
    .shadow({ radius: 14, color: MemoraTheme.SHADOW_CARD, offsetX: 0, offsetY: 5 })
    .clip(true)
    .stateStyles({
      normal: {
        .scale({ x: 1, y: 1 })
      },
      pressed: {
        .scale({ x: 0.97, y: 0.97 })
      },
    })
    .animation({ duration: 130, curve: Curve.EaseOut })
    .onClick(() => {
      HapticFeedback.lightTap();
      this.onSelectSpaceAlbum(sp);
    })
  }

  build() {
    Column() {
      // Clean Editorial Header
      Row({ space: 8 }) {
        Text('空间')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
        Blank()
        Button('加入')
          .height(34)
          .padding({ left: 14, right: 14 })
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.INK_PRIMARY)
          .backgroundColor(MemoraTheme.BG_CARD)
          .border({ width: 0.6, color: MemoraTheme.BORDER_STRONG })
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .onClick(() => {
            HapticFeedback.lightTap();
            this.onOpenCreateSpace('join');
          })
        Button('+ 新建')
          .height(34)
          .padding({ left: 14, right: 14 })
          .fontSize(12.5)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_ON_DARK)
          .backgroundColor(MemoraTheme.BG_OBSIDIAN)
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .onClick(() => {
            HapticFeedback.lightTap();
            this.onOpenCreateSpace('create');
          })
      }
      .width('100%')
      .padding({ left: 18, right: 16, top: 14, bottom: 10 })
      .backgroundColor(MemoraTheme.BG_CANVAS)

      Scroll() {
        Column({ space: 18 }) {
          // Account & Sync Hero Card
          Column({ space: 16 }) {
            Row({ space: 14 }) {
              Stack({ alignContent: Alignment.BottomEnd }) {
                Column() {
                  Text('拾')
                    .fontSize(20)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(MemoraTheme.INK_ON_DARK)
                }
                .width(48)
                .height(48)
                .borderRadius(24)
                .backgroundColor(MemoraTheme.BG_OBSIDIAN)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)

                Column()
                  .width(12)
                  .height(12)
                  .borderRadius(6)
                  .backgroundColor(this.isLoggedIn ? MemoraTheme.ACCENT_MINT : '#CBD5E1')
                  .border({ width: 2, color: MemoraTheme.BG_CARD })
              }

              Column({ space: 3 }) {
                Text(this.isLoggedIn ? '拾忆云端账户' : '本机体验模式')
                  .fontSize(16.5)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                Text(
                  this.isLoggedIn
                    ? '已开启多端云同步'
                    : '登录开启多端备份与共享空间'
                )
                  .fontSize(12)
                  .fontColor(MemoraTheme.INK_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Button(this.isLoggedIn ? '账号 ›' : '去登录')
                .height(32)
                .padding({ left: 14, right: 14 })
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.isLoggedIn ? MemoraTheme.INK_PRIMARY : MemoraTheme.INK_ON_DARK)
                .backgroundColor(this.isLoggedIn ? MemoraTheme.BG_SUBTLE : MemoraTheme.BG_OBSIDIAN)
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .onClick(() => {
                  HapticFeedback.lightTap();
                  this.onOpenAccountSheet();
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Divider().color(MemoraTheme.BORDER_HAIRLINE)

            Row() {
              Column({ space: 3 }) {
                Text(`${this.activeMemoryCount}`)
                  .fontSize(21)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                Text('有效记忆')
                  .fontSize(MemoraTheme.FONT_CAPTION)
                  .fontColor(MemoraTheme.INK_MUTED)
              }
              .layoutWeight(1)
              .onClick(() => {
                HapticFeedback.lightTap();
                this.onJumpToFilter('all');
              })

              Column().width(0.5).height(26).backgroundColor(MemoraTheme.BORDER_HAIRLINE)

              Column({ space: 3 }) {
                Text(`${this.spaces.length}`)
                  .fontSize(21)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                Text('协作空间')
                  .fontSize(MemoraTheme.FONT_CAPTION)
                  .fontColor(MemoraTheme.INK_MUTED)
              }
              .layoutWeight(1)

              Column().width(0.5).height(26).backgroundColor(MemoraTheme.BORDER_HAIRLINE)

              Column({ space: 3 }) {
                Text(`${this.locatedMemoryCount}`)
                  .fontSize(21)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.ACCENT_MINT)
                Text('已关联地点')
                  .fontSize(MemoraTheme.FONT_CAPTION)
                  .fontColor(MemoraTheme.INK_MUTED)
              }
              .layoutWeight(1)
              .onClick(() => {
                HapticFeedback.lightTap();
                this.onJumpToFilter('nearby');
              })
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .borderRadius(20)
          .backgroundColor(MemoraTheme.BG_CARD)
          .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
          .shadow({ radius: 12, color: MemoraTheme.SHADOW_CARD, offsetX: 0, offsetY: 4 })

          // Visual Spaces Album 2-Column Grid
          Column({ space: 12 }) {
            Row() {
              Text('我的空间')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_PRIMARY)
              Blank()
              Text(`${this.spaces.length} 个空间`)
                .fontSize(12)
                .fontColor(MemoraTheme.INK_MUTED)
            }
            .width('100%')

            Row({ space: 12 }) {
              Column({ space: 12 }) {
                ForEach(this.getLeftSpaces(), (sp: SpaceItem) => {
                  this.SpaceAlbumCard(sp)
                }, (sp: SpaceItem) => `${sp.spaceId}_${sp.syncVersion}`)
              }
              .layoutWeight(1)

              Column({ space: 12 }) {
                ForEach(this.getRightSpaces(), (sp: SpaceItem) => {
                  this.SpaceAlbumCard(sp)
                }, (sp: SpaceItem) => `${sp.spaceId}_${sp.syncVersion}`)

                Column({ space: 6 }) {
                  Text('+')
                    .fontSize(24)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_SECONDARY)
                  Text('新建空间')
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_SECONDARY)
                  Text('与家人朋友共享')
                    .fontSize(MemoraTheme.FONT_CAPTION)
                    .fontColor(MemoraTheme.INK_MUTED)
                }
                .width('100%')
                .height(172)
                .borderRadius(MemoraTheme.RADIUS_CARD)
                .backgroundColor(MemoraTheme.BG_CARD)
                .border({ width: 1, style: BorderStyle.Dashed, color: MemoraTheme.BORDER_STRONG })
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .onClick(() => {
                  HapticFeedback.lightTap();
                  this.onOpenCreateSpace('create');
                })
              }
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          }
          .width('100%')

          // Clean Grouped Settings Card (IBestCellGroup + single-line titles)
          Column({ space: 10 }) {
            Text('安全与能力')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(MemoraTheme.INK_SECONDARY)
              .width('100%')

            IBestCellGroup({
              inset: true,
              radius: MemoraTheme.RADIUS_CARD,
              hasBorder: false,
              outerMargin: 0,
            }) {
              IBestCell({
                title: '本地私密舱',
                label: '身份证、验证码仅存本机',
                value: `${this.privateMemoryCount} 条`,
                isLink: true,
                center: true,
                onCellClick: () => {
                  HapticFeedback.lightTap();
                  this.onJumpToFilter('private');
                },
              })

              IBestCell({
                title: 'AI 模型 (BYOK)',
                label: this.hasSavedByokKey
                  ? `已启用 · ${this.byokModelName}`
                  : '免费多模态通道运行中',
                value: this.hasSavedByokKey ? '已配置' : '配置',
                isLink: true,
                center: true,
                onCellClick: () => {
                  HapticFeedback.lightTap();
                  this.onOpenByokSheet();
                },
              })

              IBestCell({
                title: '位置与商圈感知',
                label: this.currentGpsLabel,
                value: '刷新',
                isLink: true,
                center: true,
                hasBorder: false,
                onCellClick: () => {
                  HapticFeedback.lightTap();
                  this.onRefreshGps();
                },
              })
            }

            Row({ space: 6 }) {
              IBestTag({
                text: this.isLoggedIn ? '云同步已连接' : '本地离线模式',
                round: true,
                tagSize: 'small',
                color: this.isLoggedIn ? MemoraTheme.ACCENT_MINT_SOFT : MemoraTheme.BG_SUBTLE,
                textColor: this.isLoggedIn ? MemoraTheme.ACCENT_MINT : MemoraTheme.INK_SECONDARY,
              })
              IBestTag({
                text: this.hasSavedByokKey ? 'BYOK 已启用' : '免费容灾通道',
                round: true,
                tagSize: 'small',
                color: MemoraTheme.ACCENT_VIOLET_SOFT,
                textColor: MemoraTheme.ACCENT_VIOLET,
              })
            }
            .width('100%')
          }
          .width('100%')
        }
        .padding({ left: 16, right: 16, top: 6, bottom: 124 })
      }
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }
}
