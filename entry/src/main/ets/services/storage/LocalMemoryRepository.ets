import {
  CardVisualKind,
  FeedFilterConst,
  LocationContext,
  MemoryCard,
  MemoryLifecycleConst,
  MemoryPrivacyConst,
  SpaceItem,
} from '../../model/MemoraModels';
import { AiCaptureDraft, ContextEngineService } from '../harmony/ContextEngineService';
import { CompiledMemoryDoc, MemorySearchIndex } from '../harmony/MemoryRecallEngine';
import { NativeKitsService } from '../harmony/NativeKitsService';
import { ResolvedTemporalEvent, TemporalResolver } from '../harmony/TemporalResolver';
import {
  ParsedSearchQuery,
  PinyinMatchResult,
  TextSearchToolkit,
} from '../harmony/TextSearchToolkit';

export const PIPELINE_OCR: number = 1;
export const PIPELINE_AI_ENRICH: number = 2;
export const PIPELINE_GEO: number = 4;
export const PIPELINE_SYNC: number = 8;

const HOUR_MS: number = 60 * 60 * 1000;
const SWEEP_THROTTLE_MS: number = 1000;

export interface MemoryUsageStat {
  opens: number;
  lastUsedMs: number;
}

export interface MemoryPipelineState {
  todoMask: number;
  failedMask: number;
  retryAfterMs: number;
  baseVersion: number;
}

/**
 * Local-First prototype repository backing the Xiaohongshu x Dewu 2-column masonry feed
 * and flagship Spaces hub. Includes Frecency tracking and bitmask pipeline state guards.
 */
export class LocalMemoryRepository {
  private static instance: LocalMemoryRepository | null = null;
  private spaces: SpaceItem[] = [];
  private memories: MemoryCard[] = [];
  private lastSweepAtMs: number = 0;
  private usageStats: Map<string, MemoryUsageStat> = new Map<string, MemoryUsageStat>();
  private pipelineStates: Map<string, MemoryPipelineState> = new Map<string, MemoryPipelineState>();

  private constructor() {
    this.seedPrototypeData();
  }

  static getInstance(): LocalMemoryRepository {
    if (LocalMemoryRepository.instance === null) {
      LocalMemoryRepository.instance = new LocalMemoryRepository();
    }
    return LocalMemoryRepository.instance;
  }

