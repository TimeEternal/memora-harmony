import { LocationContext, MemoryCard } from '../model/MemoraModels';

/**
 * Pure presentation formatters and predicates shared across cards, radar, stream, modals, and detail views.
 */
export class MemoryFormatters {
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
    if (card.privacy === 'local_only') {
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
    if (card.privacy === 'local_only') {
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
}
