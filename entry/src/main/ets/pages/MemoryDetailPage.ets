import { common } from '@kit.AbilityKit';
import { promptAction, router } from '@kit.ArkUI';
import { MemoryCard } from '../model/MemoraModels';
import { NativeKitsService } from '../services/harmony/NativeKitsService';
import { LocalMemoryRepository } from '../services/storage/LocalMemoryRepository';
import { MemoraTheme } from '../theme/MemoraTheme';

interface DetailRouteParams {
  memoryId?: string;
  fromPushTitle?: string;
  fromPushBody?: string;
}

@Entry
@Component
struct MemoryDetailPage {
  @State card: MemoryCard | undefined = undefined;
  @State pushBannerTitle: string = '';
  @State pushBannerBody: string = '';
  @State geofenceEnabled: boolean = false;
  @State activeThreadTab: string = 'latest';
  @State showOcrEvidence: boolean = false;
  @State showReminderPicker: boolean = false;
  @State activeReminderLabel: string = '';

  aboutToAppear(): void {
    const params: DetailRouteParams = (router.getParams() as DetailRouteParams) ?? {};
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    const targetId: string = params.memoryId ?? 'mem_yakiniku';
    const found: MemoryCard | undefined = repo.getMemoryById(targetId) ?? repo.getMemories()[0];
    this.card = found;
    this.geofenceEnabled = found?.location?.geofenceEnabled ?? false;
    this.activeReminderLabel = found?.urgencyBadge ?? '尚未设置';
    this.pushBannerTitle = params.fromPushTitle ?? '';
    this.pushBannerBody = params.fromPushBody ?? '';
  }

  private getAbilityContext(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  private handleToggleGeofence(): void {
    if (this.card === undefined) {
      return;
    }
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    this.geofenceEnabled = repo.toggleGeofence(this.card.memoryId);
    promptAction.showToast({
      message: this.geofenceEnabled ? '已开启：到达附近自动提醒你' : '已关闭该记忆的地理围栏',
    });
  }

  private async executeRealAction(label: string): Promise<void> {
    if (this.card === undefined) {
      return;
    }

    if (label.includes('导航')) {
      const targetAddr: string =
        this.card.location?.locationName ?? this.card.location?.businessDistrict ?? this.card.title;
      const ok: boolean = await NativeKitsService.openMapNavigation(
        this.getAbilityContext(),
        targetAddr,
        this.card.location?.latitude,
        this.card.location?.longitude
      );
      if (!ok) {
        await NativeKitsService.copyToClipboard(targetAddr);
        promptAction.showToast({ message: `未检测到地图应用，已复制地址「${targetAddr}」` });
      }
      return;
    }

    if (label.includes('预约') || label.includes('拨号')) {
      const phone: string = this.card.aiFields?.phoneNumber ?? '0571-87654321';
      const ok: boolean = await NativeKitsService.makePhoneCall(phone);
      if (!ok) {
        await NativeKitsService.copyToClipboard(phone);
        promptAction.showToast({ message: `已复制预约电话：${phone}` });
      }
      return;
    }

    if (label.includes('复制')) {
      const codeText: string =
        this.card.aiFields?.pickupOrVoucherCode ?? `${this.card.title}\n备注：${this.card.userNote}`;
      await NativeKitsService.copyToClipboard(codeText);
      promptAction.showToast({ message: `已复制到剪贴板：${codeText}` });
      return;
    }

    if (label.includes('提醒')) {
      this.showReminderPicker = true;
      return;
    }

    if (label.includes('归档') || label.includes('已办') || label.includes('已用完') || label.includes('已下单')) {
      LocalMemoryRepository.getInstance().archiveMemory(this.card.memoryId);
      promptAction.showToast({ message: '已归档，首页已为你腾出空间' });
      router.back();
      return;
    }

    if (label.includes('删除')) {
      LocalMemoryRepository.getInstance().archiveMemory(this.card.memoryId);
      promptAction.showToast({ message: '已移除该记录' });
      router.back();
      return;
    }

    // Default: copy structured summary to share with family/friends
    const shareText: string = `${this.card.title}\n备注：${this.card.userNote}${this.card.location ? `\n位置：${this.card.location.locationName}` : ''}`;
    await NativeKitsService.copyToClipboard(shareText);
    promptAction.showToast({ message: '已复制记忆摘要，可直接粘贴发给好友' });
  }

  private setQuickReminder(label: string): void {
    this.activeReminderLabel = label;
    if (this.card !== undefined) {
      this.card.urgencyBadge = label;
    }
    this.showReminderPicker = false;
    promptAction.showToast({ message: `已设定提醒：${label}` });
  }

  @Builder
  private ReminderSheetContent() {
    Column({ space: 12 }) {
      Text('什么时候提醒你？')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(MemoraTheme.INK_PRIMARY)
        .width('100%')

      ForEach(
        ['今晚 19:00', '明早 09:00', '提前 1 天 19:00', '本周末 10:00'],
        (opt: string) => {
          Row() {
            Text(opt)
              .fontSize(15)
              .fontColor(MemoraTheme.INK_PRIMARY)
            Blank()
            Text('选择 ›')
              .fontSize(13)
              .fontColor(MemoraTheme.INK_MUTED)
          }
          .width('100%')
          .padding(14)
          .borderRadius(12)
          .backgroundColor(MemoraTheme.BG_CANVAS)
          .onClick(() => {
            this.setQuickReminder(opt);
          })
        }
      )
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 26 })
    .backgroundColor(MemoraTheme.BG_CARD)
  }

