import {
  LocationContext,
  MemoryCard,
  MemoryLifecycleConst,
  MemoryPrivacyConst,
} from '../model/MemoraModels';

export interface MemoryCardPresentation {
  hasPhoto: boolean;
  clampedHeroHeight: number;
  eyebrow: string;
  isProminentCodeHero: boolean;
  locationPill: string;
  urgencyPill: string;
  relatedCount: number;
  threadCount: number;
  spacePrefixSymbol: string;
  spaceDisplayLabel: string;
  badgeTitle: string;
  badgeSub: string;
  radarUrgentTag: string;
  radarNearbyTag: string;
  radarUrgentContext: string;
  radarNearbyContext: string;
}

const MAX_PRESENTATION_CACHE: number = 256;

/**
 * Pure presentation formatters and bounded-LRU pre-formatted UI model mapper
 * shared across cards, radar, stream, modals, and detail views.
 */
export class MemoryFormatters {
  private static presentationCache: Map<string, MemoryCardPresentation> =
    new Map<string, MemoryCardPresentation>();
  private static lastHitKey: string = '';
  private static lastHitPres: MemoryCardPresentation | null = null;
  private static mruKey: string = '';

  static clearCache(): void {
    MemoryFormatters.presentationCache.clear();
    MemoryFormatters.lastHitKey = '';
    MemoryFormatters.lastHitPres = null;
    MemoryFormatters.mruKey = '';
  }

  static formatDistance(meters?: number, fallback: string = ''): string {
    if (meters === undefined) {
      return fallback;
    }
    if (meters >= 1000) {
      return `${(meters / 1000).toFixed(1)}km`;
    }
    return `${meters}m`;
  }

  static hasCardPhoto(card: MemoryCard): boolean {
    return (
      card.localImageUri.length > 0 ||
      (card.remoteImageUrl !== undefined && card.remoteImageUrl.length > 0) ||
      card.visualKind === 'photo_food' ||
      card.visualKind === 'photo_desk'
    );
  }

  static getCardBadgeTitle(card: MemoryCard): string {
    if (card.privacy === MemoryPrivacyConst.LOCAL_ONLY) {
      return '私密';
    }
    if (card.visualKind === 'voucher') {
      return card.aiFields?.amountPaid !== undefined ? card.heroHeadline.slice(0, 5) : '卡券';
    }
    if (card.category === 'pickup') {
      return '取件';
    }
    if (card.category === 'notice') {
      return '改期';
    }
    if (card.category === 'parking') {
      return '车位';
    }
    if (card.category === 'ticket') {
      return '票务';
    }
    if (card.category === 'medical') {
      return '复查';
    }
    if (card.category === 'order') {
      return '订单';
    }
    return '拾忆';
  }

  static getCardBadgeSub(card: MemoryCard): string {
    if (card.privacy === MemoryPrivacyConst.LOCAL_ONLY) {
      return '本机';
    }
    if (card.visualKind === 'voucher') {
      return '餐券';
    }
    if (card.category === 'pickup') {
      const code: string | undefined = card.aiFields?.pickupOrVoucherCode;
      if (code !== undefined && code.length > 0) {
        const parts: string[] = code.split('-');
        const tail: string = parts[parts.length - 1];
        if (tail.length > 0) {
          return tail;
        }
      }
      return '驿站';
    }
    if (card.category === 'notice') {
      return '通知';
    }
    if (card.category === 'parking') {
      return (card.aiFields?.pickupOrVoucherCode ?? '停车').slice(0, 6);
    }
    if (card.category === 'ticket') {
      return '入场';
    }
    if (card.category === 'medical') {
      return '医嘱';
    }
    if (card.category === 'order') {
      return '凭证';
    }
    return '';
  }

  static getLocationSourceLabel(location?: LocationContext): string {
    if (location?.isLandmark) {
      return '景点 / 地标';
    }
    const src: string | undefined = location?.source;
    if (src === 'photo_exif') {
      return '照片自带定位';
    }
    if (src === 'device_gps') {
      return '拍摄时定位';
    }
    if (src === 'manual') {
      return '手动标注';
    }
    return '智能关联';
  }