  private seedPrototypeData(): void {
    const seedNowMs: number = Date.now();
    const noticeTemporal: ResolvedTemporalEvent = TemporalResolver.resolveFromText('下周一 10:00', seedNowMs);
    const noticeDateStr: string = noticeTemporal.eventAt !== undefined
      ? TemporalResolver.formatCompactDateOnly(noticeTemporal.eventAt, seedNowMs)
      : '1月4日';
    const noticeShortStr: string = noticeTemporal.eventAt !== undefined
      ? TemporalResolver.formatShortEventDate(noticeTemporal.eventAt, seedNowMs)
      : '1月4日 10:00';
    const voucherTemporal: ResolvedTemporalEvent = TemporalResolver.resolveFromText('12月31日前有效', seedNowMs);
    const voucherRemind: ResolvedTemporalEvent = TemporalResolver.resolveFromText(
      '提前1天',
      seedNowMs,
      voucherTemporal.eventAt
    );

    this.spaces = [
      {
        spaceId: 'space_personal',
        ownerId: 'me',
        name: '我的拾忆',
        spaceType: 'personal',
        memberCount: 1,
        syncVersion: 1,
      },
      {
        spaceId: 'space_dining',
        ownerId: 'me',
        name: '周末聚餐',
        spaceType: 'shared',
        memberCount: 2,
        inviteCode: 'MEMORA88',
        syncVersion: 2,
      },
      {
        spaceId: 'space_home',
        ownerId: 'me',
        name: '新家装修',
        spaceType: 'shared',
        memberCount: 2,
        inviteCode: 'HOME2026',
        syncVersion: 3,
      },
    ];

    this.memories = [
      {
        memoryId: 'mem_yakiniku',
        spaceId: 'space_dining',
        spaceName: '周末聚餐',
        isSharedSpace: true,
        threadCount: 1,
        privacy: 'cloud',
        lifecycle: 'active',
        category: 'dining',
        visualKind: 'photo_food',
        heroHeight: 168,
        heroBgHex: '#2B1F1B',
        heroAccentHex: '#D97757',
        heroHeadline: '炭火烧肉 · 靠窗包间',
        heroSubline: '西湖大道88号 · 营业至22:00',
        title: '湖边炭火烧肉 · 带爸妈去有包间',
        userNote: '带爸妈去，有靠窗包间，周末要早点占位',
        localImageUri: '',
        ocrText: '湖边炭火烧肉 西湖大道88号 靠窗包间 无低消 预约电话 0571-87654321',
        location: {
          locationName: '西湖大道88号',
          businessDistrict: '西湖商圈',
          fullAddress: '浙江省杭州市上城区西湖大道88号',
          latitude: 30.2512,
          longitude: 120.1684,
          source: 'photo_exif',
          geofenceRadiusMeters: 500,
          geofenceEnabled: true,
          distanceMeters: 380,
        },
        relatedMemoryIds: ['mem_voucher'],
        aiFields: {
          phoneNumber: '0571-87654321',
          implicitTags: ['烤肉', '聚餐', '家庭聚餐', '西湖'],
        },
        primaryActionLabel: '去导航',
        secondaryActionLabel: '标记完成',
        syncVersion: 10,
        updatedAtLabel: '昨天',
      },
      {
        memoryId: 'mem_voucher',
        spaceId: 'space_personal',
        spaceName: '我的拾忆',
        isSharedSpace: false,
        threadCount: 1,
        privacy: 'cloud',
        lifecycle: 'active',
        category: 'coupon',
        visualKind: 'voucher',
        heroHeight: 132,
        heroBgHex: '#F3F4F7',
        heroAccentHex: '#141414',
        heroHeadline: '¥198',
        heroSubline: '湖畔双人餐 · 券码 8842-9910',
        title: '湖畔双人餐券 · 提前1天预约',
        userNote: '周中下班后去，周末不可用',
        localImageUri: '',
        ocrText: '湖畔双人炭火烧肉套餐 原价398 实付198元 12月31日前有效 至少提前1天电话预约 周末不可用',
        urgencyBadge: '剩2天预约',
        createdAtMs: seedNowMs - 6 * HOUR_MS,
        eventAt: voucherTemporal.eventAt,
        remindAt: voucherRemind.remindAt ?? voucherTemporal.remindAt,
        expireArchiveAt: voucherTemporal.expireArchiveAt,
        eventTimeRaw: '12月31日前有效',
        location: {
          locationName: '西湖湖滨银泰',
          businessDistrict: '西湖商圈',
          fullAddress: '浙江省杭州市上城区延安路258号湖滨银泰in77',
          latitude: 30.2554,
          longitude: 120.1636,
          source: 'inferred',
          geofenceRadiusMeters: 500,
          geofenceEnabled: true,
          distanceMeters: 520,
        },
        relatedMemoryIds: ['mem_yakiniku'],
        aiFields: {
          expiryDate: '12-31',
          expiryYearConfirmed: false,
          bookingDeadline: '至少提前1天预约',
          eventAt: voucherTemporal.eventAt,
          remindAt: voucherRemind.remindAt ?? voucherTemporal.remindAt,
          expireArchiveAt: voucherTemporal.expireArchiveAt,
          amountPaid: '198元',
          pickupOrVoucherCode: '8842-9910',
          phoneNumber: '0571-88881234',
        },
        primaryActionLabel: '复制码',
        secondaryActionLabel: '标记完成',
        syncVersion: 11,
        updatedAtLabel: '今天',
      },
      {
        memoryId: 'mem_desk',
        spaceId: 'space_home',
        spaceName: '新家装修',
        isSharedSpace: true,
        threadCount: 1,
        privacy: 'cloud',
        lifecycle: 'active',
        category: 'reference',
        visualKind: 'photo_desk',
        heroHeight: 158,
        heroBgHex: '#EAE3D8',
        heroAccentHex: '#8A6F4E',
        heroHeadline: '胡桃原木书桌',
        heroSubline: '1.6m · 黑色哑光桌腿',
        title: '书房原木书桌 · 老板说打9折',
        userNote: '书房想买的桌子，周末带尺子再量一次尺寸',
        localImageUri: '',
        ocrText: '浅色胡桃木纹外观 书桌 黑色桌腿（推测标签）',
        location: {
          locationName: '第六空间家居馆 B2',
          businessDistrict: '城北家居商圈',
          fullAddress: '浙江省杭州市拱墅区秋涛北路第六空间家居馆',
          latitude: 30.2896,
          longitude: 120.2015,
          source: 'photo_exif',
          geofenceRadiusMeters: 500,
          geofenceEnabled: true,
        },
        primaryActionLabel: '去导航',
        secondaryActionLabel: '标记完成',
        syncVersion: 12,
        updatedAtLabel: '周三',
      },
      {
        memoryId: 'mem_notice',
        spaceId: 'space_personal',
        spaceName: '我的拾忆',
        isSharedSpace: false,
        threadId: 'thread_property_docs',
        threadCount: 2,
        previousNoticeSummary: '旧通知（12/14）：原定周五 17:00 前提交装修备案材料至3楼，已被新通知替代。',
        privacy: 'cloud',
        lifecycle: 'active',
        category: 'notice',
        visualKind: 'notice_stack',
        heroHeight: 136,
        heroBgHex: '#EEF1F6',
        heroAccentHex: '#3B4252',
        heroHeadline: `改至 ${noticeShortStr}`,
        heroSubline: '地点3楼不变 · 旧提醒已自动取消',
        title: `物业材料提交改至 ${noticeDateStr}`,
        userNote: '群里刚改期，不用周五请假去交了',
        localImageUri: '',
        ocrText: `各位业主，原定周五提交的装修备案材料改至${noticeShortStr}，地点3楼物业中心不变。`,
        createdAtMs: seedNowMs - 24 * HOUR_MS,
        eventAt: noticeTemporal.eventAt,
        remindAt: noticeTemporal.remindAt,
        expireArchiveAt: noticeTemporal.expireArchiveAt,
        eventTimeRaw: '下周一 10:00',
        aiFields: {
          eventAt: noticeTemporal.eventAt,
          remindAt: noticeTemporal.remindAt,
          expireArchiveAt: noticeTemporal.expireArchiveAt,
        },
        location: {
          locationName: '小区3楼物业中心',
          businessDistrict: '小区附近',
          source: 'inferred',
          geofenceRadiusMeters: 300,
          geofenceEnabled: false,
        },
        primaryActionLabel: '设提醒',
        secondaryActionLabel: '标记完成',
        syncVersion: 13,
        updatedAtLabel: '周四',
      },
      {
        memoryId: 'mem_pickup',
        spaceId: 'space_personal',
        spaceName: '我的拾忆',
        isSharedSpace: false,
        threadCount: 1,
        privacy: 'cloud',
        lifecycle: 'temp',
        category: 'pickup',
        visualKind: 'pickup_code',
        heroHeight: 118,
        heroBgHex: '#EFF6FF',
        heroAccentHex: '#1D4ED8',
        heroHeadline: '2-3-184',
        heroSubline: '清风苑南门菜鸟驿站',
        title: '菜鸟驿站取件码 · 2-3-184',
        userNote: '下班路过南门顺手取走，取完自动归档',
        localImageUri: '',
        ocrText: '【菜鸟驿站】包裹已到达清风苑南门驿站，凭取件码 2-3-184 领取。',
        location: {
          locationName: '清风苑南门驿站',
          businessDistrict: '小区附近',
          source: 'inferred',
          geofenceRadiusMeters: 150,
          geofenceEnabled: true,
          distanceMeters: 90,
        },
        aiFields: {
          pickupOrVoucherCode: '2-3-184',
        },
        primaryActionLabel: '复制码',
        secondaryActionLabel: '标记完成',
        syncVersion: 14,
        createdAtMs: seedNowMs - 2 * HOUR_MS,
        expireArchiveAt: new Date(seedNowMs + 3 * 24 * HOUR_MS).toISOString(),
        updatedAtLabel: '2小时前',
      },
      {
        memoryId: 'mem_idcard',
        spaceId: 'space_personal',
        spaceName: '我的拾忆',
        isSharedSpace: false,
        threadCount: 1,
        privacy: 'local_only',
        lifecycle: 'active',
        category: 'reference',
        visualKind: 'private_id',
        heroHeight: 118,
        heroBgHex: '#F3F4F6',
        heroAccentHex: '#52525B',
        heroHeadline: '仅存本机 · 不上云',
        heroSubline: '端侧敏感拦截已保护',
        title: '个人身份证正面（宽带办理）',
        userNote: '办宽带临时核验用，禁止上传云端',
        localImageUri: '',
        ocrText: '居民身份证正面（敏感图仅留本机加密存储）',
        primaryActionLabel: '复制摘要',
        secondaryActionLabel: '标记完成',
        syncVersion: 15,
        updatedAtLabel: '周一',
      },
    ];
    this.sweepExpiredMemories(seedNowMs);
  }

