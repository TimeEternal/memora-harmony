import { common } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import {
  IBestActionSheet,
  IBestActionType,
  IBestDatePicker,
  IBestDatePickerResult,
  IBestDialogUtil,
  IBestSwitch,
  IBestToast,
} from '@ibestservices/ibest-ui';
import { MemoryPhotoImage } from '../components/MemoryPhotoImage';
import { MemoryCard } from '../model/MemoraModels';
import { NavAppOption } from '../services/harmony/GeoNavigationHelper';
import { NativeKitsService } from '../services/harmony/NativeKitsService';
import { TemporalResolver } from '../services/harmony/TemporalResolver';
import { TextHighlightSegment, TextSearchToolkit } from '../services/harmony/TextSearchToolkit';
import { LocalMemoryRepository } from '../services/storage/LocalMemoryRepository';
import { MemoraTheme } from '../theme/MemoraTheme';
import { MemoryFormatters } from '../utils/MemoryFormatters';

interface DetailRouteParams {
  memoryId?: string;
  fromPushTitle?: string;
  fromPushBody?: string;
  recallQuery?: string;
  recallPeerIds?: string[];
}

@Entry
@Component
struct MemoryDetailPage {
  @State card: MemoryCard | undefined = undefined;
  @State relatedCards: MemoryCard[] = [];
  @State recallPeerCards: MemoryCard[] = [];
  @State recallQueryText: string = '';
  @State pushBannerTitle: string = '';
  @State pushBannerBody: string = '';
  @State geofenceEnabled: boolean = false;
  @State activeThreadTab: string = 'latest';
  @State showOcrEvidence: boolean = false;
  @State showReminderPicker: boolean = false;
  @State showNavPickerSheet: boolean = false;
  @State showDeleteConfirmSheet: boolean = false;
  @State mapAppOptions: NavAppOption[] = [];
  @State activeReminderLabel: string = '';
  @State customReminderDate: string[] = ['2026', '12', '29'];
  @State showCustomDatePicker: boolean = false;

  aboutToAppear(): void {
    const rawParams: Object | undefined = router.getParams();
    const params: DetailRouteParams = rawParams !== undefined ? (rawParams as DetailRouteParams) : {};
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    const targetId: string = params.memoryId ?? 'mem_yakiniku';
    const found: MemoryCard | undefined = repo.getMemoryById(targetId) ?? repo.getMemories()[0];
    this.card = found;
    this.geofenceEnabled = found?.location?.geofenceEnabled ?? false;
    this.activeReminderLabel =
      found !== undefined
        ? (TemporalResolver.formatDynamicUrgencyBadge(found) ?? found.urgencyBadge ?? '尚未设置')
        : '尚未设置';
    const pickerSeedMs: number =
      found?.eventAt !== undefined && !isNaN(Date.parse(found.eventAt))
        ? Date.parse(found.eventAt)
        : Date.now() + 24 * 60 * 60 * 1000;
    const pickerSeedDate: Date = new Date(pickerSeedMs);
    const pad2: (n: number) => string = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
    this.customReminderDate = [
      `${pickerSeedDate.getFullYear()}`,
      pad2(pickerSeedDate.getMonth() + 1),
      pad2(pickerSeedDate.getDate()),
    ];
    this.pushBannerTitle = params.fromPushTitle ?? '';
    this.pushBannerBody = params.fromPushBody ?? '';
    this.recallQueryText = params.recallQuery ?? '';
    if (
      found !== undefined &&
      this.recallQueryText.length > 0 &&
      TextSearchToolkit.findMatchSpans(found.ocrText, this.recallQueryText).length > 0
    ) {
      this.showOcrEvidence = true;
    }
    const peers: MemoryCard[] = [];
    if (params.recallPeerIds !== undefined && params.recallPeerIds.length > 0) {
      for (let i: number = 0; i < params.recallPeerIds.length; i++) {
        const p: MemoryCard | undefined = repo.getMemoryById(params.recallPeerIds[i]);
        if (p !== undefined && p.memoryId !== found?.memoryId) {
          peers.push(p);
        }
      }
    }
    this.recallPeerCards = peers;
    this.loadRelatedMemories();
  }

