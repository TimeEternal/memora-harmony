import {
  ContextRecommendation,
  ExtractedFields,
  LocationContext,
  MemoryCard,
  MemoryCategory,
} from '../../model/MemoraModels';
import { MotivationEnrichResponse, PhotoVisionResponse } from '../ai/ByokAiService';
import { MemoryRecallEngine, ScoredRecallCandidate, SmartSearchAnswer } from './MemoryRecallEngine';
import { ResolvedTemporalEvent, TemporalResolver } from './TemporalResolver';

export interface AiCaptureDraft {
  scenarioLabel: string;       // e.g. "停车找车 · 临时卡片"
  motivationTag: string;       // e.g. "想吃探店", "带爸妈去", "停车防忘"
  suggestedTitle: string;      // e.g. "地下车库 B2-086 停车位"
  suggestedNote: string;       // Ghost draft text for "隐输入"
  category: MemoryCategory;
  spaceId: string;
  spaceName: string;
  isTemporary: boolean;
  urgencyBadge?: string;
  eventAt?: string;
  remindAt?: string;
  expireArchiveAt?: string;
  eventTimeRaw?: string;
  primaryActionLabel: string;
  secondaryActionLabel: string;
  extractedCode?: string;
  extractedPhone?: string;
  extractedAmount?: string;
  inferredLocationName?: string;
  inferredDistrict?: string;
  matchedRecentMemoryId?: string;
  matchedRecentMemoryTitle?: string;
  remoteCoverImageUrl?: string;
  imageSourceLabel?: string;
  sourceBadge: string;         // "端侧瞬时理解" | "AI 动机引擎 (OpenRouter)" | "AI 已理解 (BYOK)"
}

interface SpaceRoutingTarget {
  spaceId: string;
  spaceName: string;
}

const VALID_CATEGORIES: MemoryCategory[] = [
  'coupon', 'dining', 'notice', 'order', 'pickup', 'parking',
  'ticket', 'medical', 'travel', 'recipe', 'reference', 'other',
];

const PARKING_HINTS: string[] = ['车位', '停车', '车库', '泊车', '负一', '负二'];
const PARKING_FLOOR_HINTS: string[] = ['B1', 'B2', 'B3', '区'];
const PICKUP_HINTS: string[] = ['取件', '驿站', '快递', '丰巢', '包裹'];
const TICKET_HINTS: string[] = ['演唱会', '门票', '检票', '开演', '演出', '电影票', '登机', '车次'];
const MEDICAL_HINTS: string[] = ['复查', '医生', '医院', '门诊', '处方', '体检', '病历'];
const ORDER_HINTS: string[] = ['订单', '实付', '保修', '质保', '发票', '显示器', '下单'];
const TRAVEL_HINTS: string[] = ['攻略', '旅游', '云南', '大理', '丽江', '景点', '民宿', '路线'];
const RECIPE_HINTS: string[] = ['菜谱', '做法', '食谱', '腌制', '烤箱', '食材'];
const HOME_HINTS: string[] = ['装修', '书桌', '家具', '书房', '瓷砖', '灯具', '定制'];
const NOTICE_HINTS: string[] = ['改期', '改到', '改至', '通知', '约好', '别忘了'];
const DINING_HINTS: string[] = [
  '西湖', '万象城', '爸妈', '烧肉', '烤肉', '烧烤', '餐厅',
  '火锅', '海底捞', '咖啡', '好吃', '想吃', '吃',
];
const COUPON_HINTS: string[] = ['券', '预约', '过期'];

const PARKING_SLOT_CAPTURE_REGEX: RegExp =
  /([BF负][1-4层]?\s*[-—·]?\s*[A-Z区]?\s*\d{2,4}|\b[A-Z]\s*[-—]?\s*\d{2,4}\b)/i;
const PICKUP_CODE_CAPTURE_REGEX: RegExp = /\b\d{1,3}-\d{1,3}-\d{2,5}\b/;
const PRICE_CAPTURE_REGEX: RegExp = /[¥￥]\s*\d+(?:\.\d{1,2})?/;

/**
 * Proactive "Mind-Reader" AI Context, Scenario Inference & Natural-Language Recall Engine.
 *
 * Philosophy:
 * - Users never organize folders or tags; they drop a photo + optional 1 sentence.
 * - Memora guesses what happened behind the photo (parking spot, pickup code, concert ticket,
 *   shopping warranty, doctor follow-up, travel guide, chat appointment, recipe, renovation, dining)
 *   and connects it to EXIF GPS + nearby memories.
 */
export class ContextEngineService {
  private static containsAny(text: string, keywords: string[]): boolean {
    for (let i: number = 0; i < keywords.length; i++) {
      if (text.includes(keywords[i])) {
        return true;
      }
    }
    return false;
  }

