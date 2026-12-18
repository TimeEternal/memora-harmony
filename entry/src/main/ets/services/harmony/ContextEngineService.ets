import {
  ContextRecommendation,
  ExtractedFields,
  LocationContext,
  MemoryCard,
  MemoryCategory,
  VoiceParsePreview,
} from '../../model/MemoraModels';
import { MotivationEnrichResponse, PhotoVisionResponse } from '../ai/ByokAiService';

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

export interface ScoredRecallCandidate {
  card: MemoryCard;
  score: number;
  matchPercent: number;
}

export interface SmartSearchAnswer {
  headline: string;
  detail: string;
  matchedCards: MemoryCard[];
  candidates: ScoredRecallCandidate[];
  isHighConfidence: boolean;
}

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
  static readonly DAILY_PROACTIVE_PUSH_CAP: number = 3;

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

  /**
   * Instant 0ms on-device intent & scenario classifier across all 9 life scenarios.
   * Combines photo OCR text + user voice note + photo EXIF location.
   */
  static inferCaptureDraft(
    ocrText: string,
    voiceNote: string,
    photoLocation?: LocationContext
  ): AiCaptureDraft {
    const combined: string = `${voiceNote} ${ocrText}`.trim();
    const locName: string = photoLocation?.locationName ?? '';

    // 1. Parking spot (车位 / 停车场 / B2-086)
    const parkingSlotMatch: RegExpMatchArray | null = combined.match(
      /([BF负][1-4层]?\s*[-—·]?\s*[A-Z区]?\s*\d{2,4}|\b[A-Z]\s*[-—]?\s*\d{2,4}\b)/i
    );
    if (
      combined.includes('车位') ||
      combined.includes('停车') ||
      combined.includes('车库') ||
      combined.includes('泊车') ||
      combined.includes('负一') ||
      combined.includes('负二') ||
      (parkingSlotMatch !== null && (combined.includes('B1') || combined.includes('B2') || combined.includes('B3') || combined.includes('区')))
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
    const pickupMatch: RegExpMatchArray | null = combined.match(/\b\d{1,3}-\d{1,3}-\d{2,5}\b/);
    if (
      combined.includes('取件') ||
      combined.includes('驿站') ||
      combined.includes('快递') ||
      combined.includes('丰巢') ||
      combined.includes('包裹') ||
      pickupMatch !== null
    ) {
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

    // 3. Concert / Event / Travel Ticket (演唱会 / 门票 / 高铁 / 电影)
    if (
      combined.includes('演唱会') ||
      combined.includes('门票') ||
      combined.includes('检票') ||
      combined.includes('开演') ||
      combined.includes('演出') ||
      combined.includes('电影票') ||
      combined.includes('登机') ||
      combined.includes('车次')
    ) {
      return {
        scenarioLabel: '演出/票务 · 自动日程提醒',
        motivationTag: '按时入场',
        suggestedTitle: ocrText.length > 0 ? ocrText.split('\n')[0].slice(0, 18) : '演出门票与入场信息',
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

    // 4. Doctor Follow-up / Medical (医生 / 复查 / 医院 / 体检)
    if (
      combined.includes('复查') ||
      combined.includes('医生') ||
      combined.includes('医院') ||
      combined.includes('门诊') ||
      combined.includes('处方') ||
      combined.includes('体检') ||
      combined.includes('病历')
    ) {
      const hint: string = combined.includes('三个月') || combined.includes('3个月')
        ? '3个月后复查'
        : '复查待提醒';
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

    // 5. Shopping Order & Warranty (订单 / 保修 / 实付 / 发票 / 显示器)
    const priceMatch: RegExpMatchArray | null = combined.match(/[¥￥]\s*\d+(?:\.\d{1,2})?/);
    if (
      combined.includes('订单') ||
      combined.includes('实付') ||
      combined.includes('保修') ||
      combined.includes('质保') ||
      combined.includes('发票') ||
      combined.includes('显示器') ||
      combined.includes('下单') ||
      priceMatch !== null
    ) {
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

    // 6. Travel Guide (攻略 / 旅游 / 云南 / 景点 / 路线)
    if (
      combined.includes('攻略') ||
      combined.includes('旅游') ||
      combined.includes('云南') ||
      combined.includes('大理') ||
      combined.includes('丽江') ||
      combined.includes('景点') ||
      combined.includes('民宿') ||
      combined.includes('路线')
    ) {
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

    // 7. Recipe (菜谱 / 做法 / 食谱)
    if (
      combined.includes('菜谱') ||
      combined.includes('做法') ||
      combined.includes('食谱') ||
      combined.includes('腌制') ||
      combined.includes('烤箱') ||
      combined.includes('食材')
    ) {
      return {
        scenarioLabel: '菜谱食谱 · 自动归类',
        motivationTag: '想学做菜',
        suggestedTitle: ocrText.length > 0 ? ocrText.split('\n')[0].slice(0, 16) : '想做的菜谱收藏',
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

    // 8. Home Renovation (装修 / 书桌 / 家具 / 书房)
    if (
      combined.includes('装修') ||
      combined.includes('书桌') ||
      combined.includes('家具') ||
      combined.includes('书房') ||
      combined.includes('瓷砖') ||
      combined.includes('灯具') ||
      combined.includes('定制')
    ) {
      return {
        scenarioLabel: '装修灵感 · 归入《新家装修》',
        motivationTag: '装修对比',
        suggestedTitle: ocrText.length > 0 ? ocrText.split('\n')[0].slice(0, 16) : '新家装修参考灵感',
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

    // 9. Chat Promise / Notice Reschedule (改期 / 通知 / 约好 / 聊天)
    if (
      combined.includes('改期') ||
      combined.includes('改到') ||
      combined.includes('改至') ||
      combined.includes('通知') ||
      combined.includes('约好') ||
      combined.includes('别忘了')
    ) {
      return {
        scenarioLabel: '约定/通知 · 自动提取事项',
        motivationTag: '别忘约定',
        suggestedTitle: ocrText.length > 0 ? ocrText.split('\n')[0].slice(0, 18) : '重要约定与通知记录',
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
    if (
      combined.includes('西湖') ||
      combined.includes('万象城') ||
      combined.includes('爸妈') ||
      combined.includes('烧肉') ||
      combined.includes('烤肉') ||
      combined.includes('烧烤') ||
      combined.includes('餐厅') ||
      combined.includes('火锅') ||
      combined.includes('海底捞') ||
      combined.includes('咖啡') ||
      combined.includes('好吃') ||
      combined.includes('想吃') ||
      combined.includes('吃')
    ) {
      // Extract clean spoken title from user sentence instead of overwriting with raw location!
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
      combined.includes('券') || combined.includes('预约') || combined.includes('过期') ? 'coupon' : 'other';
    return {
      scenarioLabel: fallbackCat === 'coupon' ? '凭证/卡券 · 期限守护' : '随手拾忆 · 自动归档',
      motivationTag: fallbackCat === 'coupon' ? '到期前用' : '随手记事',
      suggestedTitle: ocrText.length > 0 ? ocrText.split('\n')[0].slice(0, 18) : '随手拾起的记忆',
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

    return {
      scenarioLabel: base.scenarioLabel,
      motivationTag: base.motivationTag,
      suggestedTitle: nextTitle,
      suggestedNote: nextNote,
      category: ai.category ?? base.category,
      spaceId: base.spaceId,
      spaceName: base.spaceName,
      isTemporary: base.isTemporary,
      urgencyBadge: nextUrgency,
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

    const cat: MemoryCategory =
      resp.category === 'dining' ||
      resp.category === 'parking' ||
      resp.category === 'pickup' ||
      resp.category === 'ticket' ||
      resp.category === 'order' ||
      resp.category === 'medical' ||
      resp.category === 'travel' ||
      resp.category === 'recipe' ||
      resp.category === 'notice' ||
      resp.category === 'reference' ||
      resp.category === 'coupon'
        ? resp.category
        : base.category;

    return {
      scenarioLabel: `${resp.motivationTag} · AI 动机引擎`,
      motivationTag: resp.motivationTag,
      suggestedTitle: resp.title.length > 0 ? resp.title : base.suggestedTitle,
      suggestedNote:
        resp.motivationSummary.length > 0 ? resp.motivationSummary : base.suggestedNote,
      category: cat,
      spaceId: cat === 'dining' ? 'space_dining' : (cat === 'reference' ? 'space_home' : base.spaceId),
      spaceName: cat === 'dining' ? '周末聚餐' : (cat === 'reference' ? '新家装修' : base.spaceName),
      isTemporary: cat === 'parking' || cat === 'pickup' || base.isTemporary,
      urgencyBadge:
        resp.suggestedRemindHint !== null && resp.suggestedRemindHint.length > 0
          ? resp.suggestedRemindHint.slice(0, 10)
          : base.urgencyBadge,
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
  }

  /**
   * Merge True Multimodal Photo Vision result (Qwen3.8-Flash-Next / Zhipu glm-4v-flash) into Capture Draft.
   */
  static mergePhotoVisionIntoDraft(
    base: AiCaptureDraft,
    vision: PhotoVisionResponse
  ): AiCaptureDraft {
    const cat: MemoryCategory =
      vision.category === 'dining' ||
      vision.category === 'parking' ||
      vision.category === 'pickup' ||
      vision.category === 'ticket' ||
      vision.category === 'order' ||
      vision.category === 'medical' ||
      vision.category === 'travel' ||
      vision.category === 'recipe' ||
      vision.category === 'notice' ||
      vision.category === 'reference' ||
      vision.category === 'coupon'
        ? vision.category
        : base.category;

    const providerLabel: string = vision.model.startsWith('modelscope:')
      ? 'AI 已看懂画面 (Qwen3.8)'
      : (vision.model.startsWith('zhipu:') ? 'AI 已看懂画面 (GLM-4V)' : 'AI 已看懂画面');

    return {
      scenarioLabel: `${vision.motivationTag} · 视觉理解`,
      motivationTag: vision.motivationTag,
      suggestedTitle: vision.title.length > 0 ? vision.title : base.suggestedTitle,
      suggestedNote:
        vision.motivationSummary.length > 0 ? vision.motivationSummary : base.suggestedNote,
      category: cat,
      spaceId: cat === 'dining' ? 'space_dining' : (cat === 'reference' ? 'space_home' : base.spaceId),
      spaceName: cat === 'dining' ? '周末聚餐' : (cat === 'reference' ? '新家装修' : base.spaceName),
      isTemporary: cat === 'parking' || cat === 'pickup' || base.isTemporary,
      urgencyBadge:
        vision.suggestedRemindHint !== null && vision.suggestedRemindHint.length > 0
          ? vision.suggestedRemindHint.slice(0, 10)
          : base.urgencyBadge,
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
  }

  /**
   * High-precision classifier distinguishing SAVE ("存记忆") vs ASK ("取/问记忆").
   *
   * Priority order:
   * 1. Explicit SAVE imperatives ("帮我记", "记住", "存一下", "提醒我", "别忘了") -> 'save'
   * 2. Explicit ASK imperatives ("帮我找", "查一下", "搜一下", "看看我存的") -> 'ask'
   * 3. Concrete recorded values/plans (pickup codes, parking slots, "明天去吃...", "很好吃", "花了...") -> 'save'
   * 4. Question words / recall patterns ("叫什么", "在哪", "多少钱", "有哪些", "快到期", "上次那家", "？") -> 'ask'
   * 5. Default -> 'save'
   */
  static classifyVoiceIntent(sentence: string): 'ask' | 'save' {
    const q: string = sentence.trim().toLowerCase();
    if (q.length === 0) {
      return 'save';
    }

    // 1. Explicit SAVE verbs always win
    const explicitSaveVerbs: string[] = [
      '帮我记', '记一下', '记住', '记下来', '存一下', '保存', '提醒我', '别忘了', '记得', '记个',
    ];
    for (let i: number = 0; i < explicitSaveVerbs.length; i++) {
      if (q.includes(explicitSaveVerbs[i])) {
        return 'save';
      }
    }

    // 2. Explicit ASK / lookup verbs always win
    const explicitAskVerbs: string[] = [
      '帮我找', '帮我查', '找一下', '查一下', '搜一下', '翻一下', '看看我', '找找', '查查', '搜搜',
    ];
    for (let i: number = 0; i < explicitAskVerbs.length; i++) {
      if (q.includes(explicitAskVerbs[i])) {
        return 'ask';
      }
    }

    // 3. Explicit question structures -> ASK
    const explicitQuestions: string[] = [
      '？', '?', '在哪', '哪里', '停哪', '叫什么', '是什么', '多少钱', '多少',
      '几个', '有哪些', '什么时候', '几点', '哪家', '怎么去', '有没有', '是不是',
      '快到期', '快过期', '到期了吗', '过保了吗',
    ];
    for (let i: number = 0; i < explicitQuestions.length; i++) {
      if (q.includes(explicitQuestions[i])) {
        return 'ask';
      }
    }

    // 4. Past-recall phrases without concrete new facts -> ASK
    const hasPastAnchor: boolean =
      q.includes('上次') || q.includes('之前') || q.includes('上个月') || q.includes('去年') || q.includes('存的') || q.includes('收藏的');
    const hasNewFactSignal: boolean =
      /\b\d{1,3}-\d{1,3}-\d{2,5}\b/.test(q) ||
      /[bf负][1-4层]?\s*[-—·]?\s*[a-z区]?\s*\d{2,4}/i.test(q) ||
      q.includes('停在') ||
      q.includes('很好吃') ||
      q.includes('太好吃') ||
      q.includes('明天去') ||
      q.includes('后天去') ||
      q.includes('周末去') ||
      q.includes('周五去') ||
      q.includes('想去') ||
      q.includes('想吃');

    if (hasPastAnchor && !hasNewFactSignal) {
      return 'ask';
    }

    // Bare recall queries like "我车停哪", "取件码", "快递码" (without an actual code value!)
    if ((q === '取件码' || q === '快递码' || q === '停车位' || q === '车位') && !hasNewFactSignal) {
      return 'ask';
    }

    return 'save';
  }

  /**
   * Natural-Language Smart Recall Search:
   * Understands conversational Chinese questions like:
   * - "上个月朋友推荐的那家杭州烧烤店叫什么？"
   * - "我最近有什么事情快到期了？"
   * - "我车停在哪了？"
   * - "菜鸟取件码是多少？"
   */
  static smartSearchMemories(query: string, allMemories: MemoryCard[]): SmartSearchAnswer | null {
    const q: string = query.trim();
    if (q.length === 0) {
      return null;
    }

    const active: MemoryCard[] = allMemories.filter((m: MemoryCard) => m.lifecycle !== 'deleted');
    const qLower: string = q.toLowerCase();

    // Intent A: Expiring / Deadline / Follow-up questions
    if (
      qLower.includes('到期') ||
      qLower.includes('快过') ||
      qLower.includes('截止') ||
      qLower.includes('预约') ||
      qLower.includes('待办') ||
      qLower.includes('提醒') ||
      qLower.includes('复查')
    ) {
      const dueCards: MemoryCard[] = active.filter(
        (m: MemoryCard) =>
          (m.urgencyBadge !== undefined && m.urgencyBadge.length > 0) ||
          m.category === 'coupon' ||
          m.category === 'notice' ||
          m.category === 'medical' ||
          m.category === 'ticket'
      );
      if (dueCards.length > 0) {
        const titles: string = dueCards
          .slice(0, 2)
          .map((c: MemoryCard) => `《${c.title}》(${c.urgencyBadge ?? '待处理'})`)
          .join('、');
        const cands: ScoredRecallCandidate[] = dueCards.map((c: MemoryCard, idx: number) => {
          const item: ScoredRecallCandidate = {
            card: c,
            score: 12 - idx * 2,
            matchPercent: Math.max(68, 96 - idx * 9),
          };
          return item;
        });
        return {
          headline: `为你找到 ${dueCards.length} 条临近待处理记忆`,
          detail: `最紧迫的是 ${titles}，建议优先处理。`,
          matchedCards: dueCards,
          candidates: cands,
          isHighConfidence: dueCards.length === 1,
        };
      }
    }

    // Intent B: Parking spot recall
    if (qLower.includes('车停') || qLower.includes('车位') || qLower.includes('停车') || qLower.includes('找车')) {
      const parkCards: MemoryCard[] = active.filter(
        (m: MemoryCard) => m.category === 'parking' || m.title.includes('车位') || m.userNote.includes('停车')
      );
      if (parkCards.length > 0) {
        const latest: MemoryCard = parkCards[0];
        const cands: ScoredRecallCandidate[] = parkCards.map((c: MemoryCard, idx: number) => {
          const item: ScoredRecallCandidate = {
            card: c,
            score: 15 - idx * 3,
            matchPercent: Math.max(72, 98 - idx * 10),
          };
          return item;
        });
        return {
          headline: `最近停车记录：${latest.title}`,
          detail: latest.location !== undefined
            ? `位于 ${latest.location.locationName} · ${latest.userNote}`
            : latest.userNote,
          matchedCards: parkCards,
          candidates: cands,
          isHighConfidence: true,
        };
      }
    }

    // Intent C: Conversational keyword + synonym scoring across all memories
    const stopWords: string[] = [
      '上个月', '去年', '之前', '最近', '朋友', '推荐', '那家', '什么', '叫什么', '有哪些',
      '多少钱', '多少', '在哪', '哪里', '时候', '事情', '我的', '我', '的', '了', '吗', '呢', '？', '?', '，', '。',
    ];
    let stripped: string = qLower;
    for (let i: number = 0; i < stopWords.length; i++) {
      stripped = stripped.split(stopWords[i]).join(' ');
    }

    // Build expanded semantic terms
    const baseTokens: string[] = stripped
      .split(/\s+/)
      .filter((t: string) => t.length > 0);
    const expanded: string[] = [];
    for (let i: number = 0; i < baseTokens.length; i++) {
      const tok: string = baseTokens[i];
      expanded.push(tok);
      // Also split 2-char Chinese bigrams for flexible matching (e.g. "杭州烧烤店" -> "杭州", "烧烤")
      if (tok.length >= 3) {
        for (let j: number = 0; j < tok.length - 1; j++) {
          expanded.push(tok.slice(j, j + 2));
        }
      }
    }

    // Synonym expansion
    const synMap: Record<string, string[]> = {
      '烧烤': ['烧肉', '烤肉', '炭火'],
      '烤肉': ['烧肉', '炭火'],
      '杭州': ['西湖', '上城', '拱墅'],
      '吃饭': ['聚餐', '烧肉', '餐厅', '双人餐'],
      '聚会': ['聚餐', '包间'],
      '快递': ['取件', '驿站', '菜鸟'],
      '桌子': ['书桌', '原木', '家具'],
      '装修': ['书桌', '家居', '物业'],
      '多少钱': ['198', '实付', '元', '¥'],
    };

    const finalTerms: string[] = [];
    for (let i: number = 0; i < expanded.length; i++) {
      const term: string = expanded[i];
      if (!finalTerms.includes(term)) {
        finalTerms.push(term);
      }
      const syns: string[] | undefined = synMap[term];
      if (syns !== undefined) {
        for (let s: number = 0; s < syns.length; s++) {
          if (!finalTerms.includes(syns[s])) {
            finalTerms.push(syns[s]);
          }
        }
      }
    }

    interface ScoredCard {
      card: MemoryCard;
      score: number;
    }

    const scored: ScoredCard[] = [];
    for (let i: number = 0; i < active.length; i++) {
      const m: MemoryCard = active[i];
      const tags: string = m.aiFields?.implicitTags ? m.aiFields.implicitTags.join(' ') : '';
      const haystack: string =
        `${m.title} ${m.userNote} ${m.ocrText} ${m.spaceName} ${tags} ${m.capturedAt ?? ''} ${m.capturedTimeLabel ?? ''} ${m.updatedAtLabel} ${m.location?.locationName ?? ''} ${m.location?.businessDistrict ?? ''} ${m.location?.fullAddress ?? ''} ${m.aiFields?.amountPaid ?? ''} ${m.aiFields?.pickupOrVoucherCode ?? ''}`.toLowerCase();

      let score: number = 0;
      if (haystack.includes(qLower)) {
        score += 10;
      }
      for (let t: number = 0; t < finalTerms.length; t++) {
        if (finalTerms[t].length >= 1 && haystack.includes(finalTerms[t])) {
          score += finalTerms[t].length >= 2 ? 3 : 1;
        }
      }
      if (score > 0) {
        scored.push({ card: m, score });
      }
    }

    scored.sort((a: ScoredCard, b: ScoredCard) => b.score - a.score);
    const matched: MemoryCard[] = scored.map((s: ScoredCard) => s.card);

    if (matched.length === 0) {
      return null;
    }

    const maxScore: number = scored[0].score;
    const secondScore: number = scored.length > 1 ? scored[1].score : 0;
    const candidates: ScoredRecallCandidate[] = scored.map((s: ScoredCard) => {
      const pct: number = Math.min(99, Math.max(55, Math.round((s.score / Math.max(maxScore, 1)) * 96)));
      const item: ScoredRecallCandidate = {
        card: s.card,
        score: s.score,
        matchPercent: pct,
      };
      return item;
    });
    const isHighConf: boolean = scored.length === 1 || (maxScore >= 6 && maxScore >= secondScore + 3);

    const top: MemoryCard = matched[0];
    const locBit: string = top.location !== undefined ? `，位置在 ${top.location.locationName}` : '';
    const codeBit: string =
      top.aiFields?.pickupOrVoucherCode !== undefined ? `（码：${top.aiFields.pickupOrVoucherCode}）` : '';
    const amountBit: string =
      top.aiFields?.amountPaid !== undefined ? `（实付 ${top.aiFields.amountPaid}）` : '';

    return {
      headline: `最匹配：《${top.title}》${codeBit}${amountBit}`,
      detail: `你的备注：“${top.userNote}”${locBit}。共找到 ${matched.length} 条相关记忆。`,
      matchedCards: matched,
      candidates,
      isHighConfidence: isHighConf,
    };
  }

  /**
   * Legacy helper kept for compatibility with existing callers.
   */
  static inferFromVoiceSentence(sentence: string): VoiceParsePreview {
    const draft: AiCaptureDraft = ContextEngineService.inferCaptureDraft('', sentence, undefined);
    return {
      inferredLocation: draft.inferredLocationName ?? '当前位置线索',
      inferredDistrict: draft.inferredDistrict ?? '西湖商圈',
      inferredSpaceId: draft.spaceId,
      inferredSpaceName: draft.spaceName,
      inferredCategory: draft.category,
      inferredHint: draft.scenarioLabel,
    };
  }
}
