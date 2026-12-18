/**
 * Memora (拾忆) HarmonyOS NEXT core domain models.
 * Mirrors memora-server/docs/openapi.yaml 1:1.
 */

export type SpaceType = 'personal' | 'shared';
export type SpaceRole = 'owner' | 'editor' | 'viewer';
export type MemoryPrivacy = 'cloud' | 'local_only';
export type MemoryLifecycle = 'active' | 'archived' | 'temp' | 'deleted';
export type MemoryRelationType = 'supersedes' | 'supplement' | 'same_topic';

export interface SpaceItem {
  spaceId: string;
  ownerId: string;
  name: string;
  spaceType: SpaceType;
  inviteCode?: string;
  syncVersion: number;
}

export interface ExtractedFields {
  title?: string;
  category?: 'coupon' | 'dining' | 'notice' | 'order' | 'reference' | 'other';
  expiryDate?: string | null;
  expiryYearConfirmed?: boolean;
  bookingDeadline?: string | null;
  actionConditions?: string[];
  merchantOrPlace?: string | null;
  phoneNumber?: string | null;
  pickupOrVoucherCode?: string | null;
  amountPaid?: string | null;
  implicitTags?: string[];
  speculativeVisualTags?: string[];
  suggestedRemindHint?: string | null;
  modelSource?: string;
}

export interface MemoryCard {
  memoryId: string;
  spaceId: string;
  threadId?: string;
  privacy: MemoryPrivacy;
  lifecycle: MemoryLifecycle;
  title: string;
  userNote: string;
  attachedUrl?: string;
  localImageUri: string;
  ocrText: string;
  aiFields?: ExtractedFields;
  userFields?: ExtractedFields;
  syncVersion: number;
  updatedAt: string;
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

export interface ByokConfig {
  baseUrl: string;      // e.g. https://openrouter.ai/api/v1 (HTTPS only, domain-bound)
  model: string;        // e.g. ~z-ai/glm-latest:free or user's chosen vision/text model
  dailyLimit: number;
  wifiOnly: boolean;
}