  private static firstNonEmptyLine(text: string, maxLen: number, fallback: string): string {
    const trimmed: string = text.trim();
    if (trimmed.length === 0) {
      return fallback;
    }
    const first: string = trimmed.split('\n')[0].trim();
    return first.length > 0 ? first.slice(0, maxLen) : fallback;
  }

  private static normalizeCategory(raw: string, fallback: MemoryCategory): MemoryCategory {
    for (let i: number = 0; i < VALID_CATEGORIES.length; i++) {
      if (VALID_CATEGORIES[i] === raw && raw !== 'other') {
        return VALID_CATEGORIES[i];
      }
    }
    return fallback;
  }

  private static resolveTargetSpace(
    category: MemoryCategory,
    fallbackSpaceId: string,
    fallbackSpaceName: string
  ): SpaceRoutingTarget {
    if (category === 'dining') {
      return { spaceId: 'space_dining', spaceName: '周末聚餐' };
    }
    if (category === 'reference') {
      return { spaceId: 'space_home', spaceName: '新家装修' };
    }
    return { spaceId: fallbackSpaceId, spaceName: fallbackSpaceName };
  }

  /**
   * Evaluate the single highest-value contextual banner for the Home feed ("此刻为你想起").
   */
  static computeTopRecommendation(
    memories: MemoryCard[],
    currentDistrict: string
  ): ContextRecommendation | null {
    const eligible: MemoryCard[] = memories.filter(
      (m: MemoryCard) => m.lifecycle === 'active' && m.privacy !== 'local_only'
    );
    if (eligible.length === 0) {
      return null;
    }

    // Priority 0: Active parking card (highest immediate utility when returning to car!)
    const parking: MemoryCard | undefined = memories.find(
      (m: MemoryCard) => m.category === 'parking' && m.lifecycle !== 'archived' && m.lifecycle !== 'deleted'
    );
    if (parking !== undefined) {
      return {
        id: `park_${parking.memoryId}`,
        triggerType: 'habit',
        bannerLabel: `当前停车记录 · ${parking.title}`,
        pushTitle: '记住你的停车位置了',
        pushBody: `${parking.title}（点此查看车位原图与导航）`,
        targetMemoryId: parking.memoryId,
        matchedCount: 1,
      };
    }

    // Priority 1: Active geofence match in current district
    const nearby: MemoryCard[] = eligible.filter(
      (m: MemoryCard) =>
        m.location !== undefined &&
        m.location.geofenceEnabled &&
        (m.location.businessDistrict.includes(currentDistrict) ||
          currentDistrict.includes(m.location.businessDistrict) ||
          (m.location.distanceMeters !== undefined && m.location.distanceMeters <= 1200))
    );
    if (nearby.length > 0) {
      const lead: MemoryCard = nearby[0];
      const distText: string =
        lead.location?.distanceMeters !== undefined ? `${lead.location.distanceMeters}m` : '附近';
      const motivePrefix: string =
        lead.motivationTag !== undefined && lead.motivationTag.length > 0
          ? `${lead.motivationTag} · `
          : '';
      return {
        id: `geo_${lead.memoryId}`,
        triggerType: 'geofence',
        bannerLabel: `${motivePrefix}${currentDistrict}附近有 ${nearby.length} 条你想记住的事`,
        pushTitle: `到达${currentDistrict}附近`,
        pushBody: `想起你存过的《${lead.title}》（${distText}）`,
        targetMemoryId: lead.memoryId,
        matchedCount: nearby.length,
      };
    }

    // Priority 2: Urgent booking / expiry deadline
    const urgent: MemoryCard | undefined = eligible.find(
      (m: MemoryCard) => m.urgencyBadge !== undefined && m.urgencyBadge.length > 0
    );
    if (urgent !== undefined) {
      return {
        id: `due_${urgent.memoryId}`,
        triggerType: 'deadline',
        bannerLabel: `${urgent.urgencyBadge} · ${urgent.title}`,
        pushTitle: `行动时机提醒 · ${urgent.urgencyBadge}`,
        pushBody: `《${urgent.title}》即将到达处理窗口，点此查看原图`,
        targetMemoryId: urgent.memoryId,
        matchedCount: 1,
      };
    }

    return null;
  }

