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
