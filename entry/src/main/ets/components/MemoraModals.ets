import { AppConfig } from '../config/AppConfig';
import { MemoryCard } from '../model/MemoraModels';
import { ScoredRecallCandidate, SmartSearchAnswer } from '../services/harmony/ContextEngineService';
import { HapticFeedback } from '../services/harmony/HapticFeedback';
import { MemoraTheme } from '../theme/MemoraTheme';

/**
 * Ranked AI Recall Modal Sheet (Top-1 Large Hero Card + Score-Ranked Compact Cards + 1-Tap Save Switch).
 */
@Component
export struct RankedRecallModal {
  @Prop recallQueryText: string;
  @Prop recallResult: SmartSearchAnswer | null;
  onSelectCard: (card: MemoryCard, peerIds: string[]) => void = () => {};
  onSwitchToSave: (text: string) => void = () => {};

  build() {
    Scroll() {
      Column({ space: 14 }) {
        if (this.recallResult !== null && this.recallResult.candidates.length > 0) {
          Column({ space: 4 }) {
            Row({ space: 6 }) {
              Text('✦ AI 动机召回')
                .fontSize(11.5)
                .fontWeight(FontWeight.Bold)
                .fontColor('#6D28D9')
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor('#EDE9FE')
              Text(`“${this.recallQueryText}”`)
                .fontSize(12)
                .fontColor(MemoraTheme.INK_MUTED)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              Text('其实是想存 ›')
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_PRIMARY)
                .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor(MemoraTheme.BG_SUBTLE)
                .onClick(() => {
                  HapticFeedback.lightTap();
                  this.onSwitchToSave(this.recallQueryText);
                })
            }
            .width('100%')

            Text(this.recallResult.headline)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(MemoraTheme.INK_PRIMARY)
              .width('100%')
            Text(this.recallResult.detail)
              .fontSize(12.5)
              .fontColor(MemoraTheme.INK_SECONDARY)
              .lineHeight(18)
              .width('100%')
          }
          .width('100%')

          // #1 Top-Scored Large Hero Card
          Column() {
            Stack({ alignContent: Alignment.TopStart }) {
              if (this.recallResult.candidates[0].card.localImageUri.length > 0) {
                Image(this.recallResult.candidates[0].card.localImageUri)
                  .width('100%')
                  .height(190)
                  .objectFit(ImageFit.Cover)
              } else if (
                this.recallResult.candidates[0].card.remoteImageUrl !== undefined &&
                this.recallResult.candidates[0].card.remoteImageUrl.length > 0
              ) {
                Image(this.recallResult.candidates[0].card.remoteImageUrl)
                  .width('100%')
                  .height(190)
                  .objectFit(ImageFit.Cover)
              } else if (this.recallResult.candidates[0].card.visualKind === 'photo_food') {
                Image($r('app.media.sample_yakiniku'))
                  .width('100%')
                  .height(190)
                  .objectFit(ImageFit.Cover)
              } else if (this.recallResult.candidates[0].card.visualKind === 'photo_desk') {
                Image($r('app.media.sample_desk'))
                  .width('100%')
                  .height(190)
                  .objectFit(ImageFit.Cover)
              } else {
                Column({ space: 6 }) {
                  Text(this.recallResult.candidates[0].card.heroHeadline)
                    .fontSize(24)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.recallResult.candidates[0].card.heroAccentHex)
                  Text(this.recallResult.candidates[0].card.heroSubline)
                    .fontSize(12)
                    .fontColor(MemoraTheme.INK_SECONDARY)
                }
                .width('100%')
                .height(164)
                .backgroundColor(this.recallResult.candidates[0].card.heroBgHex)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
              }

              Text(`最相关 · 匹配度 ${this.recallResult.candidates[0].matchPercent}%`)
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_ON_DARK)
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .borderRadius(MemoraTheme.RADIUS_PILL)
                .backgroundColor('#CC141414')
                .margin({ left: 10, top: 10 })
            }
            .width('100%')
            .clip(true)

            Column({ space: 4 }) {
              Text(this.recallResult.candidates[0].card.title)
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_PRIMARY)
                .width('100%')
              Text(this.recallResult.candidates[0].card.userNote)
                .fontSize(13)
                .fontColor(MemoraTheme.INK_SECONDARY)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
            .width('100%')
            .padding(14)
          }
          .width('100%')
          .borderRadius(16)
          .backgroundColor(MemoraTheme.BG_CANVAS)
          .border({ width: 1, color: MemoraTheme.BORDER_STRONG })
          .clip(true)
          .onClick(() => {
            HapticFeedback.lightTap();
            const top: MemoryCard = this.recallResult!.candidates[0].card;
            const peers: string[] = this.recallResult!.candidates
              .slice(1, 5)
              .map((c: ScoredRecallCandidate) => c.card.memoryId);
            this.onSelectCard(top, peers);
          })

          // #2, #3, #4... Ranked Compact Cards
          if (this.recallResult.candidates.length > 1) {
            Column({ space: 8 }) {
              Text('其他可能相关的记忆（按相关度排序）')
                .fontSize(12.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(MemoraTheme.INK_MUTED)
                .width('100%')

              ForEach(this.recallResult.candidates.slice(1), (cand: ScoredRecallCandidate) => {
                Row({ space: 12 }) {
                  if (cand.card.localImageUri.length > 0) {
                    Image(cand.card.localImageUri)
                      .width(50)
                      .height(50)
                      .borderRadius(10)
                      .objectFit(ImageFit.Cover)
                  } else if (cand.card.remoteImageUrl !== undefined && cand.card.remoteImageUrl.length > 0) {
                    Image(cand.card.remoteImageUrl)
                      .width(50)
                      .height(50)
                      .borderRadius(10)
                      .objectFit(ImageFit.Cover)
                  } else if (cand.card.visualKind === 'photo_food') {
                    Image($r('app.media.sample_yakiniku'))
                      .width(50)
                      .height(50)
                      .borderRadius(10)
                      .objectFit(ImageFit.Cover)
                  } else if (cand.card.visualKind === 'photo_desk') {
                    Image($r('app.media.sample_desk'))
                      .width(50)
                      .height(50)
                      .borderRadius(10)
                      .objectFit(ImageFit.Cover)
                  } else {
                    Column() {
                      Text(cand.card.title.slice(0, 2))
                        .fontSize(12)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(MemoraTheme.INK_PRIMARY)
                    }
                    .width(50)
                    .height(50)
                    .borderRadius(10)
                    .backgroundColor(MemoraTheme.BG_SUBTLE)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                  }

                  Column({ space: 3 }) {
                    Text(cand.card.title)
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(MemoraTheme.INK_PRIMARY)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(cand.card.location?.locationName ?? cand.card.userNote)
                      .fontSize(12)
                      .fontColor(MemoraTheme.INK_MUTED)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  Text(`${cand.matchPercent}%`)
                    .fontSize(11.5)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(MemoraTheme.ACCENT_MINT)
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .borderRadius(MemoraTheme.RADIUS_PILL)
                    .backgroundColor(MemoraTheme.ACCENT_MINT_SOFT)
                }
                .width('100%')
                .padding(10)
                .borderRadius(14)
                .backgroundColor(MemoraTheme.BG_CANVAS)
                .onClick(() => {
                  HapticFeedback.lightTap();
                  const peers: string[] = this.recallResult!.candidates
                    .filter((item: ScoredRecallCandidate) => item.card.memoryId !== cand.card.memoryId)
                    .slice(0, 4)
                    .map((item: ScoredRecallCandidate) => item.card.memoryId);
                  this.onSelectCard(cand.card, peers);
                })
              }, (cand: ScoredRecallCandidate) => cand.card.memoryId)
            }
            .width('100%')
          }
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 8, bottom: 28 })
    }
    .backgroundColor(MemoraTheme.BG_CARD)
  }
}