  build() {
    Column() {
      if (this.card === undefined) {
        Column() {
          Text('未找到该记忆')
            .fontSize(15)
            .fontColor(MemoraTheme.INK_SECONDARY)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column() {
            // Full-bleed edge-to-edge Hero Zone
            Stack({ alignContent: Alignment.TopStart }) {
              if (this.card.localImageUri.length > 0 && this.activeThreadTab === 'latest') {
                Image(this.card.localImageUri)
                  .width('100%')
                  .height(330)
                  .objectFit(ImageFit.Cover)
              } else if (this.card.visualKind === 'photo_food' && this.activeThreadTab === 'latest') {
                Image($r('app.media.sample_yakiniku'))
                  .width('100%')
                  .height(330)
                  .objectFit(ImageFit.Cover)
              } else if (this.card.visualKind === 'photo_desk' && this.activeThreadTab === 'latest') {
                Image($r('app.media.sample_desk'))
                  .width('100%')
                  .height(330)
                  .objectFit(ImageFit.Cover)
              } else {
                Column({ space: 8 }) {
                  Text(this.activeThreadTab === 'previous' ? '旧通知 · 已作废' : this.card.heroHeadline)
                    .fontSize(26)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                    .textAlign(TextAlign.Center)
                  Text(
                    this.activeThreadTab === 'previous'
                      ? (this.card.previousNoticeSummary ?? '历史版本留证')
                      : this.card.heroSubline
                  )
                    .fontSize(13)
                    .fontColor(MemoraTheme.INK_SECONDARY)
                    .textAlign(TextAlign.Center)
                    .padding({ left: 24, right: 24 })
                }
                .width('100%')
                .height(300)
                .backgroundColor(this.card.heroBgHex)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
              }

              // Top overlay: Back button + Space pill + Optional Frosted Push Banner
              Column({ space: 10 }) {
                Row() {
                  Button('← 返回')
                    .height(34)
                    .fontSize(13)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                    .backgroundColor(MemoraTheme.BG_OVERLAY_FROST)
                    .borderRadius(MemoraTheme.RADIUS_PILL)
                    .onClick(() => {
                      router.back();
                    })
                  Blank()
                  Text(this.card.isSharedSpace ? `共享 · ${this.card.spaceName}` : this.card.spaceName)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                    .backgroundColor(MemoraTheme.BG_OVERLAY_FROST)
                    .borderRadius(MemoraTheme.RADIUS_PILL)
                }
                .width('100%')

                if (this.pushBannerTitle.length > 0) {
                  Column({ space: 2 }) {
                    Text(this.pushBannerTitle)
                      .fontSize(13)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(MemoraTheme.INK_PRIMARY)
                    Text(this.pushBannerBody)
                      .fontSize(12)
                      .fontColor(MemoraTheme.INK_SECONDARY)
                  }
                  .width('100%')
                  .alignItems(HorizontalAlign.Start)
                  .padding(14)
                  .borderRadius(16)
                  .backgroundColor(MemoraTheme.BG_OVERLAY_FROST)
                }
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 40 })
            }
            .width('100%')

            // Clean White Detail Sheet
            Column({ space: 16 }) {
              if (this.card.threadCount > 1) {
                Row({ space: 8 }) {
                  Button('最新 · 生效中')
                    .layoutWeight(1)
                    .height(34)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.activeThreadTab === 'latest' ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_SECONDARY)
                    .backgroundColor(this.activeThreadTab === 'latest' ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_SUBTLE)
                    .borderRadius(10)
                    .onClick(() => {
                      this.activeThreadTab = 'latest';
                    })
                  Button('旧通知 · 已被替代')
                    .layoutWeight(1)
                    .height(34)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.activeThreadTab === 'previous' ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_SECONDARY)
                    .backgroundColor(this.activeThreadTab === 'previous' ? MemoraTheme.INK_PRIMARY : MemoraTheme.BG_SUBTLE)
                    .borderRadius(10)
                    .onClick(() => {
                      this.activeThreadTab = 'previous';
                    })
                }
                .width('100%')
              }

              // Coral vertical bar + Large User Voice Quote
              Row({ space: 10 }) {
                Column()
                  .width(3.5)
                  .height(24)
                  .borderRadius(2)
                  .backgroundColor(MemoraTheme.ACCENT_CORAL)
                Text(this.card.userNote)
                  .fontSize(19)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                  .lineHeight(27)
                  .layoutWeight(1)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Divider().color(MemoraTheme.BORDER_HAIRLINE)

              if (this.card.location !== undefined) {
                Row() {
                  Text('位置')
                    .fontSize(14)
                    .fontColor(MemoraTheme.INK_MUTED)
                  Blank()
                  Text(
                    this.card.location.distanceMeters !== undefined
                      ? `${this.card.location.locationName} · ${this.card.location.distanceMeters}m`
                      : this.card.location.locationName
                  )
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                }
                .width('100%')
                .onClick(() => {
                  this.executeRealAction('导航');
                })

                Row() {
                  Text('地理围栏提醒')
                    .fontSize(14)
                    .fontColor(MemoraTheme.INK_MUTED)
                  Blank()
                  Row({ space: 6 }) {
                    Column()
                      .width(7)
                      .height(7)
                      .borderRadius(4)
                      .backgroundColor(this.geofenceEnabled ? MemoraTheme.ACCENT_MINT : MemoraTheme.INK_MUTED)
                    Text(this.geofenceEnabled ? '已开启' : '已关闭')
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.geofenceEnabled ? MemoraTheme.INK_PRIMARY : MemoraTheme.INK_MUTED)
                  }
                  .onClick(() => {
                    this.handleToggleGeofence();
                  })
                }
                .width('100%')
              }

              // Reminder Row (Clickable -> opens quick reminder sheet)
              Row() {
                Text('时间提醒')
                  .fontSize(14)
                  .fontColor(MemoraTheme.INK_MUTED)
                Blank()
                Text(`${this.activeReminderLabel} ›`)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(
                    this.activeReminderLabel === '尚未设置'
                      ? MemoraTheme.INK_SECONDARY
                      : MemoraTheme.ACCENT_CORAL
                  )
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .backgroundColor(
                    this.activeReminderLabel === '尚未设置'
                      ? MemoraTheme.BG_SUBTLE
                      : MemoraTheme.ACCENT_CORAL_SOFT
                  )
                  .borderRadius(MemoraTheme.RADIUS_PILL)
              }
              .width('100%')
              .onClick(() => {
                this.showReminderPicker = true;
              })
              .bindSheet($$this.showReminderPicker, this.ReminderSheetContent(), {
                detents: [SheetSize.MEDIUM],
                backgroundColor: MemoraTheme.BG_CARD,
                dragBar: true,
              })

              if (this.card.aiFields?.pickupOrVoucherCode !== undefined) {
                Row() {
                  Text('券码 / 取件码（点此复制）')
                    .fontSize(14)
                    .fontColor(MemoraTheme.INK_MUTED)
                  Blank()
                  Text(this.card.aiFields.pickupOrVoucherCode)
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                }
                .width('100%')
                .onClick(() => {
                  this.executeRealAction('复制');
                })
              }

              if (this.card.aiFields?.phoneNumber !== undefined) {
                Row() {
                  Text('预约电话（点此拨打）')
                    .fontSize(14)
                    .fontColor(MemoraTheme.INK_MUTED)
                  Blank()
                  Text(this.card.aiFields.phoneNumber)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                }
                .width('100%')
                .onClick(() => {
                  this.executeRealAction('拨号');
                })
              }

              if (this.card.privacy === 'local_only') {
                Row() {
                  Text('隐私保护')
                    .fontSize(14)
                    .fontColor(MemoraTheme.INK_MUTED)
                  Blank()
                  Text('仅存本机 · 不上传 AWS / 不推送')
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_SECONDARY)
                }
                .width('100%')
              }

              Column({ space: 8 }) {
                Row() {
                  Text('原图识别依据（OCR 原文）')
                    .fontSize(13)
                    .fontColor(MemoraTheme.INK_MUTED)
                  Blank()
                  Text(this.showOcrEvidence ? '收起' : '展开核对')
                    .fontSize(13)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                }
                .width('100%')
                .onClick(() => {
                  this.showOcrEvidence = !this.showOcrEvidence;
                })

                if (this.showOcrEvidence) {
                  Text(this.card.ocrText)
                    .fontSize(13)
                    .fontColor(MemoraTheme.INK_SECONDARY)
                    .lineHeight(20)
                    .width('100%')
                    .padding(12)
                    .borderRadius(12)
                    .backgroundColor(MemoraTheme.BG_CANVAS)
                }
              }
              .width('100%')
              .padding({ top: 4 })
            }
            .width('100%')
            .padding({ left: 20, right: 20, top: 22, bottom: 28 })
            .borderRadius({ topLeft: 24, topRight: 24 })
            .backgroundColor(MemoraTheme.BG_CARD)
            .margin({ top: -20 })
          }
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .backgroundColor(MemoraTheme.BG_CARD)

        // Pinned Bottom Action Bar (Real Native Map / Dial / Copy / Archive)
        Row({ space: 12 }) {
          Button(this.card.primaryActionLabel)
            .layoutWeight(1)
            .height(46)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_ON_DARK)
            .backgroundColor(MemoraTheme.INK_PRIMARY)
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .onClick(() => {
              this.executeRealAction(this.card!.primaryActionLabel);
            })

          Button(this.card.secondaryActionLabel)
            .layoutWeight(1)
            .height(46)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_PRIMARY)
            .backgroundColor(MemoraTheme.BG_CARD)
            .border({ width: 1, color: MemoraTheme.BORDER_STRONG })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .onClick(() => {
              this.executeRealAction(this.card!.secondaryActionLabel);
            })
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 12, bottom: 20 })
        .backgroundColor(MemoraTheme.BG_CARD)
        .border({ width: { top: 1 }, color: MemoraTheme.BORDER_HAIRLINE })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(MemoraTheme.BG_CARD)
  }
}