  /**
   * Auto-archives expired temporary/past-event memories and refreshes live countdown
   * badges against `nowMs` so no card stays stuck showing a stale relative phrase.
   */
  sweepExpiredMemories(nowMs: number = Date.now()): number {
    this.lastSweepAtMs = nowMs;
    let archivedCount: number = 0;
    for (let i: number = 0; i < this.memories.length; i++) {
      const m: MemoryCard = this.memories[i];
      if (
        m.lifecycle === MemoryLifecycleConst.DELETED ||
        m.lifecycle === MemoryLifecycleConst.ARCHIVED
      ) {
        continue;
      }
      if (TemporalResolver.isExpired(m, nowMs)) {
        m.lifecycle = MemoryLifecycleConst.ARCHIVED;
        m.urgencyBadge = undefined;
        m.syncVersion = nowMs;
        this.touchSpaceVersion(m.spaceId);
        archivedCount += 1;
        continue;
      }
      if (m.eventAt !== undefined || m.remindAt !== undefined) {
        m.urgencyBadge = TemporalResolver.formatDynamicUrgencyBadge(m, nowMs);
      }
    }
    return archivedCount;
  }

  private ensureSwept(nowMs: number = Date.now()): void {
    if (nowMs - this.lastSweepAtMs >= SWEEP_THROTTLE_MS) {
      this.sweepExpiredMemories(nowMs);
    }
  }

  matchesFeedFilter(
    card: MemoryCard,
    tab: string,
    filterPill: string,
    spaceIdFilter: string = ''
  ): boolean {
    if (spaceIdFilter.length > 0 && card.spaceId !== spaceIdFilter) {
      return false;
    }
    if (tab === 'shared' && !card.isSharedSpace) {
      return false;
    }
    if (tab === 'now') {
      const isContextual: boolean =
        (card.location !== undefined && card.location.geofenceEnabled) ||
        (card.urgencyBadge !== undefined && card.urgencyBadge.length > 0);
      if (!isContextual) {
        return false;
      }
    }
    if (filterPill === FeedFilterConst.NEARBY) {
      return card.location !== undefined && card.location.geofenceEnabled;
    }
    if (filterPill === FeedFilterConst.BOOKING) {
      return card.urgencyBadge !== undefined && card.urgencyBadge.length > 0;
    }
    if (filterPill === FeedFilterConst.DINING) {
      return card.category === 'dining';
    }
    if (filterPill === FeedFilterConst.PICKUP) {
      return card.category === 'pickup';
    }
    if (filterPill === FeedFilterConst.PRIVATE) {
      return card.privacy === MemoryPrivacyConst.LOCAL_ONLY;
    }
    return true;
  }

  getSpaces(): SpaceItem[] {
    return this.spaces.slice();
  }

  mergeCloudSpaces(cloudSpaces: SpaceItem[]): void {
    if (cloudSpaces.length === 0) {
      return;
    }
    const map: Map<string, SpaceItem> = new Map<string, SpaceItem>();
    for (let i: number = 0; i < cloudSpaces.length; i++) {
      map.set(cloudSpaces[i].spaceId, cloudSpaces[i]);
    }
    for (let i: number = 0; i < this.spaces.length; i++) {
      if (!map.has(this.spaces[i].spaceId)) {
        map.set(this.spaces[i].spaceId, this.spaces[i]);
      }
    }
    this.spaces = Array.from(map.values());
  }

