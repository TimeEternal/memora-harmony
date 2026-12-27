import { AppConfig } from '../config/AppConfig';
import { MemoryCard, SpaceItem } from '../model/MemoraModels';
import { HapticFeedback } from '../services/harmony/HapticFeedback';
import { LocalMemoryRepository } from '../services/storage/LocalMemoryRepository';
import { MemoraTheme } from '../theme/MemoraTheme';

/**
 * Bottom Tab 2: 「空间」— Flagship Spaces Album & Security Hub.
 * Extracted into a dedicated component for clean MVVM separation and fast rendering.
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
  private SpaceAlbumCard(sp: SpaceItem) {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.hasSpaceCoverImage(sp)) {
          Image(this.resolveSpaceCoverImage(sp))
            .width('100%')
            .height(106)
            .objectFit(ImageFit.Cover)
        } else {
          Column() {
            Text(sp.name.slice(0, 2))
              .fontSize(32)
              .fontWeight(FontWeight.Bold)
              .fontColor(sp.spaceType === 'shared' ? '#0D9488' : '#3F434D')
              .opacity(0.28)
          }
          .width('100%')
          .height(106)
          .backgroundColor(sp.spaceType === 'shared' ? '#E6F7F5' : '#ECEEF3')
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }

        Text(sp.spaceType === 'shared' ? `共享 · ${sp.memberCount}人` : '个人空间')
          .fontSize(10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.INK_ON_DARK)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .backgroundColor(sp.spaceType === 'shared' ? '#B3009E90' : MemoraTheme.BG_DARK_GLASS)
          .margin({ left: 8, top: 8 })

        Text(`${LocalMemoryRepository.getInstance().getSpaceMemoryCount(sp.spaceId)} 条`)
          .fontSize(10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.INK_ON_DARK)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .backgroundColor(MemoraTheme.BG_DARK_GLASS)
          .position({ x: '64%', y: 78 })
      }
      .width('100%')
      .height(106)
      .clip(true)

      Column({ space: 8 }) {
        Text(sp.name)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Row() {
          Row() {
            Column() {
              Text('我')
                .fontSize(9.5)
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
              .fontSize(10.5)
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
              .fontSize(11)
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
    .borderRadius(16)
    .backgroundColor(MemoraTheme.BG_CARD)
    .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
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
      Row() {
        Text('空间')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
        Blank()
        Button('+ 新建 / 加入')
          .height(34)
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.INK_ON_DARK)
          .backgroundColor(MemoraTheme.INK_PRIMARY)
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
          // Profile & Cloud Sync Hero Card
          Column({ space: 16 }) {
            Row({ space: 14 }) {
              Stack({ alignContent: Alignment.BottomEnd }) {
                Image($r('app.media.app_icon'))
                  .width(54)
                  .height(54)
                  .borderRadius(16)
                  .objectFit(ImageFit.Cover)
                Column()
                  .width(14)
                  .height(14)
                  .borderRadius(7)
                  .backgroundColor(this.isLoggedIn ? MemoraTheme.ACCENT_MINT : '#CBD5E1')
                  .border({ width: 2.5, color: MemoraTheme.BG_CARD })
              }

              Column({ space: 4 }) {
                Text(this.isLoggedIn ? '拾忆云端账户' : '本机体验模式')
                  .fontSize(17)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                Text(
                  this.isLoggedIn
                    ? `AWS Aurora DSQL · ${AppConfig.AWS_REGION} 实时同步`
                    : '登录同步共享空间、多端备份与位置推送'
                )
                  .fontSize(12)
                  .fontColor(MemoraTheme.INK_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Button(this.isLoggedIn ? '账号 ›' : '去登录')
                .height(34)
                .fontSize(12.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.isLoggedIn ? MemoraTheme.INK_PRIMARY : MemoraTheme.INK_ON_DARK)
                .backgroundColor(this.isLoggedIn ? MemoraTheme.BG_SUBTLE : MemoraTheme.INK_PRIMARY)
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
                  .fontSize(20)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                Text('有效记忆')
                  .fontSize(11.5)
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
                  .fontSize(20)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                Text('协作空间')
                  .fontSize(11.5)
                  .fontColor(MemoraTheme.INK_MUTED)
              }
              .layoutWeight(1)

              Column().width(0.5).height(26).backgroundColor(MemoraTheme.BORDER_HAIRLINE)

              Column({ space: 3 }) {
                Text(`${this.locatedMemoryCount}`)
                  .fontSize(20)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.ACCENT_MINT)
                Text('已关联地点')
                  .fontSize(11.5)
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
          .borderRadius(18)
          .backgroundColor(MemoraTheme.BG_CARD)
          .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })

          // Visual Spaces Album 2-Column Grid
          Column({ space: 12 }) {
            Row() {
              Text('我的空间专辑')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_PRIMARY)
              Blank()
              Text('邀请码加入 ›')
                .fontSize(12.5)
                .fontColor(MemoraTheme.INK_SECONDARY)
                .onClick(() => {
                  HapticFeedback.lightTap();
                  this.onOpenCreateSpace('join');
                })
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
                    .fontSize(26)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_SECONDARY)
                  Text('新建共享空间')
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_SECONDARY)
                  Text('和家人朋友一起存')
                    .fontSize(11)
                    .fontColor(MemoraTheme.INK_MUTED)
                }
                .width('100%')
                .height(166)
                .borderRadius(16)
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

          // Clean Grouped Settings Card
          Column({ space: 8 }) {
            Text('安全与智能能力')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(MemoraTheme.INK_SECONDARY)
              .width('100%')

            Column() {
              Row({ space: 12 }) {
                Column() {
                  Text('密')
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                }
                .width(34)
                .height(34)
                .borderRadius(10)
                .backgroundColor(MemoraTheme.BG_SUBTLE)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)

                Column({ space: 2 }) {
                  Text('本地私密舱')
                    .fontSize(14.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                  Text('身份证、验证码仅存本机，绝不上云')
                    .fontSize(11.5)
                    .fontColor(MemoraTheme.INK_MUTED)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text(`${this.privateMemoryCount} 条 ›`)
                  .fontSize(12.5)
                  .fontColor(MemoraTheme.INK_MUTED)
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 14, bottom: 14 })
              .onClick(() => {
                HapticFeedback.lightTap();
                this.onJumpToFilter('private');
              })

              Divider().color(MemoraTheme.BORDER_HAIRLINE).margin({ left: 60 })

              Row({ space: 12 }) {
                Column() {
                  Text('AI')
                    .fontSize(12)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(MemoraTheme.ACCENT_MINT)
                }
                .width(34)
                .height(34)
                .borderRadius(10)
                .backgroundColor(MemoraTheme.ACCENT_MINT_SOFT)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)

                Column({ space: 2 }) {
                  Text('AI 理解与自带 Key (BYOK)')
                    .fontSize(14.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                  Text(
                    this.hasSavedByokKey
                      ? `已加密存储 · ${this.byokModelName}`
                      : '多模态 6 级免费容灾中（Qwen3.8 / GLM-4V）'
                  )
                    .fontSize(11.5)
                    .fontColor(MemoraTheme.INK_MUTED)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text(this.hasSavedByokKey ? '已配置 ›' : '配置 ›')
                  .fontSize(12.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.hasSavedByokKey ? MemoraTheme.ACCENT_MINT : MemoraTheme.INK_SECONDARY)
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 14, bottom: 14 })
              .onClick(() => {
                HapticFeedback.lightTap();
                this.onOpenByokSheet();
              })

              Divider().color(MemoraTheme.BORDER_HAIRLINE).margin({ left: 60 })

              Row({ space: 12 }) {
                Column() {
                  Text('位')
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(MemoraTheme.ACCENT_BLUE)
                }
                .width(34)
                .height(34)
                .borderRadius(10)
                .backgroundColor(MemoraTheme.ACCENT_BLUE_SOFT)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)

                Column({ space: 2 }) {
                  Text('照片 EXIF 景点与商圈围栏')
                    .fontSize(14.5)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                  Text(`当前感知：${this.currentGpsLabel}（点此刷新）`)
                    .fontSize(11.5)
                    .fontColor(MemoraTheme.INK_MUTED)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Text('刷新 ›')
                  .fontSize(12.5)
                  .fontColor(MemoraTheme.INK_SECONDARY)
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 14, bottom: 14 })
              .onClick(() => {
                HapticFeedback.lightTap();
                this.onRefreshGps();
              })
            }
            .width('100%')
            .borderRadius(16)
            .backgroundColor(MemoraTheme.BG_CARD)
            .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
          }
          .width('100%')
        }
        .padding({ left: 16, right: 16, top: 4, bottom: 28 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }
}