  private static applyTemporalResolution(
    draft: AiCaptureDraft,
    sourceText: string,
    referenceMs: number = Date.now()
  ): AiCaptureDraft {
    const resolved: ResolvedTemporalEvent = TemporalResolver.resolveFromText(sourceText, referenceMs);
    if (resolved.eventAt === undefined) {
      return draft;
    }
    const nextTitle: string = TemporalResolver.replaceRelativePhraseWithConcreteDate(
      draft.suggestedTitle,
      resolved,
      referenceMs
    );
    const nextUrgency: string | undefined = TemporalResolver.formatDynamicUrgencyBadge(
      {
        memoryId: '',
        spaceId: draft.spaceId,
        spaceName: draft.spaceName,
        isSharedSpace: false,
        threadCount: 1,
        privacy: 'cloud',
        lifecycle: draft.isTemporary ? 'temp' : 'active',
        category: draft.category,
        visualKind: 'voucher',
        heroHeight: 138,
        heroBgHex: '#F2F4F8',
        heroAccentHex: '#141414',
        heroHeadline: '',
        heroSubline: '',
        title: nextTitle,
        userNote: draft.suggestedNote,
        localImageUri: '',
        ocrText: '',
        urgencyBadge: draft.urgencyBadge,
        eventAt: resolved.eventAt,
        remindAt: resolved.remindAt,
        expireArchiveAt: resolved.expireArchiveAt,
        primaryActionLabel: draft.primaryActionLabel,
        secondaryActionLabel: draft.secondaryActionLabel,
        syncVersion: referenceMs,
        updatedAtLabel: '刚刚',
      },
      referenceMs
    );
    return {
      scenarioLabel: draft.scenarioLabel,
      motivationTag: draft.motivationTag,
      suggestedTitle: nextTitle,
      suggestedNote: draft.suggestedNote,
      category: draft.category,
      spaceId: draft.spaceId,
      spaceName: draft.spaceName,
      isTemporary: draft.isTemporary,
      urgencyBadge: nextUrgency ?? draft.urgencyBadge,
      eventAt: resolved.eventAt,
      remindAt: resolved.remindAt,
      expireArchiveAt: resolved.expireArchiveAt,
      eventTimeRaw: resolved.rawPhrase,
      primaryActionLabel: draft.primaryActionLabel,
      secondaryActionLabel: draft.secondaryActionLabel,
      extractedCode: draft.extractedCode,
      extractedPhone: draft.extractedPhone,
      extractedAmount: draft.extractedAmount,
      inferredLocationName: draft.inferredLocationName,
      inferredDistrict: draft.inferredDistrict,
      matchedRecentMemoryId: draft.matchedRecentMemoryId,
      matchedRecentMemoryTitle: draft.matchedRecentMemoryTitle,
      remoteCoverImageUrl: draft.remoteCoverImageUrl,
      imageSourceLabel: draft.imageSourceLabel,
      sourceBadge: draft.sourceBadge,
    };
  }

  /**
   * Instant 0ms on-device intent & scenario classifier across all 10 life scenarios.
   * Combines photo OCR text + user voice note + photo EXIF location.
   */
  static inferCaptureDraft(
    ocrText: string,
    voiceNote: string,
    photoLocation?: LocationContext
  ): AiCaptureDraft {
    const combined: string = `${voiceNote} ${ocrText}`.trim();
    const locName: string = photoLocation?.locationName ?? '';
    const baseDraft: AiCaptureDraft = ContextEngineService.inferCaptureDraftCore(
      ocrText,
      voiceNote,
      photoLocation,
      combined,
      locName
    );
    return ContextEngineService.applyTemporalResolution(baseDraft, combined);
  }