  addSpace(sp: SpaceItem): void {
    const exists: boolean = this.spaces.some((s: SpaceItem) => s.spaceId === sp.spaceId);
    if (!exists) {
      this.spaces.unshift(sp);
    }
  }

  getMemories(): MemoryCard[] {
    return this.memories.filter((m: MemoryCard) => m.lifecycle !== 'deleted');
  }

  getActiveMemories(): MemoryCard[] {
    this.ensureSwept();
    return this.memories.filter(
      (m: MemoryCard) =>
        m.lifecycle !== MemoryLifecycleConst.DELETED &&
        m.lifecycle !== MemoryLifecycleConst.ARCHIVED
    );
  }

  getMemoryById(memoryId: string): MemoryCard | undefined {
    return this.memories.find((m: MemoryCard) => m.memoryId === memoryId);
  }

  getSpaceMemoryCount(spaceId: string): number {
    return this.getActiveMemories().filter((m: MemoryCard) => m.spaceId === spaceId).length;
  }

  private touchSpaceVersion(spaceId: string): void {
    const sp: SpaceItem | undefined = this.spaces.find((s: SpaceItem) => s.spaceId === spaceId);
    if (sp !== undefined) {
      sp.syncVersion = Date.now();
    }
  }

  private linkBidirectional(cardA: MemoryCard, cardB: MemoryCard): void {
    if (cardA.memoryId === cardB.memoryId) {
      return;
    }
    if (cardA.relatedMemoryIds === undefined) {
      cardA.relatedMemoryIds = [cardB.memoryId];
    } else if (!cardA.relatedMemoryIds.includes(cardB.memoryId)) {
      cardA.relatedMemoryIds.unshift(cardB.memoryId);
    }
    if (cardB.relatedMemoryIds === undefined) {
      cardB.relatedMemoryIds = [cardA.memoryId];
    } else if (!cardB.relatedMemoryIds.includes(cardA.memoryId)) {
      cardB.relatedMemoryIds.unshift(cardA.memoryId);
    }
  }

  getSpaceCoverCard(spaceId: string): MemoryCard | undefined {
    const list: MemoryCard[] = this.getActiveMemories().filter(
      (m: MemoryCard) => m.spaceId === spaceId
    );
    const withPhoto: MemoryCard | undefined = list.find(
      (m: MemoryCard) =>
        m.localImageUri.length > 0 ||
        (m.remoteImageUrl !== undefined && m.remoteImageUrl.length > 0) ||
        m.visualKind === 'photo_food' ||
        m.visualKind === 'photo_desk'
    );
    return withPhoto ?? list[0];
  }

  getLocatedMemoryCount(): number {
    return this.getActiveMemories().filter((m: MemoryCard) => m.location !== undefined).length;
  }

  getPrivateMemoryCount(): number {
    return this.getActiveMemories().filter((m: MemoryCard) => m.privacy === 'local_only').length;
  }

  /**
   * Recompute dynamic distances against current GPS so cards reflect real proximity.
   */
  updateDistancesAgainstGps(userLat: number, userLng: number): void {
    for (let i: number = 0; i < this.memories.length; i++) {
      const loc: LocationContext | undefined = this.memories[i].location;
      if (loc !== undefined && loc.latitude !== undefined && loc.longitude !== undefined) {
        loc.distanceMeters = NativeKitsService.computeDistanceMeters(
          userLat,
          userLng,
          loc.latitude,
          loc.longitude
        );
      }
    }
  }

  /**
   * Find existing memories geographically close (<= 2000m) or within the same business district.
   */
  findNearbyMemories(
    latitude?: number,
    longitude?: number,
    businessDistrict?: string,
    excludeMemoryId?: string
  ): MemoryCard[] {
    const active: MemoryCard[] = this.getActiveMemories();
    const matched: MemoryCard[] = [];
    for (let i: number = 0; i < active.length; i++) {
      const m: MemoryCard = active[i];
      if (m.memoryId === excludeMemoryId || m.privacy === 'local_only' || m.location === undefined) {
        continue;
      }
      let isNear: boolean = false;
      if (
        latitude !== undefined &&
        longitude !== undefined &&
        m.location.latitude !== undefined &&
        m.location.longitude !== undefined
      ) {
        const dist: number = NativeKitsService.computeDistanceMeters(
          latitude,
          longitude,
          m.location.latitude,
          m.location.longitude
        );
        if (dist <= 2000) {
          isNear = true;
        }
      }
      if (
        !isNear &&
        businessDistrict !== undefined &&
        businessDistrict.length > 0 &&
        businessDistrict !== '照片定位' &&
        m.location.businessDistrict.length > 0
      ) {
        if (
          m.location.businessDistrict.includes(businessDistrict) ||
          businessDistrict.includes(m.location.businessDistrict)
        ) {
          isNear = true;
        }
      }
      if (isNear) {
        matched.push(m);
      }
    }
    return matched;
  }

  recordMemoryOpen(memoryId: string): void {
    const existing: MemoryUsageStat | undefined = this.usageStats.get(memoryId);
    const nowMs: number = Date.now();
    if (existing !== undefined) {
      this.usageStats.set(memoryId, {
        opens: existing.opens + 1,
        lastUsedMs: nowMs,
      });
    } else {
      this.usageStats.set(memoryId, {
        opens: 1,
        lastUsedMs: nowMs,
      });
    }
  }