  static resolvePresentation(
    card: MemoryCard,
    nearbyFallback: string = '围栏已开'
  ): MemoryCardPresentation {
    const dist: number = card.location?.distanceMeters ?? -1;
    const relCount: number = card.relatedMemoryIds !== undefined ? card.relatedMemoryIds.length : 0;
    const key: string =
      `${card.memoryId}|${card.syncVersion}|${dist}|${card.urgencyBadge ?? ''}|${relCount}|${card.threadCount}|${card.lifecycle}|${card.privacy}|${card.visualKind}|${card.heroHeadline}|${nearbyFallback}`;
    if (key === MemoryFormatters.lastHitKey && MemoryFormatters.lastHitPres !== null) {
      return MemoryFormatters.lastHitPres;
    }

    const cached: MemoryCardPresentation | undefined = MemoryFormatters.presentationCache.get(key);
    if (cached !== undefined) {
      if (key !== MemoryFormatters.mruKey) {
        MemoryFormatters.presentationCache.delete(key);
        MemoryFormatters.presentationCache.set(key, cached);
        MemoryFormatters.mruKey = key;
      }
      MemoryFormatters.lastHitKey = key;
      MemoryFormatters.lastHitPres = cached;
      return cached;
    }

    const computed: MemoryCardPresentation = MemoryFormatters.computePresentation(
      card,
      nearbyFallback
    );
    if (MemoryFormatters.presentationCache.size >= MAX_PRESENTATION_CACHE) {
      const oldest: string | undefined = MemoryFormatters.presentationCache.keys().next().value;
      if (oldest !== undefined) {
        MemoryFormatters.presentationCache.delete(oldest);
      }
    }
    MemoryFormatters.presentationCache.set(key, computed);
    MemoryFormatters.mruKey = key;
    MemoryFormatters.lastHitKey = key;
    MemoryFormatters.lastHitPres = computed;
    return computed;
  }

  private static computePresentation(
    card: MemoryCard,
    nearbyFallback: string
  ): MemoryCardPresentation {
    const photo: boolean = MemoryFormatters.hasCardPhoto(card);
    const isPrivate: boolean = card.privacy === MemoryPrivacyConst.LOCAL_ONLY;
    const isCodeVoucher: boolean =
      card.visualKind === 'voucher' || card.visualKind === 'pickup_code';

    let eyebrow: string = card.category.toUpperCase();
    if (isPrivate) {
      eyebrow = 'PRIVATE';
    } else if (card.visualKind === 'voucher') {
      eyebrow = 'VOUCHER';
    } else if (card.visualKind === 'pickup_code') {
      eyebrow = 'PICKUP';
    } else if (card.visualKind === 'notice_stack') {
      eyebrow = 'UPDATE';
    }

    const clampedHeight: number = Math.max(112, Math.min(220, card.heroHeight));
    const formattedDist: string =
      card.location?.distanceMeters !== undefined
        ? MemoryFormatters.formatDistance(card.location.distanceMeters, '')
        : '';

    let locationPill: string = '';
    if (card.location !== undefined) {
      const shortDistrict: string = card.location.businessDistrict.endsWith('商圈')
        ? card.location.businessDistrict.slice(0, card.location.businessDistrict.length - 2)
        : card.location.businessDistrict;
      const baseLoc: string = shortDistrict.length > 0 ? shortDistrict : card.location.locationName;
      locationPill = formattedDist.length > 0 ? `📍 ${baseLoc} ${formattedDist}` : `📍 ${baseLoc}`;
    }

    let urgencyPill: string = '';
    if (card.urgencyBadge !== undefined && card.urgencyBadge.length > 0) {
      urgencyPill =
        card.urgencyBadge.startsWith('⏰') || card.urgencyBadge.startsWith('⚡')
          ? card.urgencyBadge
          : `⏰ ${card.urgencyBadge}`;
    }

    let spacePrefixSymbol: string = '•';
    let spaceDisplayLabel: string = card.spaceName;
    if (isPrivate) {
      spacePrefixSymbol = '🔒';
      spaceDisplayLabel = '仅存本机';
    } else if (card.isSharedSpace) {
      spacePrefixSymbol = '◎';
    }

    const placeOrNote: string =
      card.location !== undefined && card.location.locationName.length > 0
        ? card.location.locationName
        : card.userNote;
    const radarUrgentContext: string =
      formattedDist.length > 0
        ? (placeOrNote.length > 0 ? `${formattedDist} · ${placeOrNote}` : formattedDist)
        : placeOrNote;
    const radarUrgentTag: string =
      urgencyPill.length > 0
        ? urgencyPill
        : (card.lifecycle === MemoryLifecycleConst.TEMP ? '⚡ 临时卡片' : '⏰ 待处理');
    const radarNearbyTag: string =
      formattedDist.length > 0 ? `📍 ${formattedDist}` : `📍 ${nearbyFallback}`;

    return {
      hasPhoto: photo,
      clampedHeroHeight: clampedHeight,
      eyebrow,
      isProminentCodeHero: isCodeVoucher,
      locationPill,
      urgencyPill,
      relatedCount: card.relatedMemoryIds !== undefined ? card.relatedMemoryIds.length : 0,
      threadCount: card.threadCount,
      spacePrefixSymbol,
      spaceDisplayLabel,
      badgeTitle: MemoryFormatters.getCardBadgeTitle(card),
      badgeSub: MemoryFormatters.getCardBadgeSub(card),
      radarUrgentTag,
      radarNearbyTag,
      radarUrgentContext,
      radarNearbyContext: placeOrNote,
    };
  }
}
