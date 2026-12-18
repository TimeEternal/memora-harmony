import { MemoryCard, SpaceItem, VoiceParsePreview } from '../../model/MemoraModels';
import { ContextEngineService } from '../harmony/ContextEngineService';

/**
 * Local-First prototype repository backing the Xiaohongshu x Dewu 2-column masonry feed.
 * Persists changes immediately in memory (ready to wire directly to @kit.ArkData RelationalStore).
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
          geofenceRadiusMeters: 500,
          geofenceEnabled: true,
          distanceMeters: 380,
        },
        aiFields: {
          phoneNumber: '0571-87654321',
          implicitTags: ['烤肉', '聚餐', '家庭聚餐', '西湖'],
        },
        primaryActionLabel: '导航去这里',
        secondaryActionLabel: '一键预约',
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
          geofenceRadiusMeters: 500,
          geofenceEnabled: true,
          distanceMeters: 520,
        },
        aiFields: {
          expiryDate: '12-31',
          expiryYearConfirmed: false,
          bookingDeadline: '至少提前1天预约',
          amountPaid: '198元',
          pickupOrVoucherCode: '8842-9910',
          phoneNumber: '0571-88881234',
        },
        primaryActionLabel: '一键预约',
        secondaryActionLabel: '复制券码',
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
          geofenceRadiusMeters: 500,
          geofenceEnabled: true,
        },
        primaryActionLabel: '导航去门店',
        secondaryActionLabel: '标记已下单',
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
          geofenceRadiusMeters: 300,
          geofenceEnabled: false,
        },
        primaryActionLabel: '调整提醒',
        secondaryActionLabel: '标记已办',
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
          geofenceRadiusMeters: 150,
          geofenceEnabled: true,
          distanceMeters: 90,
        },
        aiFields: {
          pickupOrVoucherCode: '2-3-184',
        },
        primaryActionLabel: '复制取件码',
        secondaryActionLabel: '已取并归档',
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
        primaryActionLabel: '查看原图',
        secondaryActionLabel: '彻底删除',
        syncVersion: 15,
        updatedAtLabel: '周一',
      },
    ];
  }

  getSpaces(): SpaceItem[] {
    return this.spaces.slice();
  }

  getMemories(): MemoryCard[] {
    return this.memories.filter((m: MemoryCard) => m.lifecycle !== 'deleted');
  }

  getMemoryById(memoryId: string): MemoryCard | undefined {
    return this.memories.find((m: MemoryCard) => m.memoryId === memoryId);
  }

  searchMemories(query: string, tab: string, filterPill: string): MemoryCard[] {
    const q: string = query.trim().toLowerCase();
    const synonymQ: string = q.replace('烤肉', '烧肉').replace('聚会', '聚餐');

    return this.getMemories().filter((m: MemoryCard) => {
      if (m.lifecycle === 'archived') {
        // Archived items still appear when user explicitly searches
        if (q.length === 0) {
          return false;
        }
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
        `${m.title} ${m.userNote} ${m.ocrText} ${m.spaceName} ${m.location?.locationName ?? ''} ${m.location?.businessDistrict ?? ''}`.toLowerCase();
      return haystack.includes(q) || haystack.includes(synonymQ);
    });
  }

  addCapturedMemory(
    title: string,
    voiceNote: string,
    localOnly: boolean,
    localImageUri: string = '',
    ocrText: string = '',
    latitude?: number,
    longitude?: number
  ): MemoryCard {
    const parsed: VoiceParsePreview = ContextEngineService.inferFromVoiceSentence(voiceNote);
    const id: string = `mem_${Date.now()}`;
    const isShared: boolean = !localOnly && parsed.inferredSpaceId !== 'space_personal';
    const finalTitle: string =
      title.trim().length > 0
        ? title.trim()
        : (ocrText.trim().length > 0 ? ocrText.trim().slice(0, 18) : '随手拾起的记忆');
    const newCard: MemoryCard = {
      memoryId: id,
      spaceId: localOnly ? 'space_personal' : parsed.inferredSpaceId,
      spaceName: localOnly ? '我的拾忆' : parsed.inferredSpaceName,
      isSharedSpace: isShared,
      threadCount: parsed.suggestedThreadTitle !== undefined ? 2 : 1,
      privacy: localOnly ? 'local_only' : 'cloud',
      lifecycle: parsed.inferredCategory === 'pickup' ? 'temp' : 'active',
      category: parsed.inferredCategory,
      visualKind: parsed.inferredCategory === 'dining' ? 'photo_food' : 'voucher',
      heroHeight: 164,
      heroBgHex: localOnly ? '#F3F4F6' : '#2C241E',
      heroAccentHex: localOnly ? '#52525B' : '#E07A5F',
      heroHeadline: finalTitle,
      heroSubline: localOnly ? '仅存本机 · 不上云' : parsed.inferredHint,
      title: finalTitle,
      userNote: voiceNote.trim().length > 0 ? voiceNote.trim() : '随手拾起，待补充说明',
      localImageUri,
      ocrText: ocrText.trim().length > 0 ? ocrText.trim() : `${finalTitle} ${parsed.inferredLocation}`,
      location: localOnly
        ? undefined
        : {
            locationName: parsed.inferredLocation,
            businessDistrict: parsed.inferredDistrict,
            latitude,
            longitude,
            geofenceRadiusMeters: 500,
            geofenceEnabled: true,
          },
      primaryActionLabel: localOnly ? '查看原图' : '导航去这里',
      secondaryActionLabel: '标记已用完',
      syncVersion: Date.now(),
      updatedAtLabel: '刚刚',
    };
    this.memories.unshift(newCard);
    return newCard;
  }

  toggleGeofence(memoryId: string): boolean {
    const target: MemoryCard | undefined = this.getMemoryById(memoryId);
    if (target === undefined || target.location === undefined) {
      return false;
    }
    target.location.geofenceEnabled = !target.location.geofenceEnabled;
    return target.location.geofenceEnabled;
  }

  archiveMemory(memoryId: string): void {
    const target: MemoryCard | undefined = this.getMemoryById(memoryId);
    if (target !== undefined) {
      target.lifecycle = 'archived';
    }
  }
}