  private loadRelatedMemories(): void {
    if (this.card === undefined) {
      this.relatedCards = [];
      return;
    }
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    const result: MemoryCard[] = [];
    const seen: Set<string> = new Set<string>();
    seen.add(this.card.memoryId);

    if (this.card.relatedMemoryIds !== undefined) {
      for (let i: number = 0; i < this.card.relatedMemoryIds.length; i++) {
        const rel: MemoryCard | undefined = repo.getMemoryById(this.card.relatedMemoryIds[i]);
        if (rel !== undefined && rel.lifecycle !== 'deleted' && !seen.has(rel.memoryId)) {
          seen.add(rel.memoryId);
          result.push(rel);
        }
      }
    }

    if (this.card.location !== undefined) {
      const nearby: MemoryCard[] = repo.findNearbyMemories(
        this.card.location.latitude,
        this.card.location.longitude,
        this.card.location.businessDistrict,
        this.card.memoryId
      );
      for (let i: number = 0; i < nearby.length; i++) {
        if (!seen.has(nearby[i].memoryId)) {
          seen.add(nearby[i].memoryId);
          result.push(nearby[i]);
        }
      }
    }
    this.relatedCards = result;
  }

  private getAbilityContext(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  private openNavAppChooser(): void {
    const apps: NavAppOption[] = NativeKitsService.getAvailableMapApps();
    this.mapAppOptions = apps;
    const actions: IBestActionType[] = [];
    for (let i: number = 0; i < apps.length; i++) {
      const opt: NavAppOption = apps[i];
      actions.push({
        name: opt.installed ? `${opt.name} · 已安装` : opt.name,
        subName: opt.subtitle,
        value: opt.id,
        color: MemoraTheme.INK_PRIMARY,
      });
    }
    actions.push({
      name: '复制目的地地址',
      subName: this.card?.location?.fullAddress ?? this.card?.location?.locationName ?? '粘贴到任意地图',
      value: '__copy_address__',
      color: MemoraTheme.ACCENT_MINT,
    });
    IBestActionSheet.show({
      customTitle: '选择地图导航',
      description: this.card?.location?.locationName ?? this.card?.title ?? '目的地',
      cancelText: '取消',
      radius: 24,
      actions,
      onSelect: async (index1: number) => {
        if (index1 < apps.length) {
          await this.launchSelectedMapApp(apps[index1]);
          return;
        }
        const addr: string =
          this.card?.location?.fullAddress ??
          this.card?.location?.locationName ??
          this.card?.title ??
          '';
        if (addr.length > 0) {
          await NativeKitsService.copyToClipboard(addr);
          IBestToast.show({ type: 'success', message: `已复制地址：${addr}` });
        }
      },
    });
  }

  private openDeleteConfirmDialog(): void {
    IBestDialogUtil.open({
      title: '确定要删除这条记忆吗？',
      message: '删除后将从首页和搜索结果中移除；如果只是已办结，建议用底部「标记完成」归档留底。',
      theme: 'round-button',
      showCancelButton: true,
      cancelButtonText: '取消',
      confirmButtonText: '确认删除',
      confirmButtonBgColor: MemoraTheme.ACCENT_CORAL,
      confirmButtonColor: MemoraTheme.INK_ON_DARK,
      dialogBorderRadius: 22,
      onConfirm: () => {
        if (this.card !== undefined) {
          LocalMemoryRepository.getInstance().deleteMemory(this.card.memoryId);
        }
        IBestToast.show({ type: 'success', message: '已删除该记忆' });
        router.back();
      },
    });
  }

  private async launchSelectedMapApp(option: NavAppOption): Promise<void> {
    if (this.card === undefined) {
      return;
    }
    this.showNavPickerSheet = false;
    const targetAddr: string =
      this.card.location?.locationName ?? this.card.location?.businessDistrict ?? this.card.title;
    const ok: boolean = await NativeKitsService.openSpecificMapApp(
      this.getAbilityContext(),
      option.id,
      targetAddr,
      this.card.location?.latitude,
      this.card.location?.longitude
    );
    if (!ok) {
      await NativeKitsService.copyToClipboard(this.card.location?.fullAddress ?? targetAddr);
      IBestToast.show({
        type: 'warning',
        message: `未检测到${option.name}，已复制地址「${targetAddr}」`,
      });
    }
  }

  private handleToggleGeofence(): void {
    if (this.card === undefined) {
      return;
    }
    const repo: LocalMemoryRepository = LocalMemoryRepository.getInstance();
    this.geofenceEnabled = repo.toggleGeofence(this.card.memoryId);
    IBestToast.show({
      type: this.geofenceEnabled ? 'success' : undefined,
      message: this.geofenceEnabled ? '已开启：到达附近自动提醒你' : '已关闭该记忆的地理围栏',
    });
  }

  private async executeRealAction(label: string): Promise<void> {
    if (this.card === undefined) {
      return;
    }

    if (label.includes('导航')) {
      this.openNavAppChooser();
      return;
    }

    if (label.includes('预约') || label.includes('拨号')) {
      const phone: string = this.card.aiFields?.phoneNumber ?? '';
      if (phone.trim().length === 0) {
        IBestToast.show({ type: 'warning', message: '未识别到可拨打的预约电话' });
        return;
      }
      const ok: boolean = await NativeKitsService.makePhoneCall(phone);
      if (!ok) {
        await NativeKitsService.copyToClipboard(phone);
        IBestToast.show({ type: 'success', message: `已复制预约电话：${phone}` });
      }
      return;
    }

    if (label.includes('复制')) {
      const codeText: string =
        this.card.aiFields?.pickupOrVoucherCode ?? `${this.card.title}\n备注：${this.card.userNote}`;
      await NativeKitsService.copyToClipboard(codeText);
      IBestToast.show({ type: 'success', message: `已复制：${codeText}` });
      return;
    }

    if (label.includes('提醒')) {
      this.showReminderPicker = true;
      return;
    }

    if (label.includes('完成') || label.includes('归档') || label.includes('已办') || label.includes('已用完') || label.includes('已下单')) {
      LocalMemoryRepository.getInstance().archiveMemory(this.card.memoryId);
      IBestToast.show({ type: 'success', message: '已标记完成并归档，仍可随时搜到' });
      router.back();
      return;
    }

    if (label.includes('删除')) {
      this.openDeleteConfirmDialog();
      return;
    }

    const shareText: string = `${this.card.title}\n备注：${this.card.userNote}${this.card.location ? `\n位置：${this.card.location.locationName}` : ''}`;
    await NativeKitsService.copyToClipboard(shareText);
    IBestToast.show({ type: 'success', message: '已复制记忆摘要，可直接粘贴发给好友' });
  }

  private setQuickReminder(label: string): void {
    let displayLabel: string = label;
    if (this.card !== undefined) {
      displayLabel = LocalMemoryRepository.getInstance().updateReminder(this.card.memoryId, label);
    }
    this.activeReminderLabel = displayLabel;
    this.showCustomDatePicker = false;
    this.showReminderPicker = false;
    IBestToast.show({ type: 'success', message: `已设定提醒：${displayLabel}` });
  }

  @Builder
  private NavPickerSheetContent() {
    Column({ space: 12 }) {
      // Centered Top Grabber Pill
      Row() {
        Column()
          .width(38)
          .height(4.5)
          .borderRadius(3)
          .backgroundColor('#DCD9D2')
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
      .justifyContent(FlexAlign.Center)

      // Destination summary header
      Row({ space: 10 }) {
        Column({ space: 3 }) {
          Text('选择地图导航')
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(MemoraTheme.INK_PRIMARY)
          Text(
            this.card?.location?.fullAddress ??
            this.card?.location?.locationName ??
            this.card?.title ??
            '目的地'
          )
            .fontSize(12.5)
            .fontColor(MemoraTheme.INK_SECONDARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (this.card?.location?.latitude !== undefined && this.card?.location?.longitude !== undefined) {
          Text('精确坐标')
            .fontSize(MemoraTheme.FONT_CAPTION)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.ACCENT_MINT)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .backgroundColor(MemoraTheme.ACCENT_MINT_SOFT)
        }
      }
      .width('100%')
      .padding({ bottom: 4 })

      // Map app choices
      Column({ space: 8 }) {
        ForEach(this.mapAppOptions, (opt: NavAppOption) => {
          Row({ space: 12 }) {
            Column() {
              Text(opt.name.slice(0, 1))
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.INK_ON_DARK)
            }
            .width(36)
            .height(36)
            .borderRadius(10)
            .backgroundColor(opt.badgeColor)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)

            Column({ space: 2 }) {
              Row({ space: 6 }) {
                Text(opt.name)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(MemoraTheme.INK_PRIMARY)
                if (opt.installed) {
                  Text('已安装')
                    .fontSize(MemoraTheme.FONT_CAPTION)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.ACCENT_MINT)
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .borderRadius(MemoraTheme.RADIUS_PILL)
                    .backgroundColor(MemoraTheme.ACCENT_MINT_SOFT)
                }
              }
              Text(opt.subtitle)
                .fontSize(12)
                .fontColor(MemoraTheme.INK_MUTED)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Text('›')
              .fontSize(18)
              .fontColor(MemoraTheme.INK_MUTED)
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 11, bottom: 11 })
          .borderRadius(14)
          .backgroundColor(MemoraTheme.BG_CANVAS)
          .onClick(() => {
            this.launchSelectedMapApp(opt);
          })
        }, (opt: NavAppOption) => opt.id)
      }
      .width('100%')

      // Copy Address Fallback Button
      Button('复制目的地地址')
        .width('100%')
        .height(44)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(MemoraTheme.INK_PRIMARY)
        .backgroundColor(MemoraTheme.BG_SUBTLE)
        .borderRadius(MemoraTheme.RADIUS_PILL)
        .onClick(async () => {
          const addr: string =
            this.card?.location?.fullAddress ??
            this.card?.location?.locationName ??
            this.card?.title ??
            '';
          if (addr.length > 0) {
            await NativeKitsService.copyToClipboard(addr);
            IBestToast.show({ type: 'success', message: `已复制地址：${addr}` });
          }
          this.showNavPickerSheet = false;
        })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 8, bottom: 26 })
    .backgroundColor(MemoraTheme.BG_CARD)
  }

  @Builder
  private DeleteConfirmSheetContent() {
    Column({ space: 14 }) {
      Column({ space: 4 }) {
        Text('确定要删除这条记忆吗？')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
        Text('删除后将从首页和搜索结果中移除；如果只是已办结，建议用底部「标记完成」归档留底。')
          .fontSize(12.5)
          .fontColor(MemoraTheme.INK_SECONDARY)
          .lineHeight(18)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')

      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.INK_PRIMARY)
          .backgroundColor(MemoraTheme.BG_SUBTLE)
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .onClick(() => {
            this.showDeleteConfirmSheet = false;
          })

        Button('确认删除')
          .layoutWeight(1)
          .height(44)
          .fontSize(14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.INK_ON_DARK)
          .backgroundColor(MemoraTheme.ACCENT_CORAL)
          .borderRadius(MemoraTheme.RADIUS_PILL)
          .onClick(() => {
            if (this.card !== undefined) {
              LocalMemoryRepository.getInstance().deleteMemory(this.card.memoryId);
            }
            this.showDeleteConfirmSheet = false;
            IBestToast.show({ type: 'success', message: '已删除该记忆' });
            router.back();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 22, right: 22, top: 10, bottom: 32 })
    .backgroundColor(MemoraTheme.BG_CARD)
  }

  @Builder
  private ReminderSheetContent() {
    Column({ space: 14 }) {
      // Centered Top Grabber Pill
      Row() {
        Column()
          .width(38)
          .height(4.5)
          .borderRadius(3)
          .backgroundColor('#DCD9D2')
      }
      .width('100%')
      .padding({ top: 2, bottom: 2 })
      .justifyContent(FlexAlign.Center)

      Row() {
        Text('什么时候提醒你？')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(MemoraTheme.INK_PRIMARY)
        Blank()
        Text(this.showCustomDatePicker ? '收起日历' : '自定义日期 ›')
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(MemoraTheme.ACCENT_MINT)
          .onClick(() => {
            this.showCustomDatePicker = !this.showCustomDatePicker;
          })
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(
          ['今晚 19:00', '明早 09:00', '提前 1 天 19:00', '本周末 10:00'],
          (opt: string) => {
            Text(opt)
              .fontSize(13)
              .fontWeight(this.activeReminderLabel === opt ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.activeReminderLabel === opt ? MemoraTheme.INK_ON_DARK : MemoraTheme.INK_PRIMARY)
              .padding({ left: 14, right: 14, top: 8, bottom: 8 })
              .margin({ right: 8, bottom: 8 })
              .borderRadius(MemoraTheme.RADIUS_PILL)
              .backgroundColor(this.activeReminderLabel === opt ? MemoraTheme.BG_OBSIDIAN : MemoraTheme.BG_CANVAS)
              .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
              .onClick(() => {
                this.setQuickReminder(opt);
              })
          },
          (opt: string) => opt
        )
      }
      .width('100%')

      IBestDatePicker({
        value: this.customReminderDate,
        title: '选择提醒日期',
        confirmText: '设为提醒',
        cancelText: '取消',
        showUnit: true,
        isShowDay: true,
        minDate: new Date(2026, 0, 1),
        maxDate: new Date(2030, 11, 31),
        selectedFontColor: MemoraTheme.INK_PRIMARY,
        radius: 16,
        onConfirm: (res: IBestDatePickerResult) => {
          const pickedLabel: string = `${res.dateStr} 09:00`;
          this.setQuickReminder(pickedLabel);
        },
        onCancel: () => {
          this.showReminderPicker = false;
        },
      })
    }
    .width('100%')
    .padding({ left: 22, right: 22, top: 10, bottom: 32 })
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
              if (this.activeThreadTab === 'latest' && MemoryFormatters.hasCardPhoto(this.card)) {
                MemoryPhotoImage({
                  card: this.card,
                  imgWidth: '100%',
                  imgHeight: 330,
                })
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

              // Top overlay: Back button + Space pill + Subtle Delete pill + Optional Frosted Push Banner
              Column({ space: 10 }) {
                Row({ space: 8 }) {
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
                  Button('删除')
                    .height(32)
                    .fontSize(12)
                    .fontColor(MemoraTheme.ACCENT_CORAL)
                    .backgroundColor(MemoraTheme.BG_OVERLAY_FROST)
                    .borderRadius(MemoraTheme.RADIUS_PILL)
                    .onClick(() => {
                      this.openDeleteConfirmDialog();
                    })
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

              // Motivation Tag & Image Source Pill Row
              if (this.card.motivationTag !== undefined || this.card.imageSourceLabel !== undefined) {
                Row({ space: 8 }) {
                  if (this.card.motivationTag !== undefined && this.card.motivationTag.length > 0) {
                    Text(`动机 · ${this.card.motivationTag}`)
                      .fontSize(MemoraTheme.FONT_CAPTION)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(MemoraTheme.ACCENT_VIOLET)
                      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                      .borderRadius(MemoraTheme.RADIUS_PILL)
                      .backgroundColor(MemoraTheme.ACCENT_VIOLET_SOFT)
                  }
                  if (this.card.imageSourceLabel !== undefined && this.card.imageSourceLabel.length > 0) {
                    Text(this.card.imageSourceLabel)
                      .fontSize(MemoraTheme.FONT_CAPTION)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(MemoraTheme.INK_SECONDARY)
                      .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                      .borderRadius(MemoraTheme.RADIUS_PILL)
                      .backgroundColor(MemoraTheme.BG_SUBTLE)
                  }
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

              // Location Card with Photo EXIF Provenance & Tap -> Multi-App Map Picker
              if (this.card.location !== undefined) {
                Column({ space: 8 }) {
                  Row() {
                    Row({ space: 6 }) {
                      Text('关联位置')
                        .fontSize(14)
                        .fontColor(MemoraTheme.INK_MUTED)
                      Text(MemoryFormatters.getLocationSourceLabel(this.card.location))
                        .fontSize(MemoraTheme.FONT_CAPTION)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(
                          this.card.location.source === 'photo_exif'
                            ? MemoraTheme.ACCENT_MINT
                            : MemoraTheme.INK_SECONDARY
                        )
                        .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                        .borderRadius(MemoraTheme.RADIUS_PILL)
                        .backgroundColor(
                          this.card.location.source === 'photo_exif'
                            ? MemoraTheme.ACCENT_MINT_SOFT
                            : MemoraTheme.BG_SUBTLE
                        )
                    }
                    Blank()
                    Text('选择导航 ›')
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(MemoraTheme.INK_PRIMARY)
                  }
                  .width('100%')

                  Row({ space: 8 }) {
                    Column({ space: 3 }) {
                      Text(
                        this.card.location.distanceMeters !== undefined
                          ? `${this.card.location.locationName} · ${MemoryFormatters.formatDistance(this.card.location.distanceMeters)}`
                          : this.card.location.locationName
                      )
                        .fontSize(15)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(MemoraTheme.INK_PRIMARY)
                      if (this.card.location.fullAddress !== undefined && this.card.location.fullAddress.length > 0) {
                        Text(this.card.location.fullAddress)
                          .fontSize(12)
                          .fontColor(MemoraTheme.INK_MUTED)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                      }
                      if (this.card.capturedTimeLabel !== undefined || this.card.location.photoTakenAt !== undefined) {
                        Text(`照片拍摄时间：${this.card.capturedTimeLabel ?? this.card.location.photoTakenAt}`)
                          .fontSize(MemoraTheme.FONT_CAPTION)
                          .fontColor(MemoraTheme.INK_SECONDARY)
                      }
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                  }
                  .width('100%')
                  .padding(12)
                  .borderRadius(12)
                  .backgroundColor(MemoraTheme.BG_CANVAS)
                }
                .width('100%')
                .onClick(() => {
                  this.openNavAppChooser();
                })

                Row() {
                  Column({ space: 2 }) {
                    Text('地理围栏提醒')
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(MemoraTheme.INK_PRIMARY)
                    Text(this.geofenceEnabled ? '到达附近自动提醒你' : '已关闭')
                      .fontSize(MemoraTheme.FONT_CAPTION)
                      .fontColor(this.geofenceEnabled ? MemoraTheme.ACCENT_MINT : MemoraTheme.INK_MUTED)
                  }
                  .alignItems(HorizontalAlign.Start)
                  Blank()
                  IBestSwitch({
                    value: this.geofenceEnabled,
                    activeColor: MemoraTheme.ACCENT_MINT,
                    inactiveColor: MemoraTheme.BORDER_STRONG,
                    switchSize: 22,
                    onChange: (val: boolean | string | number) => {
                      const nextOn: boolean = val === true;
                      if (nextOn !== this.geofenceEnabled) {
                        this.handleToggleGeofence();
                      }
                    },
                  })
                }
                .width('100%')
              }

              // Concrete Event Timestamp Row (real resolved calendar time)
              if (this.card.eventAt !== undefined && this.card.eventAt.length > 0) {
                Row() {
                  Text('事件时间')
                    .fontSize(14)
                    .fontColor(MemoraTheme.INK_MUTED)
                  Blank()
                  Text(TemporalResolver.formatFullEventDate(this.card.eventAt))
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                }
                .width('100%')
              }

              // Photo Shooting Time Row (when no location card exists, still surface EXIF time!)
              if (
                this.card.location === undefined &&
                (this.card.capturedTimeLabel !== undefined || this.card.capturedAt !== undefined)
              ) {
                Row() {
                  Text('照片拍摄时间')
                    .fontSize(14)
                    .fontColor(MemoraTheme.INK_MUTED)
                  Blank()
                  Text(this.card.capturedTimeLabel ?? this.card.capturedAt ?? '')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_PRIMARY)
                }
                .width('100%')
              }

              // Nearby / Auto-Associated Related Memories Section
              if (this.relatedCards.length > 0) {
                Column({ space: 8 }) {
                  Text(`附近关联记忆 (${this.relatedCards.length})`)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(MemoraTheme.INK_MUTED)
                    .width('100%')

                  ForEach(this.relatedCards, (rel: MemoryCard) => {
                    Row({ space: 10 }) {
                      Column()
                        .width(6)
                        .height(28)
                        .borderRadius(3)
                        .backgroundColor(MemoraTheme.ACCENT_MINT)
                      Column({ space: 2 }) {
                        Text(rel.title)
                          .fontSize(14)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(MemoraTheme.INK_PRIMARY)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                        Text(`${rel.location?.locationName ?? rel.spaceName} · ${rel.updatedAtLabel}`)
                          .fontSize(MemoraTheme.FONT_CAPTION)
                          .fontColor(MemoraTheme.INK_MUTED)
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)
                      Text('查看 ›')
                        .fontSize(12.5)
                        .fontColor(MemoraTheme.INK_SECONDARY)
                    }
                    .width('100%')
                    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                    .borderRadius(12)
                    .backgroundColor(MemoraTheme.BG_CANVAS)
                    .onClick(() => {
                      router.pushUrl({
                        url: 'pages/MemoryDetailPage',
                        params: { memoryId: rel.memoryId },
                      });
                    })
                  }, (rel: MemoryCard) => rel.memoryId)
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
                detents: [SheetSize.FIT_CONTENT],
                showClose: false,
                backgroundColor: MemoraTheme.BG_CARD,
                dragBar: false,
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
                  if (this.recallQueryText.length > 0) {
                    Text() {
                      ForEach(
                        TextSearchToolkit.splitHighlightSegments(this.card.ocrText, this.recallQueryText),
                        (seg: TextHighlightSegment) => {
                          Span(seg.text)
                            .fontColor(seg.highlighted ? MemoraTheme.ACCENT_CORAL : MemoraTheme.INK_SECONDARY)
                            .fontWeight(seg.highlighted ? FontWeight.Bold : FontWeight.Normal)
                        },
                        (seg: TextHighlightSegment, idx: number) => `${idx}_${seg.highlighted}_${seg.text}`
                      )
                    }
                    .fontSize(13)
                    .lineHeight(20)
                    .width('100%')
                    .padding(12)
                    .borderRadius(12)
                    .backgroundColor(MemoraTheme.BG_CANVAS)
                  } else {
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
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .backgroundColor(MemoraTheme.BG_CARD)

        // Mini-Dock: Other Ranked Recall Candidates (when entered via Siri Orb voice ASK)
        if (this.recallPeerCards.length > 0) {
          Column({ space: 6 }) {
            Row({ space: 6 }) {
              Text('✦ 其他相关记忆')
                .fontSize(MemoraTheme.FONT_CAPTION)
                .fontWeight(FontWeight.Bold)
                .fontColor(MemoraTheme.ACCENT_VIOLET)
              if (this.recallQueryText.length > 0) {
                Text(`“${this.recallQueryText}”`)
                  .fontSize(MemoraTheme.FONT_CAPTION)
                  .fontColor(MemoraTheme.INK_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
              }
            }
            .width('100%')

            Scroll() {
              Row({ space: 8 }) {
                ForEach(this.recallPeerCards, (peer: MemoryCard) => {
                  Row({ space: 8 }) {
                    if (MemoryFormatters.hasCardPhoto(peer)) {
                      MemoryPhotoImage({
                        card: peer,
                        imgWidth: 34,
                        imgHeight: 34,
                        imgRadius: 8,
                      })
                    } else {
                      Column() {
                        Text(MemoryFormatters.getCardBadgeTitle(peer))
                          .fontSize(MemoraTheme.FONT_CAPTION)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(peer.heroAccentHex)
                      }
                      .width(34)
                      .height(34)
                      .borderRadius(8)
                      .backgroundColor(peer.heroBgHex)
                      .border({ width: 0.5, color: '#14000000' })
                      .justifyContent(FlexAlign.Center)
                      .alignItems(HorizontalAlign.Center)
                    }

                    Column({ space: 2 }) {
                      Text(peer.title)
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(MemoraTheme.INK_PRIMARY)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .constraintSize({ maxWidth: 132 })
                      Text(peer.location?.locationName ?? peer.spaceName)
                        .fontSize(MemoraTheme.FONT_CAPTION)
                        .fontColor(MemoraTheme.INK_MUTED)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .constraintSize({ maxWidth: 132 })
                    }
                    .alignItems(HorizontalAlign.Start)
                  }
                  .padding({ left: 8, right: 10, top: 6, bottom: 6 })
                  .borderRadius(12)
                  .backgroundColor(MemoraTheme.BG_CANVAS)
                  .border({ width: 0.5, color: MemoraTheme.BORDER_HAIRLINE })
                  .onClick(() => {
                    const currentId: string = this.card?.memoryId ?? '';
                    const nextPeers: MemoryCard[] = this.recallPeerCards.filter(
                      (c: MemoryCard) => c.memoryId !== peer.memoryId
                    );
                    if (this.card !== undefined) {
                      nextPeers.push(this.card);
                    }
                    this.card = peer;
                    this.activeThreadTab = 'latest';
                    this.showOcrEvidence = false;
                    this.geofenceEnabled = peer.location?.geofenceEnabled ?? false;
                    this.activeReminderLabel =
                      TemporalResolver.formatDynamicUrgencyBadge(peer) ?? peer.urgencyBadge ?? '尚未设置';
                    this.recallPeerCards = nextPeers;
                    if (currentId.length > 0) {
                      this.loadRelatedMemories();
                    }
                  })
                }, (peer: MemoryCard) => peer.memoryId)
              }
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .backgroundColor('#FAFAFF')
          .border({ width: { top: 0.5 }, color: '#E9E5FF' })
        }

        // Pinned Bottom Action Bar: ALWAYS Unified [Primary Action (去导航/复制码/设提醒)] + [标记完成]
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
              if (this.card !== undefined) {
                this.executeRealAction(this.card.primaryActionLabel);
              }
            })
            .bindSheet($$this.showNavPickerSheet, this.NavPickerSheetContent(), {
              detents: [SheetSize.FIT_CONTENT],
              preferType: SheetType.BOTTOM,
              showClose: false,
              backgroundColor: MemoraTheme.BG_CARD,
              dragBar: false,
            })

          Button('标记完成')
            .layoutWeight(1)
            .height(46)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(MemoraTheme.INK_PRIMARY)
            .backgroundColor(MemoraTheme.BG_CARD)
            .border({ width: 1, color: MemoraTheme.BORDER_STRONG })
            .borderRadius(MemoraTheme.RADIUS_PILL)
            .onClick(() => {
              this.executeRealAction('标记完成');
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