  getFrecencyScore(memoryId: string, nowMs: number = Date.now()): number {
    const stat: MemoryUsageStat | undefined = this.usageStats.get(memoryId);
    if (stat === undefined || stat.opens <= 0) {
      return 0;
    }
    const ageHours: number = Math.max(0, nowMs - stat.lastUsedMs) / HOUR_MS;
    let weight: number = 0.5;
    if (ageHours <= 4) {
      weight = 4.0;
    } else if (ageHours <= 24) {
      weight = 2.5;
    } else if (ageHours <= 24 * 7) {
      weight = 1.5;
    } else if (ageHours <= 24 * 30) {
      weight = 1.0;
    }
    return stat.opens * weight;
  }

  getFrecencyMap(): Map<string, number> {
    const map: Map<string, number> = new Map<string, number>();
    const nowMs: number = Date.now();
    this.usageStats.forEach((_stat: MemoryUsageStat, id: string) => {
      const score: number = this.getFrecencyScore(id, nowMs);
      if (score > 0) {
        map.set(id, score);
      }
    });
    return map;
  }

  getPipelineState(memoryId: string): MemoryPipelineState | undefined {
    return this.pipelineStates.get(memoryId);
  }

  markPipelineStageFailed(
    memoryId: string,
    stageBit: number,
    retryDelayMs: number = 60000
  ): void {
    const current: MemoryPipelineState = this.pipelineStates.get(memoryId) ?? {
      todoMask: 0,
      failedMask: 0,
      retryAfterMs: 0,
      baseVersion: 0,
    };
    this.pipelineStates.set(memoryId, {
      todoMask: current.todoMask | stageBit,
      failedMask: current.failedMask | stageBit,
      retryAfterMs: Date.now() + retryDelayMs,
      baseVersion: current.baseVersion,
    });
  }

  searchMemories(
    query: string,
    tab: string,
    filterPill: string,
    spaceIdFilter: string = ''
  ): MemoryCard[] {
    const nowMs: number = Date.now();
    this.ensureSwept(nowMs);
    const parsed: ParsedSearchQuery = TextSearchToolkit.parseSearchQuery(query, nowMs);
    if (parsed.conflict) {
      return [];
    }

    const qFold: string = TextSearchToolkit.foldTextWithOffsets(parsed.freeText).folded;
    const synonymQ: string = qFold.replace('烤肉', '烧肉').replace('聚会', '聚餐');
    const spaceHintFold: string = parsed.spaceHint.length > 0
      ? TextSearchToolkit.foldTextWithOffsets(parsed.spaceHint).folded
      : '';

    const filtered: MemoryCard[] = this.getMemories().filter((m: MemoryCard) => {
      if (
        m.lifecycle === MemoryLifecycleConst.ARCHIVED &&
        qFold.length === 0 &&
        !parsed.includeArchived
      ) {
        return false;
      }
      if (!this.matchesFeedFilter(m, tab, filterPill, spaceIdFilter)) {
        return false;
      }
      if (parsed.category !== '' && m.category !== parsed.category) {
        return false;
      }
      if (parsed.privacyFilter !== '' && m.privacy !== parsed.privacyFilter) {
        return false;
      }
      const doc: CompiledMemoryDoc = MemorySearchIndex.compile(m);
      if (spaceHintFold.length > 0 && !doc.spaceNameFold.includes(spaceHintFold)) {
        return false;
      }
      if (!TextSearchToolkit.matchesTimeWindow(m, parsed.afterMs, parsed.beforeMs, nowMs)) {
        return false;
      }

      if (qFold.length === 0) {
        return true;
      }
      if (doc.combinedSearchFold.includes(qFold) || doc.combinedSearchFold.includes(synonymQ)) {
        return true;
      }
      const py: PinyinMatchResult = TextSearchToolkit.matchPinyinQuery(
        doc.combinedSearchRaw,
        parsed.freeText
      );
      return py.matched;
    });

    if (qFold.length > 0 || this.usageStats.size > 0) {
      filtered.sort((a: MemoryCard, b: MemoryCard): number => {
        const archA: number = a.lifecycle === MemoryLifecycleConst.ARCHIVED ? 1 : 0;
        const archB: number = b.lifecycle === MemoryLifecycleConst.ARCHIVED ? 1 : 0;
        if (archA !== archB) {
          return archA - archB;
        }
        const fA: number = this.getFrecencyScore(a.memoryId, nowMs);
        const fB: number = this.getFrecencyScore(b.memoryId, nowMs);
        if (fA !== fB) {
          return fB - fA;
        }
        return b.syncVersion - a.syncVersion;
      });
    }
    return filtered;
  }