/**
 * Focused Create / Join Shared Space Modal.
 */
@Component
export struct CreateJoinSpaceModal {
  @Link spaceModalTab: string;
  @Link newSpaceNameInput: string;
  @Link joinInviteCodeInput: string;
  onCreateSpace: () => void = () => {};
  onJoinSpace: () => void = () => {};

  build() {
    Column({ space: 16 }) {
      Row({ space: 6 }) {
        Button('新建共享空间')
          .layoutWeight(1)
          .height(38)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.spaceModalTab === 'create' ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_SECONDARY)
          .backgroundColor(this.spaceModalTab === 'create' ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_SUBTLE)
          .borderRadius(10)
          .onClick(() => {
            HapticFeedback.lightTap();
            this.spaceModalTab = 'create';
          })
        Button('邀请码加入')
          .layoutWeight(1)
          .height(38)
          .fontSize(13.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.spaceModalTab === 'join' ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_SECONDARY)
          .backgroundColor(this.spaceModalTab === 'join' ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_SUBTLE)
          .borderRadius(10)
          .onClick(() => {
            HapticFeedback.lightTap();
            this.spaceModalTab = 'join';
          })
      }
      .width('100%')

      if (this.spaceModalTab === 'create') {
        Column({ space: 12 }) {
          Text('和家人、伴侣或朋友共用一个空间，截图与地点自动同步。')
            .fontSize(13)
            .fontColor(MemoraTheme.INK_SECONDARY)
            .width('100%')
          TextInput({ placeholder: '空间名称，如：周末探店 / 云南旅行 / 装修灵感', text: this.newSpaceNameInput })
            .height(46)
            .fontSize(15)
            .backgroundColor(MemoraTheme.BG_CANVAS)
            .borderRadius(12)
            .padding({ left: 14, right: 14 })
            .onChange((v: string) => {
              this.newSpaceNameInput = v;
            })
          Button('创建并复制邀请码')
            .width('100%')
            .height(46)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .backgroundColor(MemoraTheme.INK_PRIMARY)
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .onClick(() => {
              HapticFeedback.lightTap();
              this.onCreateSpace();
            })
        }
        .width('100%')
      } else {
        Column({ space: 12 }) {
          Text('输入朋友分享给你的 8 位空间邀请码即可加入协作。')
            .fontSize(13)
            .fontColor(MemoraTheme.INK_SECONDARY)
            .width('100%')
          TextInput({ placeholder: '输入邀请码（如 MEMORA88）', text: this.joinInviteCodeInput })
            .height(46)
            .fontSize(15)
            .backgroundColor(MemoraTheme.BG_CANVAS)
            .borderRadius(12)
            .padding({ left: 14, right: 14 })
            .onChange((v: string) => {
              this.joinInviteCodeInput = v;
            })
          Button('立即加入空间')
            .width('100%')
            .height(46)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .backgroundColor(MemoraTheme.INK_PRIMARY)
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .onClick(() => {
              HapticFeedback.lightTap();
              this.onJoinSpace();
            })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 28 })
    .backgroundColor(MemoraTheme.BG_CARD)
  }
}