  private static inferCaptureDraftCore(
    ocrText: string,
    voiceNote: string,
    photoLocation: LocationContext | undefined,
    combined: string,
    locName: string
  ): AiCaptureDraft {

    // 1. Parking spot (车位 / 停车场 / B2-086)
    const parkingSlotMatch: RegExpMatchArray | null = combined.match(PARKING_SLOT_CAPTURE_REGEX);
    if (
      ContextEngineService.containsAny(combined, PARKING_HINTS) ||
      (parkingSlotMatch !== null && ContextEngineService.containsAny(combined, PARKING_FLOOR_HINTS))
    ) {
      const slot: string = parkingSlotMatch !== null ? parkingSlotMatch[0].replace(/\s+/g, '') : '已拍车位柱';
      return {
        scenarioLabel: '停车找车 · 临时卡片',
        motivationTag: '停车防忘',
        suggestedTitle: locName.length > 0 ? `${locName} 停车位 ${slot}` : `停车位 ${slot}`,
        suggestedNote:
          locName.length > 0
            ? `车停在 ${locName}（${slot}），回来直接一键找车，开走后自动归档`
            : `已记住停车位 ${slot}，返回时直接查看原图找车，取车后自动归档`,
        category: 'parking',
        spaceId: 'space_personal',
        spaceName: '我的拾忆',
        isTemporary: true,
        urgencyBadge: '临时停车',
        primaryActionLabel: '导航找车',
        secondaryActionLabel: '已取车归档',
        extractedCode: slot,
        inferredLocationName: locName.length > 0 ? locName : '地下停车场',
        inferredDistrict: photoLocation?.businessDistrict ?? '停车位置',
        sourceBadge: '端侧瞬时理解',
      };
    }

    // 2. Express pickup code (快递 / 菜鸟 / 丰巢)
    const pickupMatch: RegExpMatchArray | null = combined.match(PICKUP_CODE_CAPTURE_REGEX);
    if (ContextEngineService.containsAny(combined, PICKUP_HINTS) || pickupMatch !== null) {
      const code: string = pickupMatch !== null ? pickupMatch[0] : '';
      return {
        scenarioLabel: '快递取件 · 临时卡片',
        motivationTag: '顺手取件',
        suggestedTitle: code.length > 0 ? `快递取件码 · ${code}` : '待取快递包裹',
        suggestedNote:
          code.length > 0
            ? `取件码 ${code}，路过驿站提醒我顺手拿，取完自动归档`
            : '路过快递驿站提醒顺手取走，取完自动归档',
        category: 'pickup',
        spaceId: 'space_personal',
        spaceName: '我的拾忆',
        isTemporary: true,
        primaryActionLabel: '复制取件码',
        secondaryActionLabel: '已取并归档',
        extractedCode: code.length > 0 ? code : undefined,
        inferredLocationName: locName.length > 0 ? locName : '快递驿站',
        inferredDistrict: photoLocation?.businessDistrict ?? '小区附近',
        sourceBadge: '端侧瞬时理解',
      };
    }

    // 3. Concert / Event / Travel Ticket
    if (ContextEngineService.containsAny(combined, TICKET_HINTS)) {
      return {
        scenarioLabel: '演出/票务 · 自动日程提醒',
        motivationTag: '按时入场',
        suggestedTitle: ContextEngineService.firstNonEmptyLine(ocrText, 18, '演出门票与入场信息'),
        suggestedNote: '已提取入场时间与地点，演出前提前提醒并支持一键导航到场馆',
        category: 'ticket',
        spaceId: 'space_personal',
        spaceName: '我的拾忆',
        isTemporary: false,
        urgencyBadge: '提前1天提醒',
        primaryActionLabel: '导航去场馆',
        secondaryActionLabel: '调整提醒',
        inferredLocationName: locName.length > 0 ? locName : '演出场馆',
        inferredDistrict: photoLocation?.businessDistrict ?? '活动地点',
        sourceBadge: '端侧瞬时理解',
      };
    }

    // 4. Doctor Follow-up / Medical
    if (ContextEngineService.containsAny(combined, MEDICAL_HINTS)) {
      const hint: string =
        combined.includes('三个月') || combined.includes('3个月') ? '3个月后复查' : '复查待提醒';
      return {
        scenarioLabel: '医疗复查 · 周期提醒',
        motivationTag: '复查防忘',
        suggestedTitle: '医院复查与医嘱记录',
        suggestedNote: `记住医生叮嘱，设定「${hint}」并保留原图方便下次就诊核对`,
        category: 'medical',
        spaceId: 'space_personal',
        spaceName: '我的拾忆',
        isTemporary: false,
        urgencyBadge: hint,
        primaryActionLabel: '调整提醒',
        secondaryActionLabel: '导航去医院',
        inferredLocationName: locName.length > 0 ? locName : '就诊医院',
        inferredDistrict: photoLocation?.businessDistrict ?? '医疗健康',
        sourceBadge: '端侧瞬时理解',
      };
    }

    // 5. Shopping Order & Warranty
    const priceMatch: RegExpMatchArray | null = combined.match(PRICE_CAPTURE_REGEX);
    if (ContextEngineService.containsAny(combined, ORDER_HINTS) || priceMatch !== null) {
      const price: string = priceMatch !== null ? priceMatch[0].replace(/\s+/g, '') : '';
      return {
        scenarioLabel: '购物订单 · 价格与质保归档',
        motivationTag: '售后质保',
        suggestedTitle: price.length > 0 ? `已购订单 · 实付 ${price}` : '购物订单与保修凭证',
        suggestedNote:
          price.length > 0
            ? `记录商品价格 ${price} 与保修期，日后查价格或售后过保一搜即出`
            : '记录商品订单与保修凭证，过保前可随时检索回溯',
        category: 'order',
        spaceId: 'space_personal',
        spaceName: '我的拾忆',
        isTemporary: false,
        primaryActionLabel: '调整提醒',
        secondaryActionLabel: '复制摘要',
        extractedAmount: price.length > 0 ? price : undefined,
        sourceBadge: '端侧瞬时理解',
      };
    }

    // 6. Travel Guide
    if (ContextEngineService.containsAny(combined, TRAVEL_HINTS)) {
      const dest: string = combined.includes('云南')
        ? '云南'
        : (combined.includes('大理')
            ? '大理'
            : (combined.includes('杭州') ? '杭州' : (locName.length > 0 ? locName : '旅行目的地')));
      return {
        scenarioLabel: `旅游攻略 · 自动归入「${dest}」`,
        motivationTag: '出行想去',
        suggestedTitle: `${dest} 旅游攻略收藏`,
        suggestedNote: `自动归入「${dest}」目的地，真正出发到达附近时主动浮出提醒`,
        category: 'travel',
        spaceId: 'space_personal',
        spaceName: '我的拾忆',
        isTemporary: false,
        primaryActionLabel: '导航去这里',
        secondaryActionLabel: '复制摘要',
        inferredLocationName: locName.length > 0 ? locName : dest,
        inferredDistrict: photoLocation?.businessDistrict ?? `${dest}旅行`,
        sourceBadge: '端侧瞬时理解',
      };
    }

    // 7. Recipe
    if (ContextEngineService.containsAny(combined, RECIPE_HINTS)) {
      return {
        scenarioLabel: '菜谱食谱 · 自动归类',
        motivationTag: '想学做菜',
        suggestedTitle: ContextEngineService.firstNonEmptyLine(ocrText, 16, '想做的菜谱收藏'),
        suggestedNote: '自动归入食谱灵感，周末买菜做饭随时一搜找到',
        category: 'recipe',
        spaceId: 'space_personal',
        spaceName: '我的拾忆',
        isTemporary: false,
        primaryActionLabel: '复制做法',
        secondaryActionLabel: '标记已做',
        sourceBadge: '端侧瞬时理解',
      };
    }

    // 8. Home Renovation
    if (ContextEngineService.containsAny(combined, HOME_HINTS)) {
      return {
        scenarioLabel: '装修灵感 · 归入《新家装修》',
        motivationTag: '装修对比',
        suggestedTitle: ContextEngineService.firstNonEmptyLine(ocrText, 16, '新家装修参考灵感'),
        suggestedNote: '自动归入共享空间《新家装修》，和家人同步对比方案不再重复搜',
        category: 'reference',
        spaceId: 'space_home',
        spaceName: '新家装修',
        isTemporary: false,
        primaryActionLabel: '导航去门店',
        secondaryActionLabel: '标记已下单',
        inferredLocationName: locName.length > 0 ? locName : '家居建材城',
        inferredDistrict: photoLocation?.businessDistrict ?? '城北家居商圈',
        sourceBadge: '端侧瞬时理解',
      };
    }

    // 9. Chat Promise / Notice Reschedule
    if (ContextEngineService.containsAny(combined, NOTICE_HINTS)) {
      return {
        scenarioLabel: '约定/通知 · 自动提取事项',
        motivationTag: '别忘约定',
        suggestedTitle: ContextEngineService.firstNonEmptyLine(ocrText, 18, '重要约定与通知记录'),
        suggestedNote: '自动提取约定事项与时间节点，临近时主动提醒不遗漏',
        category: 'notice',
        spaceId: 'space_personal',
        spaceName: '我的拾忆',
        isTemporary: false,
        urgencyBadge: '待确认时间',
        primaryActionLabel: '调整提醒',
        secondaryActionLabel: '标记已办',
        sourceBadge: '端侧瞬时理解',
      };
    }

    // 10. Dining / Coupon / Location Photo
    if (ContextEngineService.containsAny(combined, DINING_HINTS)) {
      const spokenSnippet: string = voiceNote
        .trim()
        .replace(/[，。！？,!?\s]+/g, ' ')
        .trim();
      const diningTitle: string =
        spokenSnippet.length > 0
          ? spokenSnippet.slice(0, 16)
          : (locName.length > 0 ? `${locName} 探店种草` : '想吃的餐厅记录');
      return {
        scenarioLabel: '探店聚餐 · 关联地点围栏',
        motivationTag: combined.includes('爸妈') ? '带爸妈去' : '想吃探店',
        suggestedTitle: diningTitle,
        suggestedNote:
          voiceNote.trim().length > 0
            ? voiceNote.trim()
            : (locName.length > 0
                ? `关联到 ${locName}，下次路过附近时主动提醒我来打卡`
                : '自动归入《周末聚餐》，路过商圈时主动浮出提醒'),
        category: 'dining',
        spaceId: 'space_dining',
        spaceName: '周末聚餐',
        isTemporary: false,
        primaryActionLabel: '导航去这里',
        secondaryActionLabel: '一键预约',
        inferredLocationName: locName.length > 0 ? locName : '待定位门店',
        inferredDistrict: photoLocation?.businessDistrict ?? '附近商圈',
        sourceBadge: '端侧瞬时理解',
      };
    }

    // Default: If photo has EXIF GPS, anchor the draft right on the photo's real scenic landmark / place!
    if (photoLocation !== undefined) {
      if (photoLocation.isLandmark) {
        return {
          scenarioLabel: `景点地标 · ${photoLocation.locationName}`,
          motivationTag: '景点留念',
          suggestedTitle: `${photoLocation.locationName} 打卡记录`,
          suggestedNote: `拍摄于「${photoLocation.locationName}」，已按景点地标与拍摄时间归档，日后可按景点名或时间直接搜出`,
          category: 'travel',
          spaceId: 'space_personal',
          spaceName: '我的拾忆',
          isTemporary: false,
          primaryActionLabel: '去导航',
          secondaryActionLabel: '标记完成',
          inferredLocationName: photoLocation.locationName,
          inferredDistrict: photoLocation.businessDistrict,
          sourceBadge: '景点地标智能识别',
        };
      }
      return {
        scenarioLabel: `地点拾忆 · ${photoLocation.businessDistrict}`,
        motivationTag: '地点记忆',
        suggestedTitle: `${photoLocation.locationName} 的记录`,
        suggestedNote: `关联照片拍摄地「${photoLocation.locationName}」，下次回到附近时为你想起`,
        category: 'other',
        spaceId: 'space_personal',
        spaceName: '我的拾忆',
        isTemporary: false,
        primaryActionLabel: '去导航',
        secondaryActionLabel: '标记完成',
        inferredLocationName: photoLocation.locationName,
        inferredDistrict: photoLocation.businessDistrict,
        sourceBadge: '照片 EXIF 智能关联',
      };
    }

    const fallbackCat: MemoryCategory =
      ContextEngineService.containsAny(combined, COUPON_HINTS) ? 'coupon' : 'other';
    return {
      scenarioLabel: fallbackCat === 'coupon' ? '凭证/卡券 · 期限守护' : '随手拾忆 · 自动归档',
      motivationTag: fallbackCat === 'coupon' ? '到期前用' : '随手记事',
      suggestedTitle: ContextEngineService.firstNonEmptyLine(ocrText, 18, '随手拾起的记忆'),
      suggestedNote:
        fallbackCat === 'coupon'
          ? '识别为有期限凭证，临近截止日期前主动提醒预约使用'
          : '已提取图内关键信息，日后直接用口语就能搜到',
      category: fallbackCat,
      spaceId: 'space_personal',
      spaceName: '我的拾忆',
      isTemporary: false,
      urgencyBadge: fallbackCat === 'coupon' ? '建议设提醒' : undefined,
      primaryActionLabel: fallbackCat === 'coupon' ? '一键预约' : '导航去这里',
      secondaryActionLabel: '标记已用完',
      sourceBadge: '端侧瞬时理解',
    };
  }