  addCapturedMemory(
    title: string,
    voiceNote: string,
    localOnly: boolean,
    localImageUri: string = '',
    ocrText: string = '',
    resolvedLocation?: LocationContext,
    preferredSpaceId?: string,
    aiDraft?: AiCaptureDraft,
    capturedAt?: string,
    capturedTimeLabel?: string
  ): MemoryCard {
    const draft: AiCaptureDraft =
      aiDraft ?? ContextEngineService.inferCaptureDraft(ocrText, voiceNote, resolvedLocation);
    const id: string = `mem_${Date.now()}`;

    // Resolve target space
    let targetSpaceId: string = localOnly ? 'space_personal' : draft.spaceId;
    let targetSpaceName: string = localOnly ? '我的拾忆' : draft.spaceName;
    let isShared: boolean = !localOnly && targetSpaceId !== 'space_personal';

    if (!localOnly && preferredSpaceId !== undefined && preferredSpaceId.length > 0) {
      const chosenSpace: SpaceItem | undefined = this.spaces.find(
        (s: SpaceItem) => s.spaceId === preferredSpaceId
      );
      if (chosenSpace !== undefined) {
        targetSpaceId = chosenSpace.spaceId;
        targetSpaceName = chosenSpace.name;
        isShared = chosenSpace.spaceType === 'shared';
      }
    }

    // Build final location context: Photo EXIF / Device GPS takes priority over heuristic guess!
    let finalLocation: LocationContext | undefined = undefined;
    if (!localOnly) {
      if (resolvedLocation !== undefined) {
        finalLocation = {
          locationName: resolvedLocation.locationName,
          businessDistrict: resolvedLocation.businessDistrict,
          fullAddress: resolvedLocation.fullAddress,
          latitude: resolvedLocation.latitude,
          longitude: resolvedLocation.longitude,
          source: resolvedLocation.source,
          isLandmark: resolvedLocation.isLandmark,
          nearbyLandmarkNames: resolvedLocation.nearbyLandmarkNames,
          photoTakenAt: resolvedLocation.photoTakenAt ?? capturedAt,
          geofenceRadiusMeters: resolvedLocation.geofenceRadiusMeters,
          geofenceEnabled: resolvedLocation.geofenceEnabled,
          distanceMeters: resolvedLocation.distanceMeters,
        };
      } else if (draft.inferredLocationName !== undefined && draft.inferredLocationName.length > 0) {
        finalLocation = {
          locationName: draft.inferredLocationName,
          businessDistrict: draft.inferredDistrict ?? '附近线索',
          source: 'inferred',
          geofenceRadiusMeters: 500,
          geofenceEnabled: true,
        };
      }
    }

    // Auto-associate nearby / same-district memories!
    const nearbyMatches: MemoryCard[] =
      finalLocation !== undefined
        ? this.findNearbyMemories(
            finalLocation.latitude,
            finalLocation.longitude,
            finalLocation.businessDistrict,
            id
          )
        : [];
    const relatedIds: string[] = nearbyMatches.map((m: MemoryCard) => m.memoryId);

    for (let i: number = 0; i < nearbyMatches.length; i++) {
      const existing: MemoryCard = nearbyMatches[i];
      if (existing.relatedMemoryIds === undefined) {
        existing.relatedMemoryIds = [id];
      } else if (!existing.relatedMemoryIds.includes(id)) {
        existing.relatedMemoryIds.unshift(id);
      }
    }

    const finalTitle: string =
      title.trim().length > 0
        ? title.trim()
        : (draft.suggestedTitle.length > 0 ? draft.suggestedTitle : '随手拾起的记忆');
    const finalNote: string =
      voiceNote.trim().length > 0 ? voiceNote.trim() : draft.suggestedNote;

    // Never reuse the seeded sample_yakiniku / sample_desk photo for newly captured cards!
    let inheritedLocalImage: string = localImageUri;
    let inheritedRemoteImage: string | undefined = draft.remoteCoverImageUrl;
    let imgSrcLabel: string | undefined =
      localImageUri.length > 0 ? '相册原图' : draft.imageSourceLabel;
    let inheritedVisualKind: CardVisualKind =
      draft.category === 'pickup' ? 'pickup_code' : 'voucher';

    if (draft.matchedRecentMemoryId !== undefined && draft.matchedRecentMemoryId.length > 0) {
      const matchedRecent: MemoryCard | undefined = this.getMemoryById(draft.matchedRecentMemoryId);
      if (matchedRecent !== undefined) {
        if (!relatedIds.includes(matchedRecent.memoryId)) {
          relatedIds.unshift(matchedRecent.memoryId);
        }
        if (matchedRecent.relatedMemoryIds === undefined) {
          matchedRecent.relatedMemoryIds = [id];
        } else if (!matchedRecent.relatedMemoryIds.includes(id)) {
          matchedRecent.relatedMemoryIds.unshift(id);
        }
        if (inheritedLocalImage.length === 0) {
          if (matchedRecent.localImageUri.length > 0) {
            inheritedLocalImage = matchedRecent.localImageUri;
            imgSrcLabel = '关联刚拍照片';
          } else if (matchedRecent.remoteImageUrl !== undefined) {
            inheritedRemoteImage = matchedRecent.remoteImageUrl;
            imgSrcLabel = '关联刚拍照片';
          } else {
            inheritedVisualKind = matchedRecent.visualKind;
            imgSrcLabel = '关联刚拍照片';
          }
        }
      }
    }

    const hasVisualPhoto: boolean =
      inheritedLocalImage.length > 0 || (inheritedRemoteImage !== undefined && inheritedRemoteImage.length > 0);

    const nowMs: number = Date.now();
    this.sweepExpiredMemories(nowMs);
    const resolvedTemporal: ResolvedTemporalEvent = TemporalResolver.resolveFromText(
      `${voiceNote} ${ocrText} ${title}`,
      nowMs
    );
    const eventAt: string | undefined = draft.eventAt ?? resolvedTemporal.eventAt;
    const remindAt: string | undefined = draft.remindAt ?? resolvedTemporal.remindAt;
    let expireArchiveAt: string | undefined = draft.expireArchiveAt ?? resolvedTemporal.expireArchiveAt;
    if (expireArchiveAt === undefined && draft.isTemporary) {
      const ttlHours: number = draft.category === 'parking' ? 24 : 72;
      expireArchiveAt = new Date(nowMs + ttlHours * HOUR_MS).toISOString();
    }
    const eventTimeRaw: string | undefined = draft.eventTimeRaw ?? resolvedTemporal.rawPhrase;
    const normalizedTitle: string = resolvedTemporal.eventAt !== undefined
      ? TemporalResolver.replaceRelativePhraseWithConcreteDate(finalTitle, resolvedTemporal, nowMs)
      : finalTitle;

    const newCard: MemoryCard = {
      memoryId: id,
      spaceId: targetSpaceId,
      spaceName: targetSpaceName,
      isSharedSpace: isShared,
      threadCount: 1,
      privacy: localOnly ? 'local_only' : 'cloud',
      lifecycle: draft.isTemporary ? 'temp' : 'active',
      category: draft.category,
      visualKind: inheritedVisualKind,
      heroHeight: hasVisualPhoto ? 174 : 138,
      heroBgHex: localOnly ? '#F3F4F6' : '#F2F4F8',
      heroAccentHex: localOnly ? '#52525B' : '#141414',
      heroHeadline: draft.motivationTag.length > 0 ? draft.motivationTag : normalizedTitle,
      heroSubline: localOnly
        ? '仅存本机 · 不上云'
        : (finalLocation !== undefined ? finalLocation.locationName : 'AI 正在匹配配图…'),
      title: normalizedTitle,
      motivationTag: draft.motivationTag,
      userNote: finalNote,
      localImageUri: inheritedLocalImage,
      remoteImageUrl: inheritedRemoteImage,
      imageSourceLabel: imgSrcLabel,
      ocrText:
        ocrText.trim().length > 0
          ? ocrText.trim()
          : `${normalizedTitle} ${finalLocation !== undefined ? finalLocation.locationName : ''}`,
      urgencyBadge: localOnly ? undefined : draft.urgencyBadge,
      location: finalLocation,
      relatedMemoryIds: relatedIds.length > 0 ? relatedIds : undefined,
      aiFields: {
        pickupOrVoucherCode: draft.extractedCode,
        phoneNumber: draft.extractedPhone,
        amountPaid: draft.extractedAmount,
        eventAt,
        remindAt,
        expireArchiveAt,
        modelSource: draft.sourceBadge,
      },
      primaryActionLabel: localOnly ? '复制摘要' : (finalLocation !== undefined ? '去导航' : (draft.extractedCode !== undefined ? '复制码' : '设提醒')),
      secondaryActionLabel: '标记完成',
      syncVersion: nowMs,
      createdAtMs: nowMs,
      eventAt,
      remindAt,
      expireArchiveAt,
      eventTimeRaw,
      capturedAt: capturedAt ?? resolvedLocation?.photoTakenAt,
      capturedTimeLabel,
      updatedAtLabel: capturedTimeLabel ?? '刚刚',
    };
    if (!localOnly && (eventAt !== undefined || remindAt !== undefined)) {
      newCard.urgencyBadge = TemporalResolver.formatDynamicUrgencyBadge(newCard, nowMs);
    }
    this.memories.unshift(newCard);
    this.touchSpaceVersion(targetSpaceId);
    const todoMask: number = localOnly
      ? 0
      : (PIPELINE_AI_ENRICH | (finalLocation !== undefined ? 0 : PIPELINE_GEO) | PIPELINE_SYNC);
    this.pipelineStates.set(id, {
      todoMask,
      failedMask: 0,
      retryAfterMs: 0,
      baseVersion: newCard.syncVersion,
    });
    return newCard;
  }