/**
 * Focused Huawei ID + SMS OTP Login Modal.
 */
@Component
export struct AccountLoginModal {
  @Prop isLoggedIn: boolean;
  @Link smsPhoneInput: string;
  @Link smsCodeInput: string;
  @Prop smsCooldown: number;
  @Prop isSendingSms: boolean;
  @Prop isVerifyingSms: boolean;
  onHuaweiLogin: () => void = () => {};
  onSendSms: () => void = () => {};
  onVerifySms: () => void = () => {};

  build() {
    Column({ space: 16 }) {
      Column({ space: 4 }) {
        Text(this.isLoggedIn ? '已连接拾忆云端服务' : '登录拾忆云同步')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
        Text(
          this.isLoggedIn
            ? `AWS Aurora DSQL & 私有 S3（${AppConfig.AWS_REGION}）`
            : '开启多端云同步、共享空间协作与位置主动提醒'
        )
          .fontSize(12.5)
          .fontColor(MemoraTheme.INK_MUTED)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')

      if (this.isLoggedIn) {
        Button('退出云端登录（保留本机记忆）')
          .width('100%')
          .height(46)
          .fontSize(14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.ACCENT_CORAL)
          .backgroundColor(MemoraTheme.ACCENT_CORAL_SOFT)
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .onClick(() => {
            this.onHuaweiLogin();
          })
      } else {
        Button('华为账号一键登录')
          .width('100%')
          .height(48)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_ON_DARK)
          .backgroundColor('#CE0E2D')
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .onClick(() => {
            this.onHuaweiLogin();
          })

        Row({ space: 10 }) {
          Divider().layoutWeight(1).color(MemoraTheme.BORDER_HAIRLINE)
          Text('或手机号验证码登录')
            .fontSize(11.5)
            .fontColor(MemoraTheme.INK_MUTED)
          Divider().layoutWeight(1).color(MemoraTheme.BORDER_HAIRLINE)
        }
        .width('100%')

        Column({ space: 10 }) {
          Row({ space: 8 }) {
            TextInput({ placeholder: '手机号如 +8613800138000', text: this.smsPhoneInput })
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .backgroundColor(MemoraTheme.BG_CANVAS)
              .borderRadius(12)
              .padding({ left: 12, right: 12 })
              .onChange((v: string) => {
                this.smsPhoneInput = v;
              })

            Button(
              this.isSendingSms
                ? '发送中…'
                : (this.smsCooldown > 0 ? `${this.smsCooldown}s 后重发` : '发验证码')
            )
              .height(44)
              .fontSize(12.5)
              .enabled(this.smsCooldown === 0 && !this.isSendingSms)
              .fontColor(
                this.smsCooldown > 0 || this.isSendingSms
                  ? '#9CA3AF'
                  : MemoraTheme.INK_PRIMARY
              )
              .backgroundColor(
                this.smsCooldown > 0 || this.isSendingSms
                  ? '#E5E7EB'
                  : MemoraTheme.BG_CARD
              )
              .border({
                width: 1,
                color: this.smsCooldown > 0 || this.isSendingSms ? '#E5E7EB' : MemoraTheme.BORDER_STRONG,
              })
              .borderRadius(12)
              .onClick(() => {
                this.onSendSms();
              })
          }
          .width('100%')

          Row({ space: 8 }) {
            TextInput({ placeholder: '输入 6 位验证码', text: this.smsCodeInput })
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .backgroundColor(MemoraTheme.BG_CANVAS)
              .borderRadius(12)
              .padding({ left: 12, right: 12 })
              .onChange((v: string) => {
                this.smsCodeInput = v;
              })

            Button(this.isVerifyingSms ? '登录中…' : '验证登录')
              .height(44)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .enabled(!this.isVerifyingSms)
              .fontColor(MemoraTheme.INK_ON_DARK)
              .backgroundColor(this.isVerifyingSms ? '#9CA3AF' : MemoraTheme.INK_PRIMARY)
              .borderRadius(12)
              .onClick(() => {
                this.onVerifySms();
              })
          }
          .width('100%')
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 28 })
    .backgroundColor(MemoraTheme.BG_CARD)
  }
}

/**
 * Focused BYOK Hardware-Encrypted Configuration Modal.
 */
@Component
export struct ByokConfigModal {
  @Link byokBaseUrl: string;
  @Link byokModelName: string;
  @Link byokApiKeyInput: string;
  onSave: () => void = () => {};