  /**
   * Merge live LLM (BYOK or AWS OpenRouter Free Channel) extracted fields into the instant draft.
   */
  static mergeCloudAiIntoDraft(base: AiCaptureDraft, ai: ExtractedFields): AiCaptureDraft {
    const badge: string =
      ai.modelSource !== undefined && ai.modelSource.startsWith('byok:')
        ? 'AI 已理解 (BYOK)'
        : 'AI 已理解 (OpenRouter)';

    const nextTitle: string =
      ai.title !== undefined && ai.title.trim().length > 0 ? ai.title.trim() : base.suggestedTitle;

    const noteParts: string[] = [];
    if (ai.merchantOrPlace !== undefined && ai.merchantOrPlace !== null && ai.merchantOrPlace.length > 0) {
      noteParts.push(`地点：${ai.merchantOrPlace}`);
    }
    if (ai.amountPaid !== undefined && ai.amountPaid !== null && ai.amountPaid.length > 0) {
      noteParts.push(`实付 ${ai.amountPaid}`);
    }
    if (ai.pickupOrVoucherCode !== undefined && ai.pickupOrVoucherCode !== null && ai.pickupOrVoucherCode.length > 0) {
      noteParts.push(`码：${ai.pickupOrVoucherCode}`);
    }
    if (ai.suggestedRemindHint !== undefined && ai.suggestedRemindHint !== null && ai.suggestedRemindHint.length > 0) {
      noteParts.push(ai.suggestedRemindHint);
    }

    const nextNote: string = noteParts.length > 0 ? noteParts.join(' · ') : base.suggestedNote;
    const nextUrgency: string | undefined =
      ai.bookingDeadline !== undefined && ai.bookingDeadline !== null && ai.bookingDeadline.length > 0
        ? ai.bookingDeadline.slice(0, 12)
        : (ai.expiryDate !== undefined && ai.expiryDate !== null && ai.expiryDate.length > 0
            ? `截止 ${ai.expiryDate}`
            : base.urgencyBadge);

    const merged: AiCaptureDraft = {
      scenarioLabel: base.scenarioLabel,
      motivationTag: base.motivationTag,
      suggestedTitle: nextTitle,
      suggestedNote: nextNote,
      category: ai.category ?? base.category,
      spaceId: base.spaceId,
      spaceName: base.spaceName,
      isTemporary: base.isTemporary,
      urgencyBadge: nextUrgency,
      eventAt: ai.eventAt ?? base.eventAt,
      remindAt: ai.remindAt ?? base.remindAt,
      expireArchiveAt: ai.expireArchiveAt ?? base.expireArchiveAt,
      eventTimeRaw: base.eventTimeRaw,
      primaryActionLabel: base.primaryActionLabel,
      secondaryActionLabel: base.secondaryActionLabel,
      extractedCode: ai.pickupOrVoucherCode ?? base.extractedCode,
      extractedPhone: ai.phoneNumber ?? base.extractedPhone,
      extractedAmount: ai.amountPaid ?? base.extractedAmount,
      inferredLocationName: ai.merchantOrPlace ?? base.inferredLocationName,
      inferredDistrict: base.inferredDistrict,
      matchedRecentMemoryId: base.matchedRecentMemoryId,
      matchedRecentMemoryTitle: base.matchedRecentMemoryTitle,
      remoteCoverImageUrl: base.remoteCoverImageUrl,
      imageSourceLabel: base.imageSourceLabel,
      sourceBadge: badge,
    };
    const timeText: string = `${ai.bookingDeadline ?? ''} ${ai.expiryDate ?? ''} ${ai.suggestedRemindHint ?? ''} ${nextTitle}`;
    return ContextEngineService.applyTemporalResolution(merged, timeText);
  }