  applyAsyncAiEnrichment(
    memoryId: string,
    draft: AiCaptureDraft,
    downloadedLocalUri: string = '',
    resolvedLocation?: LocationContext,
    expectedBaseVersion?: number
  ): boolean {
    const target: MemoryCard | undefined = this.getMemoryById(memoryId);
    if (target === undefined || target.lifecycle === 'deleted') {
      return false;
    }
    const pipeline: MemoryPipelineState | undefined = this.pipelineStates.get(memoryId);
    if (
      expectedBaseVersion !== undefined &&
      pipeline !== undefined &&
      pipeline.baseVersion > expectedBaseVersion
    ) {
      return false;
    }
    if (draft.suggestedTitle.length > 0 && target.userFields?.title === undefined) {
      target.title = draft.suggestedTitle;
    }
    if (draft.motivationTag.length > 0) {
      target.motivationTag = draft.motivationTag;
      target.heroHeadline = draft.motivationTag;
    }
    if (draft.eventAt !== undefined) {
      target.eventAt = draft.eventAt;
    }
    if (draft.remindAt !== undefined) {
      target.remindAt = draft.remindAt;
    }
    if (draft.expireArchiveAt !== undefined) {
      target.expireArchiveAt = draft.expireArchiveAt;
    }
    if (draft.eventTimeRaw !== undefined) {
      target.eventTimeRaw = draft.eventTimeRaw;
    }
    if (target.eventAt !== undefined || target.remindAt !== undefined) {
      target.urgencyBadge = TemporalResolver.formatDynamicUrgencyBadge(target, Date.now());
    } else if (draft.urgencyBadge !== undefined && draft.urgencyBadge.length > 0) {
      target.urgencyBadge = draft.urgencyBadge;
    }
    if (target.aiFields !== undefined) {
      target.aiFields.eventAt = target.eventAt;
      target.aiFields.remindAt = target.remindAt;
      target.aiFields.expireArchiveAt = target.expireArchiveAt;
    }
    if (downloadedLocalUri.length > 0 && target.localImageUri.length === 0) {
      target.localImageUri = downloadedLocalUri;
      target.imageSourceLabel = draft.imageSourceLabel ?? 'AI 联网配图';
      target.heroHeight = 176;
    } else if (
      draft.remoteCoverImageUrl !== undefined &&
      draft.remoteCoverImageUrl.length > 0 &&
      target.localImageUri.length === 0
    ) {
      target.remoteImageUrl = draft.remoteCoverImageUrl;
      target.imageSourceLabel = draft.imageSourceLabel ?? 'AI 联网配图';
      target.heroHeight = 176;
    }
    if (resolvedLocation !== undefined) {
      target.location = resolvedLocation;
      target.heroSubline = resolvedLocation.locationName;
    } else if (draft.inferredLocationName !== undefined && draft.inferredLocationName.length > 0) {
      target.location = {
        locationName: draft.inferredLocationName,
        businessDistrict: draft.inferredDistrict ?? '目标地点',
        source: 'inferred',
        geofenceRadiusMeters: 500,
        geofenceEnabled: true,
      };
      target.heroSubline = draft.inferredLocationName;
    } else if (target.heroSubline === 'AI 正在匹配配图…') {
      target.heroSubline = draft.scenarioLabel.length > 0 ? draft.scenarioLabel : target.spaceName;
    }
    if (draft.matchedRecentMemoryId !== undefined && draft.matchedRecentMemoryId.length > 0) {
      const matched: MemoryCard | undefined = this.getMemoryById(draft.matchedRecentMemoryId);
      if (matched !== undefined && matched.lifecycle !== 'deleted' && matched.memoryId !== target.memoryId) {
        this.linkBidirectional(target, matched);
        if (target.localImageUri.length === 0 && target.remoteImageUrl === undefined) {
          if (matched.localImageUri.length > 0) {
            target.localImageUri = matched.localImageUri;
            target.imageSourceLabel = '关联刚拍照片';
            target.heroHeight = 176;
          } else if (matched.remoteImageUrl !== undefined) {
            target.remoteImageUrl = matched.remoteImageUrl;
            target.imageSourceLabel = '关联刚拍照片';
            target.heroHeight = 176;
          }
        }
      }
    }
    target.syncVersion = Date.now();
    this.touchSpaceVersion(target.spaceId);
    if (pipeline !== undefined) {
      const clearedMask: number = pipeline.todoMask & ~(PIPELINE_AI_ENRICH | PIPELINE_GEO);
      this.pipelineStates.set(memoryId, {
        todoMask: clearedMask,
        failedMask: pipeline.failedMask & ~(PIPELINE_AI_ENRICH | PIPELINE_GEO),
        retryAfterMs: 0,
        baseVersion: target.syncVersion,
      });
    }
    return true;
  }

