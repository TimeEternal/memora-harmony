import { promptAction, router } from '@kit.ArkUI';
import { MemoryCard } from '../model/MemoraModels';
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
  @State activeThreadTab: string = 'latest'; // latest | previous
  @State showOcrEvidence: boolean = false;

  aboutToAppear(): void {
    const params: DetailRouteParams = (router.getParams() as DetailRouteParams) ?? {};
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    const targetId: string = params.memoryId ?? 'mem_yakiniku';
    const found: MemoryCard | undefined = repo.getMemoryById(targetId) ?? repo.getMemories()[0];
    this.card = found;
    this.geofenceEnabled = found?.location?.geofenceEnabled ?? false;
    this.pushBannerTitle = params.fromPushTitle ?? '';
    this.pushBannerBody = params.fromPushBody ?? '';
  }

  private handleToggleGeofence(): void {
    if (this.card === undefined) {
      return;
    }
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    this.geofenceEnabled = repo.toggleGeofence(this.card.memoryId);
    promptAction.showToast({
      message: this.geofenceEnabled ? '已开启到达附近自动推送' : '已关闭该记忆的地理围栏',
    });
  }

  private handlePrimaryAction(): void {
    if (this.card === undefined) {
      return;
    }
    promptAction.showToast({
      message: `执行行动：${this.card.primaryActionLabel}`,
    });
  }

  private handleSecondaryAction(): void {
    if (this.card === undefined) {
      return;
    }
    if (this.card.secondaryActionLabel.includes('归档') || this.card.secondaryActionLabel.includes('已')) {
      LocalMemoryRepository.getInstance().archiveMemory(this.card.memoryId);
      promptAction.showToast({ message: '已归档，首页已为你腾出空间' });
      router.back();
      return;
    }
    promptAction.showToast({
      message: `已触发：${this.card.secondaryActionLabel}`,
    });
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
        // Scrollable top visual hero + white detail sheet
        Scroll() {
          Column() {
            // Full-bleed edge-to-edge Hero Zone (Real picked photo OR crisp card hero)
            Stack({ alignContent: Alignment.TopStart }) {
              if (this.card.localImageUri.length > 0 && this.activeThreadTab === 'latest') {
                Image(this.card.localImageUri)
                  .width('100%')
                  .height(320)
                  .objectFit(ImageFit.Cover)
              } else {
                Column({ space: 8 }) {
                  Text(this.activeThreadTab === 'previous' ? '旧通知 · 已作废' : this.card.heroHeadline)
                    .fontSize(26)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.card.visualKind === 'photo_food' ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_PRIMARY)
                    .textAlign(TextAlign.Center)
                  Text(
                    this.activeThreadTab === 'previous'
                      ? (this.card.previousNoticeSummary ?? '历史版本留证')
                      : this.card.heroSubline
                  )
                    .fontSize(13)
                    .fontColor(this.card.visualKind === 'photo_food' ? '#E5E7EB' : MemoraTheme.INK_SECONDARY)
                    .textAlign(TextAlign.Center)
                    .padding({ left: 24, right: 24 })
                }
                .width('100%')
                .height(310)
                .backgroundColor(this.card.heroBgHex)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
              }

              // Top overlay: Back button + optional frosted HarmonyOS Push banner
              Column({ space: 10 }) {
                Row() {
                  Button('← 返回')
                    .height(32)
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
              .padding({ left: 16, right: 16, top: 14 })
            }
            .width('100%')

            // Clean White Detail Sheet (Overlapping hero top corners)
            Column({ space: 16 }) {
              // Thread Switcher if multiple screenshots are linked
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

              // Coral vertical bar + Large User Voice Quote (Signature Right Screen Element)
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

              // Location Context Row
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

                // Geofence Reminder Toggle Row
                Row() {
                  Text('地理围栏提醒')
                    .fontSize(14)
                    .fontColor(MemoraTheme.INK_MUTED)
                  Blank()
                  Row({ space: 6 }) {
                    Circle({ width: 7, height: 7 })
                      .fill(this.geofenceEnabled ? MemoraTheme.ACCENT_MINT : MemoraTheme.INK_MUTED)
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

              // Structured Voucher / Booking / Privacy Metadata
              if (this.card.urgencyBadge !== undefined) {
                Row() {
                  Text('行动时机')
                    .fontSize(14)
                    .fontColor(MemoraTheme.INK_MUTED)
                  Blank()
                  Text(this.card.urgencyBadge)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.ACCENT_CORAL)
                    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                    .backgroundColor(MemoraTheme.ACCENT_CORAL_SOFT)
                    .borderRadius(MemoraTheme.RADIUS_PILL)
                }
                .width('100%')
              }

              if (this.card.aiFields?.pickupOrVoucherCode !== undefined) {
                Row() {
                  Text('券码 / 取件码')
                    .fontSize(14)
                    .fontColor(MemoraTheme.INK_MUTED)
                  Blank()
                  Text(this.card.aiFields.pickupOrVoucherCode)
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                }
                .width('100%')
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

              // Expandable OCR Evidence Box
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

        // Pinned Bottom Action Bar (Carbon Black Primary Pill + Crisp Outline Secondary Pill)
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
              this.handlePrimaryAction();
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
              this.handleSecondaryAction();
            })
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 12, bottom: 18 })
        .backgroundColor(MemoraTheme.BG_CARD)
        .border({ width: { top: 1 }, color: MemoraTheme.BORDER_HAIRLINE })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(MemoraTheme.BG_CARD)
  }
}