  build() {
    Column({ space: 12 }) {
      Column({ space: 3 }) {
        Text('自带 AI 密钥 (BYOK)')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
        Text('密钥仅加密存在本机鸿蒙 AssetStoreKit，端侧直连模型，永不经过拾忆服务器。')
          .fontSize(12)
          .fontColor(MemoraTheme.INK_MUTED)
          .lineHeight(17)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')

      TextInput({ placeholder: 'HTTPS 接口地址（魔搭 / 智谱 / OpenRouter）', text: this.byokBaseUrl })
        .height(42)
        .fontSize(13.5)
        .backgroundColor(MemoraTheme.BG_CANVAS)
        .borderRadius(12)
        .padding({ left: 12, right: 12 })
        .onChange((v: string) => {
          this.byokBaseUrl = v;
        })
      TextInput({ placeholder: '多模态模型 ID', text: this.byokModelName })
        .height(42)
        .fontSize(13.5)
        .backgroundColor(MemoraTheme.BG_CANVAS)
        .borderRadius(12)
        .padding({ left: 12, right: 12 })
        .onChange((v: string) => {
          this.byokModelName = v;
        })
      TextInput({ placeholder: '输入你的 API Key（加密存储，不回显）', text: this.byokApiKeyInput })
        .type(InputType.Password)
        .height(42)
        .fontSize(13.5)
        .backgroundColor(MemoraTheme.BG_CANVAS)
        .borderRadius(12)
        .padding({ left: 12, right: 12 })
        .onChange((v: string) => {
          this.byokApiKeyInput = v;
        })

      Button('加密保存到本机')
        .width('100%')
        .height(46)
        .fontSize(14.5)
        .fontWeight(FontWeight.Medium)
        .fontColor(MemoraTheme.INK_ON_DARK)
        .backgroundColor(MemoraTheme.INK_PRIMARY)
        .borderRadius(MemoraTheme.RADIUS_PILL)
        .onClick(() => {
          HapticFeedback.lightTap();
          this.onSave();
        })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 28 })
    .backgroundColor(MemoraTheme.BG_CARD)
  }
}
