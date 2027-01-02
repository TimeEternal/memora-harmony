/**
 * Memora (拾忆) HarmonyOS NEXT core domain models.
 * Mirrors memora-server/docs/openapi.yaml 1:1 with location-aware context & proactive push fields.
 */

export type SpaceType = 'personal' | 'shared';
export type SpaceRole = 'owner' | 'editor' | 'viewer';
export type MemoryPrivacy = 'cloud' | 'local_only';
export type MemoryLifecycle = 'active' | 'archived' | 'temp' | 'deleted';
export type MemoryRelationType = 'supersedes' | 'supplement' | 'same_topic';
export type MemoryCategory =
  | 'coupon'
  | 'dining'
  | 'notice'
  | 'order'
  | 'pickup'
  | 'parking'
  | 'ticket'
  | 'medical'
  | 'travel'
  | 'recipe'
  | 'reference'
  | 'other';
export type CardVisualKind = 'photo_food' | 'voucher' | 'photo_desk' | 'notice_stack' | 'pickup_code' | 'private_id';

export class MemoryPrivacyConst {
  static readonly CLOUD: MemoryPrivacy = 'cloud';
  static readonly LOCAL_ONLY: MemoryPrivacy = 'local_only';
}

export class MemoryLifecycleConst {
  static readonly ACTIVE: MemoryLifecycle = 'active';
  static readonly ARCHIVED: MemoryLifecycle = 'archived';
  static readonly TEMP: MemoryLifecycle = 'temp';
  static readonly DELETED: MemoryLifecycle = 'deleted';
}

export class SpaceTypeConst {
  static readonly PERSONAL: SpaceType = 'personal';
  static readonly SHARED: SpaceType = 'shared';
}

export class FeedFilterConst {
  static readonly ALL: string = 'all';
  static readonly NEARBY: string = 'nearby';
  static readonly BOOKING: string = 'booking';
  static readonly DINING: string = 'dining';
  static readonly PICKUP: string = 'pickup';
  static readonly PRIVATE: string = 'private';
}

export interface SpaceItem {
  spaceId: string;
  ownerId: string;
  name: string;
  spaceType: SpaceType;
  memberCount: number;
  inviteCode?: string;
  syncVersion: number;
}

export type LocationSource = 'photo_exif' | 'device_gps' | 'inferred' | 'manual';

export interface LocationContext {
  locationName: string;         // Iconic landmark or POI name, e.g. "雷峰塔" / "西湖大道88号"
  businessDistrict: string;     // e.g. "西湖风景区"
  fullAddress?: string;         // Street address kept as subtitle
  latitude?: number;
  longitude?: number;
  source?: LocationSource;
  isLandmark?: boolean;
  nearbyLandmarkNames?: string[];
  photoTakenAt?: string;
  geofenceRadiusMeters: number; // default 500m
  geofenceEnabled: boolean;
  distanceMeters?: number;      // computed dynamically against current GPS
}

export interface ExtractedFields {
  title?: string;
  category?: MemoryCategory;
  expiryDate?: string;
  expiryYearConfirmed?: boolean;
  bookingDeadline?: string;
  eventAt?: string;
  remindAt?: string;
  expireArchiveAt?: string;
  actionConditions?: string[];
  merchantOrPlace?: string;
  phoneNumber?: string;
  pickupOrVoucherCode?: string;
  amountPaid?: string;
  implicitTags?: string[];
  speculativeVisualTags?: string[];
  suggestedRemindHint?: string;
  modelSource?: string;
}

export interface MemoryCard {
  memoryId: string;
  spaceId: string;
  spaceName: string;
  isSharedSpace: boolean;
  threadId?: string;
  threadCount: number;
  previousNoticeSummary?: string;
  privacy: MemoryPrivacy;
  lifecycle: MemoryLifecycle;
  category: MemoryCategory;
  visualKind: CardVisualKind;
  heroHeight: number;           // Varying height for crisp 2-column masonry rhythm
  heroBgHex: string;
  heroAccentHex: string;
  heroHeadline: string;         // Visual overlay headline for non-photo cards (e.g., "¥198 双人餐")
  heroSubline: string;
  title: string;
  motivationTag?: string;       // e.g. "想吃探店", "带爸妈去", "停车防忘"
  userNote: string;
  attachedUrl?: string;
  localImageUri: string;
  remoteImageUrl?: string;      // AI auto-fetched web cover photo (S3 presigned or Baike)
  imageSourceLabel?: string;    // "相册原图" | "关联刚拍照片" | "AI 联网配图"
  ocrText: string;
  urgencyBadge?: string;        // e.g. "剩2天预约"
  location?: LocationContext;
  relatedMemoryIds?: string[];  // Auto-associated nearby or same-topic memories
  aiFields?: ExtractedFields;
  userFields?: ExtractedFields;
  primaryActionLabel: string;
  secondaryActionLabel: string;
  syncVersion: number;
  createdAtMs?: number;
  eventAt?: string;
  remindAt?: string;
  expireArchiveAt?: string;
  eventTimeRaw?: string;
  capturedAt?: string;          // EXIF DateTimeOriginal or capture timestamp ("2026-10-03 14:22")
  capturedTimeLabel?: string;   // Friendly time/holiday label ("2026-10-03 · 国庆假期")
  updatedAtLabel: string;
}

export interface MemoryLink {
  linkId: string;
  spaceId: string;
  fromMemoryId: string;
  toMemoryId: string;
  relationType: MemoryRelationType;
  source: 'user' | 'ai_suggested';
  confirmed: boolean;
}

export interface ContextRecommendation {
  id: string;
  triggerType: 'geofence' | 'deadline' | 'habit' | 'shared_update';
  bannerLabel: string;          // Thin home banner text, e.g. "西湖商圈 · 附近有 2 条你存过的记忆"
  pushTitle: string;            // Simulated HarmonyOS Push notification title
  pushBody: string;             // Masked safe preview
  targetMemoryId: string;
  matchedCount: number;
}

export interface ByokConfig {
  baseUrl: string;
  model: string;
  dailyLimit: number;
  wifiOnly: boolean;
}
