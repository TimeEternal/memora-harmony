import {
  ContextRecommendation,
  MemoryCard,
  MemoryCategory,
  VoiceParsePreview,
} from '../../model/MemoraModels';

/**
 * Proactive "Mind-Reader" Context & Voice Intent Engine.
 *
 * Bridges:
 * - HarmonyOS Location Kit (geofence entry -> contextual recall)
 * - HarmonyOS Core Speech Kit (1-sentence voice note -> auto location/space/intent binding)
 * - HarmonyOS Push Kit & ReminderAgentManager (daily cap <= 3, locked-screen masked copy)
 *
 * Privacy hard rule: memories with privacy === 'local_only' are NEVER surfaced in cloud push
 * or location-based recommendations.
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

    // Priority 1: Active geofence match in current district
    const nearby: MemoryCard[] = eligible.filter(
      (m: MemoryCard) =>
        m.location !== undefined &&
        m.location.geofenceEnabled &&
        m.location.businessDistrict === currentDistrict
    );
    if (nearby.length > 0) {
      const lead: MemoryCard = nearby[0];
      const distText: string =
        lead.location?.distanceMeters !== undefined ? `${lead.location.distanceMeters}m` : '附近';
      return {
        id: `geo_${lead.memoryId}`,
        triggerType: 'geofence',
        bannerLabel: `${currentDistrict} · 附近有 ${nearby.length} 条你存过的记忆`,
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
   * Parse a user's spoken 1-sentence note into automatic location, space, and thread suggestions
   * so the user never has to fill forms or manually create folders.
   */
  static inferFromVoiceSentence(sentence: string): VoiceParsePreview {
    const text: string = sentence.trim();

    if (text.includes('万象城')) {
      return {
        inferredLocation: '万象城 L4',
        inferredDistrict: '万象城商圈',
        inferredSpaceId: 'space_dining',
        inferredSpaceName: '周末聚餐',
        inferredCategory: 'dining',
        inferredHint: '关联万象城 · 路过提醒',
      };
    }

    if (text.includes('西湖') || text.includes('爸妈') || text.includes('烧肉') || text.includes('吃')) {
      return {
        inferredLocation: '西湖商圈',
        inferredDistrict: '西湖商圈',
        inferredSpaceId: 'space_dining',
        inferredSpaceName: '周末聚餐',
        inferredCategory: 'dining',
        inferredHint: '关联西湖商圈 · 到达附近提醒',
      };
    }

    if (text.includes('改期') || text.includes('改到') || text.includes('覆盖') || text.includes('通知')) {
      return {
        inferredLocation: '物业服务中心',
        inferredDistrict: '小区附近',
        inferredSpaceId: 'space_personal',
        inferredSpaceName: '我的拾忆',
        inferredCategory: 'notice',
        inferredHint: '检测到改期 · 可合并旧通知替换提醒',
        suggestedThreadTitle: '物业材料提交改至下周一',
      };
    }

    if (text.includes('书桌') || text.includes('装修') || text.includes('家具') || text.includes('书房')) {
      return {
        inferredLocation: '家居城',
        inferredDistrict: '城北家居商圈',
        inferredSpaceId: 'space_home',
        inferredSpaceName: '新家装修',
        inferredCategory: 'reference',
        inferredHint: '放入《新家装修》共享空间',
      };
    }

    if (text.includes('取件') || text.includes('快递') || text.includes('驿站')) {
      return {
        inferredLocation: '清风苑南门驿站',
        inferredDistrict: '小区附近',
        inferredSpaceId: 'space_personal',
        inferredSpaceName: '我的拾忆',
        inferredCategory: 'pickup',
        inferredHint: '临时记忆 · 路过驿站提醒，取完自动归档',
      };
    }

    const fallbackCat: MemoryCategory =
      text.includes('券') || text.includes('预约') || text.includes('过期') ? 'coupon' : 'other';
    return {
      inferredLocation: '当前位置线索',
      inferredDistrict: '西湖商圈',
      inferredSpaceId: 'space_personal',
      inferredSpaceName: '我的拾忆',
      inferredCategory: fallbackCat,
      inferredHint: fallbackCat === 'coupon' ? '识别为有期限凭证 · 建议提前预约' : '已自动归入我的拾忆',
    };
  }
}