  /**
   * Merge AWS OpenRouter Motivation + Auto-Linked Recent Photo / Auto Web Cover Photo response into draft.
   */
  static mergeMotivationEnrichIntoDraft(
    base: AiCaptureDraft,
    resp: MotivationEnrichResponse,
    recentMemories: MemoryCard[]
  ): AiCaptureDraft {
    let matchedTitle: string | undefined = base.matchedRecentMemoryTitle;
    let imgSource: string | undefined = base.imageSourceLabel;
    let remoteCover: string | undefined = base.remoteCoverImageUrl;

    if (resp.matchedRecentMemoryId !== null && resp.matchedRecentMemoryId.length > 0) {
      const found: MemoryCard | undefined = recentMemories.find(
        (m: MemoryCard) => m.memoryId === resp.matchedRecentMemoryId
      );
      if (found !== undefined) {
        matchedTitle = found.title;
        imgSource = '关联刚拍照片';
        if (found.remoteImageUrl !== undefined && found.remoteImageUrl.length > 0) {
          remoteCover = found.remoteImageUrl;
        }
      }
    } else if (resp.coverImageUrl !== null && resp.coverImageUrl.length > 0) {
      remoteCover = resp.coverImageUrl;
      imgSource = 'AI 联网配图';
    }

    const cat: MemoryCategory = ContextEngineService.normalizeCategory(resp.category, base.category);
    const spaceTarget: SpaceRoutingTarget = ContextEngineService.resolveTargetSpace(
      cat,
      base.spaceId,
      base.spaceName
    );

    const merged: AiCaptureDraft = {
      scenarioLabel: `${resp.motivationTag} · AI 动机引擎`,
      motivationTag: resp.motivationTag,
      suggestedTitle: resp.title.length > 0 ? resp.title : base.suggestedTitle,
      suggestedNote:
        resp.motivationSummary.length > 0 ? resp.motivationSummary : base.suggestedNote,
      category: cat,
      spaceId: spaceTarget.spaceId,
      spaceName: spaceTarget.spaceName,
      isTemporary: cat === 'parking' || cat === 'pickup' || base.isTemporary,
      urgencyBadge:
        resp.suggestedRemindHint !== null && resp.suggestedRemindHint.length > 0
          ? resp.suggestedRemindHint.slice(0, 10)
          : base.urgencyBadge,
      eventAt: base.eventAt,
      remindAt: base.remindAt,
      expireArchiveAt: base.expireArchiveAt,
      eventTimeRaw: base.eventTimeRaw,
      primaryActionLabel:
        cat === 'dining' || cat === 'travel'
          ? '导航去这里'
          : (cat === 'parking' ? '导航找车' : base.primaryActionLabel),
      secondaryActionLabel: base.secondaryActionLabel,
      extractedCode: base.extractedCode,
      extractedPhone: base.extractedPhone,
      extractedAmount: base.extractedAmount,
      inferredLocationName: resp.merchantOrPlace ?? base.inferredLocationName,
      inferredDistrict: base.inferredDistrict,
      matchedRecentMemoryId: resp.matchedRecentMemoryId ?? base.matchedRecentMemoryId,
      matchedRecentMemoryTitle: matchedTitle,
      remoteCoverImageUrl: remoteCover,
      imageSourceLabel: imgSource,
      sourceBadge: resp.model.startsWith('openrouter-free') ? 'AI 动机理解 + 配图' : '智能动机理解',
    };
    const timeText: string = `${resp.suggestedRemindHint ?? ''} ${resp.motivationSummary} ${resp.title}`;
    return ContextEngineService.applyTemporalResolution(merged, timeText);
  }

