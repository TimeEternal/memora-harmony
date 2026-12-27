import { CardVisualKind, LocationContext, MemoryCard, SpaceItem } from '../../model/MemoraModels';
import { AiCaptureDraft, ContextEngineService } from '../harmony/ContextEngineService';
import { NativeKitsService } from '../harmony/NativeKitsService';

/**
 * Local-First prototype repository backing the Xiaohongshu x Dewu 2-column masonry feed
 * and flagship Spaces hub.
 */
export class LocalMemoryRepository {
  private static instance: LocalMemoryRepository | null = null;
  private spaces: SpaceItem[] = [];
  private memories: MemoryCard[] = [];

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
        heroHeadline: '改至下周一 10:00',
        heroSubline: '地点3楼不变 · 旧提醒已自动取消',
        title: '物业材料提交改至下周一',
        userNote: '群里刚改期，不用周五请假去交了',
        localImageUri: '',
        ocrText: '各位业主，原定周五提交的装修备案材料改至下周一上午10点，地点3楼物业中心不变。',
        urgencyBadge: '下周一 09:00',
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
    return this.memories.filter(
      (m: MemoryCard) => m.lifecycle !== 'deleted' && m.lifecycle !== 'archived'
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

  searchMemories(
    query: string,
    tab: string,
    filterPill: string,
    spaceIdFilter: string = ''
  ): MemoryCard[] {
    const q: string = query.trim().toLowerCase();
    const synonymQ: string = q.replace('烤肉', '烧肉').replace('聚会', '聚餐');

    return this.getMemories().filter((m: MemoryCard) => {
      if (m.lifecycle === 'archived') {
        if (q.length === 0) {
          return false;
        }
      }
      if (spaceIdFilter.length > 0 && m.spaceId !== spaceIdFilter) {
        return false;
      }
      if (tab === 'shared' && !m.isSharedSpace) {
        return false;
      }
      if (tab === 'now') {
        const isContextual: boolean =
          (m.location !== undefined && m.location.geofenceEnabled) ||
          (m.urgencyBadge !== undefined && m.urgencyBadge.length > 0);
        if (!isContextual) {
          return false;
        }
      }

      if (filterPill === 'nearby') {
        if (m.location === undefined || !m.location.geofenceEnabled) {
          return false;
        }
      } else if (filterPill === 'booking') {
        if (m.urgencyBadge === undefined || m.urgencyBadge.length === 0) {
          return false;
        }
      } else if (filterPill === 'dining') {
        if (m.category !== 'dining') {
          return false;
        }
      } else if (filterPill === 'pickup') {
        if (m.category !== 'pickup') {
          return false;
        }
      } else if (filterPill === 'private') {
        if (m.privacy !== 'local_only') {
          return false;
        }
      }

      if (q.length === 0) {
        return true;
      }
      const haystack: string =
        `${m.title} ${m.userNote} ${m.ocrText} ${m.spaceName} ${m.location?.locationName ?? ''} ${m.location?.businessDistrict ?? ''} ${m.location?.fullAddress ?? ''}`.toLowerCase();
      return haystack.includes(q) || haystack.includes(synonymQ);
    });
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
      heroHeadline: draft.motivationTag.length > 0 ? draft.motivationTag : finalTitle,
      heroSubline: localOnly
        ? '仅存本机 · 不上云'
        : (finalLocation !== undefined ? finalLocation.locationName : 'AI 正在匹配配图…'),
      title: finalTitle,
      motivationTag: draft.motivationTag,
      userNote: finalNote,
      localImageUri: inheritedLocalImage,
      remoteImageUrl: inheritedRemoteImage,
      imageSourceLabel: imgSrcLabel,
      ocrText:
        ocrText.trim().length > 0
          ? ocrText.trim()
          : `${finalTitle} ${finalLocation !== undefined ? finalLocation.locationName : ''}`,
      urgencyBadge: localOnly ? undefined : draft.urgencyBadge,
      location: finalLocation,
      relatedMemoryIds: relatedIds.length > 0 ? relatedIds : undefined,
      aiFields: {
        pickupOrVoucherCode: draft.extractedCode,
        phoneNumber: draft.extractedPhone,
        amountPaid: draft.extractedAmount,
        modelSource: draft.sourceBadge,
      },
      primaryActionLabel: localOnly ? '复制摘要' : (finalLocation !== undefined ? '去导航' : (draft.extractedCode !== undefined ? '复制码' : '设提醒')),
      secondaryActionLabel: '标记完成',
      syncVersion: Date.now(),
      capturedAt: capturedAt ?? resolvedLocation?.photoTakenAt,
      capturedTimeLabel,
      updatedAtLabel: capturedTimeLabel ?? '刚刚',
    };
    this.memories.unshift(newCard);
    this.touchSpaceVersion(targetSpaceId);
    return newCard;
  }

  applyAsyncAiEnrichment(
    memoryId: string,
    draft: AiCaptureDraft,
    downloadedLocalUri: string = '',
    resolvedLocation?: LocationContext
  ): boolean {
    const target: MemoryCard | undefined = this.getMemoryById(memoryId);
    if (target === undefined || target.lifecycle === 'deleted') {
      return false;
    }
    if (draft.suggestedTitle.length > 0) {
      target.title = draft.suggestedTitle;
    }
    if (draft.motivationTag.length > 0) {
      target.motivationTag = draft.motivationTag;
      target.heroHeadline = draft.motivationTag;
    }
    if (draft.urgencyBadge !== undefined && draft.urgencyBadge.length > 0) {
      target.urgencyBadge = draft.urgencyBadge;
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
  }

  updateReminder(memoryId: string, label: string): void {
    const target: MemoryCard | undefined = this.getMemoryById(memoryId);
    if (target !== undefined && target.lifecycle !== 'deleted') {
      target.urgencyBadge = label;
      target.syncVersion = Date.now();
    }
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
      target.lifecycle = 'deleted';
      target.syncVersion = Date.now();
      this.touchSpaceVersion(target.spaceId);
    }
  }
}