  clearPendingEnrichmentSubline(memoryId: string): void {
    const target: MemoryCard | undefined = this.getMemoryById(memoryId);
    if (target === undefined || target.lifecycle === 'deleted') {
      return;
    }
    if (target.heroSubline === 'AI 正在匹配配图…') {
      target.heroSubline = target.location !== undefined ? target.location.locationName : target.spaceName;
      target.syncVersion = Date.now();
    }
    this.markPipelineStageFailed(memoryId, PIPELINE_AI_ENRICH);
  }

  updateReminder(memoryId: string, labelOrDate: string): string {
    const target: MemoryCard | undefined = this.getMemoryById(memoryId);
    if (target === undefined || target.lifecycle === 'deleted') {
      return labelOrDate;
    }
    const nowMs: number = Date.now();
    const resolved: ResolvedTemporalEvent = TemporalResolver.resolveFromText(
      labelOrDate,
      nowMs,
      target.eventAt
    );
    if (resolved.remindAt !== undefined || resolved.eventAt !== undefined) {
      target.remindAt = resolved.remindAt ?? resolved.eventAt;
      if (target.eventAt === undefined && resolved.eventAt !== undefined) {
        target.eventAt = resolved.eventAt;
      }
      if (resolved.expireArchiveAt !== undefined) {
        target.expireArchiveAt = resolved.expireArchiveAt;
      }
      if (target.aiFields !== undefined) {
        target.aiFields.eventAt = target.eventAt;
        target.aiFields.remindAt = target.remindAt;
        target.aiFields.expireArchiveAt = target.expireArchiveAt;
      }
      const formattedLabel: string = TemporalResolver.formatShortEventDate(
        target.remindAt ?? target.eventAt ?? labelOrDate,
        nowMs
      );
      target.urgencyBadge = TemporalResolver.formatDynamicUrgencyBadge(target, nowMs) ?? formattedLabel;
      target.syncVersion = nowMs;
      return formattedLabel;
    }
    target.urgencyBadge = labelOrDate;
    target.syncVersion = nowMs;
    return labelOrDate;
  }

  toggleGeofence(memoryId: string): boolean {
    const target: MemoryCard | undefined = this.getMemoryById(memoryId);
    if (target === undefined || target.location === undefined) {
      return false;
    }
    target.location.geofenceEnabled = !target.location.geofenceEnabled;
    target.syncVersion = Date.now();
    return target.location.geofenceEnabled;
  }

  archiveMemory(memoryId: string): void {
    const target: MemoryCard | undefined = this.getMemoryById(memoryId);
    if (target !== undefined) {
      target.lifecycle = 'archived';
      target.syncVersion = Date.now();
      this.touchSpaceVersion(target.spaceId);
    }
  }

  deleteMemory(memoryId: string): void {
    const target: MemoryCard | undefined = this.getMemoryById(memoryId);
    if (target !== undefined) {
      target.lifecycle = MemoryLifecycleConst.DELETED;
      target.syncVersion = Date.now();
      MemorySearchIndex.evict(memoryId);
      this.touchSpaceVersion(target.spaceId);
    }
  }
}