  /**
   * Merge True Multimodal Photo Vision result (Qwen3.8-Flash-Next / Zhipu glm-4v-flash) into Capture Draft.
   */
  static mergePhotoVisionIntoDraft(
    base: AiCaptureDraft,
    vision: PhotoVisionResponse
  ): AiCaptureDraft {
    const cat: MemoryCategory = ContextEngineService.normalizeCategory(vision.category, base.category);
    const spaceTarget: SpaceRoutingTarget = ContextEngineService.resolveTargetSpace(
      cat,
      base.spaceId,
      base.spaceName
    );

    const providerLabel: string = vision.model.startsWith('modelscope:')
      ? 'AI 已看懂画面 (Qwen3.8)'
      : (vision.model.startsWith('zhipu:') ? 'AI 已看懂画面 (GLM-4V)' : 'AI 已看懂画面');

    const merged: AiCaptureDraft = {
      scenarioLabel: `${vision.motivationTag} · 视觉理解`,
      motivationTag: vision.motivationTag,
      suggestedTitle: vision.title.length > 0 ? vision.title : base.suggestedTitle,
      suggestedNote:
        vision.motivationSummary.length > 0 ? vision.motivationSummary : base.suggestedNote,
      category: cat,
      spaceId: spaceTarget.spaceId,
      spaceName: spaceTarget.spaceName,
      isTemporary: cat === 'parking' || cat === 'pickup' || base.isTemporary,
      urgencyBadge:
        vision.suggestedRemindHint !== null && vision.suggestedRemindHint.length > 0
          ? vision.suggestedRemindHint.slice(0, 10)
          : base.urgencyBadge,
      eventAt: base.eventAt,
      remindAt: base.remindAt,
      expireArchiveAt: base.expireArchiveAt,
      eventTimeRaw: base.eventTimeRaw,
      primaryActionLabel: cat === 'pickup' ? '复制码' : '去导航',
      secondaryActionLabel: '标记完成',
      extractedCode: base.extractedCode,
      extractedPhone: base.extractedPhone,
      extractedAmount: base.extractedAmount,
      inferredLocationName: vision.merchantOrPlace ?? base.inferredLocationName,
      inferredDistrict: base.inferredDistrict,
      matchedRecentMemoryId: base.matchedRecentMemoryId,
      matchedRecentMemoryTitle: base.matchedRecentMemoryTitle,
      remoteCoverImageUrl: base.remoteCoverImageUrl,
      imageSourceLabel: '相册原图',
      sourceBadge: providerLabel,
    };
    const timeText: string = `${vision.suggestedRemindHint ?? ''} ${vision.motivationSummary} ${vision.title}`;
    return ContextEngineService.applyTemporalResolution(merged, timeText);
  }

  static classifyVoiceIntent(sentence: string): 'ask' | 'save' {
    return MemoryRecallEngine.classifyVoiceIntent(sentence);
  }

  static smartSearchMemories(
    query: string,
    allMemories: MemoryCard[],
    frecencyMap?: Map<string, number>
  ): SmartSearchAnswer | null {
    return MemoryRecallEngine.smartSearchMemories(query, allMemories, frecencyMap);
  }

  static mergeRecallCandidates(
    lexical: ScoredRecallCandidate[],
    semantic: ScoredRecallCandidate[],
    maxExtra: number = 8
  ): ScoredRecallCandidate[] {
    return MemoryRecallEngine.mergeRecallCandidates(lexical, semantic, maxExtra);
  }
}
