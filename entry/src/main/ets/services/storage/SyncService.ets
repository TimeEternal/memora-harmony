import { http } from '@kit.NetworkKit';
import { AppConfig } from '../../config/AppConfig';
import {
  ContextRecommendation,
  ExtractedFields,
  LocationContext,
  MemoryCard,
  MemoryLifecycle,
  MemoryLink,
  MemoryPrivacyConst,
  MemoryRelationType,
  SpaceItem,
  SpaceType,
} from '../../model/MemoraModels';
import { AppLogger } from '../../utils/AppLogger';
import { NativeKitsService } from '../harmony/NativeKitsService';
import {
  BoundedSingleFlightCache,
  HttpClient,
  MemoraEndpoints,
} from '../network/HttpClient';

interface PresignUploadResponse {
  objectKey: string;
  uploadUrl: string;
}

interface CreateSpaceBody {
  name: string;
  spaceType: SpaceType;
}

interface JoinSpaceBody {
  inviteCode: string;
}

interface LinkMemoriesBody {
  spaceId: string;
  fromMemoryId: string;
  toMemoryId: string;
  relationType: MemoryRelationType;
}

interface RegisterPushTokenBody {
  deviceId: string;
  pushToken: string;
  proactivePushEnabled: boolean;
  dailyPushCap: number;
}

interface ContextRecommendationsBody {
  latitude?: number;
  longitude?: number;
  businessDistrict?: string;
  limit: number;
}

interface UpsertMemoryBody {
  memoryId: string;
  spaceId: string;
  threadId?: string;
  lifecycle: MemoryLifecycle;
  expireArchiveAt?: string;
  title: string;
  userNote: string;
  attachedUrl?: string;
  location?: LocationContext;
  aiFields?: ExtractedFields;
  userFields?: ExtractedFields;
}

interface PresignUploadBody {
  spaceId: string;
  mimeType: string;
  byteSize: number;
  sha256: string;
  kind: string;
}

interface RegisterAssetBody {
  memoryId: string;
  spaceId: string;
  sha256: string;
  s3OriginalKey: string;
  mimeType: string;
  byteSize: number;
  ocrText: string;
}

const SPACES_CACHE_TTL_MS: number = 30000;
const RECOMMENDATIONS_CACHE_TTL_MS: number = 45000;
const PRESIGN_UPLOAD_CACHE_TTL_MS: number = 240000;

/**
 * Local-First sync client communicating with live AWS memora-server (Aurora DSQL + Private S3).
 * Uses BoundedSingleFlightCache to coalesce concurrent timeline/space refreshes and reuse
 * short-lived S3 presigned upload slots across retries.
 */
export class SyncService {
  private static instance: SyncService | null = null;
  private readonly serverBaseUrl: string;
  private readonly spacesCache: BoundedSingleFlightCache<SpaceItem[]> =
    new BoundedSingleFlightCache<SpaceItem[]>(8, SPACES_CACHE_TTL_MS);
  private readonly recommendationsCache: BoundedSingleFlightCache<ContextRecommendation[]> =
    new BoundedSingleFlightCache<ContextRecommendation[]>(32, RECOMMENDATIONS_CACHE_TTL_MS);
  private readonly presignUploadCache: BoundedSingleFlightCache<PresignUploadResponse> =
    new BoundedSingleFlightCache<PresignUploadResponse>(64, PRESIGN_UPLOAD_CACHE_TTL_MS);

  private constructor(serverBaseUrl: string) {
    this.serverBaseUrl = HttpClient.normalizeBaseUrl(serverBaseUrl);
  }

  static getInstance(): SyncService {
    if (SyncService.instance === null) {
      SyncService.instance = new SyncService(AppConfig.SERVER_BASE_URL);
    }
    return SyncService.instance;
  }

  invalidateAllCaches(): void {
    this.spacesCache.clear();
    this.recommendationsCache.clear();
    this.presignUploadCache.clear();
  }

  private static tokenBucketKey(accessToken: string): string {
    return accessToken.length > 16 ? accessToken.slice(-16) : accessToken;
  }

  private static buildRecommendationCacheKey(
    accessToken: string,
    latitude?: number,
    longitude?: number,
    businessDistrict?: string
  ): string {
    const latGrid: number = latitude !== undefined ? Math.round(latitude * 1000) : -1;
    const lngGrid: number = longitude !== undefined ? Math.round(longitude * 1000) : -1;
    const district: string = businessDistrict !== undefined ? businessDistrict.trim() : '';
    return `${SyncService.tokenBucketKey(accessToken)}|${latGrid}|${lngGrid}|${district}`;
  }

  async listSpaces(accessToken: string): Promise<SpaceItem[]> {
    const key: string = SyncService.tokenBucketKey(accessToken);
    return this.spacesCache.getOrFetch(key, async (): Promise<SpaceItem[]> => {
      const raw: string = await HttpClient.requestText({
        url: `${this.serverBaseUrl}${MemoraEndpoints.SPACES}`,
        method: http.RequestMethod.GET,
        accessToken,
        errorPrefix: 'LIST_SPACES_FAILED',
      });
      const data: Record<string, Object> = HttpClient.parseJsonObject(raw, 'LIST_SPACES_INVALID_RESPONSE');
      const rawSpaces: Object | null | undefined = data['spaces'];
      return Array.isArray(rawSpaces) ? (rawSpaces as SpaceItem[]) : [];
    });
  }

  async createSpace(accessToken: string, name: string, spaceType: SpaceType): Promise<SpaceItem> {
    const body: CreateSpaceBody = { name, spaceType };
    const raw: string = await HttpClient.requestText({
      url: `${this.serverBaseUrl}${MemoraEndpoints.SPACES}`,
      method: http.RequestMethod.POST,
      accessToken,
      bodyJson: JSON.stringify(body),
      expectedStatus: 201,
      errorPrefix: 'CREATE_SPACE_FAILED',
    });
    const data: Record<string, Object> = HttpClient.parseJsonObject(raw, 'CREATE_SPACE_INVALID_RESPONSE');
    const rawSpace: Object | null | undefined = data['space'];
    if (rawSpace === undefined || rawSpace === null) {
      throw new Error('CREATE_SPACE_INVALID_RESPONSE');
    }
    this.spacesCache.invalidate(SyncService.tokenBucketKey(accessToken));
    return rawSpace as SpaceItem;
  }

  async joinSharedSpace(accessToken: string, inviteCode: string): Promise<SpaceItem> {
    const body: JoinSpaceBody = { inviteCode };
    const raw: string = await HttpClient.requestText({
      url: `${this.serverBaseUrl}${MemoraEndpoints.SPACES_JOIN}`,
      method: http.RequestMethod.POST,
      accessToken,
      bodyJson: JSON.stringify(body),
      errorPrefix: 'JOIN_SPACE_FAILED',
    });
    const data: Record<string, Object> = HttpClient.parseJsonObject(raw, 'JOIN_SPACE_INVALID_RESPONSE');
    const rawSpace: Object | null | undefined = data['space'];
    if (rawSpace === undefined || rawSpace === null) {
      throw new Error('JOIN_SPACE_INVALID_RESPONSE');
    }
    this.spacesCache.invalidate(SyncService.tokenBucketKey(accessToken));
    return rawSpace as SpaceItem;
  }

  async linkMemories(
    accessToken: string,
    spaceId: string,
    fromMemoryId: string,
    toMemoryId: string,
    relationType: MemoryRelationType
  ): Promise<MemoryLink> {
    const body: LinkMemoriesBody = { spaceId, fromMemoryId, toMemoryId, relationType };
    const raw: string = await HttpClient.requestText({
      url: `${this.serverBaseUrl}${MemoraEndpoints.LINKS}`,
      method: http.RequestMethod.POST,
      accessToken,
      bodyJson: JSON.stringify(body),
      expectedStatus: 201,
      errorPrefix: 'LINK_MEMORIES_FAILED',
    });
    const data: Record<string, Object> = HttpClient.parseJsonObject(raw, 'LINK_MEMORIES_INVALID_RESPONSE');
    const rawLink: Object | null | undefined = data['link'];
    if (rawLink === undefined || rawLink === null) {
      throw new Error('LINK_MEMORIES_INVALID_RESPONSE');
    }
    return rawLink as MemoryLink;
  }

  async registerPushToken(
    accessToken: string,
    deviceId: string,
    pushToken: string
  ): Promise<void> {
    if (pushToken.length === 0) {
      return;
    }
    const body: RegisterPushTokenBody = {
      deviceId,
      pushToken,
      proactivePushEnabled: true,
      dailyPushCap: AppConfig.DEFAULT_PROACTIVE_PUSH_CAP,
    };
    await HttpClient.requestText({
      url: `${this.serverBaseUrl}${MemoraEndpoints.DEVICES_PUSH_TOKEN}`,
      method: http.RequestMethod.POST,
      accessToken,
      bodyJson: JSON.stringify(body),
      errorPrefix: 'REGISTER_PUSH_TOKEN_FAILED',
    });
  }

  async fetchCloudContextRecommendations(
    accessToken: string,
    latitude?: number,
    longitude?: number,
    businessDistrict?: string
  ): Promise<ContextRecommendation[]> {
    const cacheKey: string = SyncService.buildRecommendationCacheKey(
      accessToken,
      latitude,
      longitude,
      businessDistrict
    );
    try {
      return await this.recommendationsCache.getOrFetch(
        cacheKey,
        async (): Promise<ContextRecommendation[]> => {
          const body: ContextRecommendationsBody = {
            latitude,
            longitude,
            businessDistrict,
            limit: 3,
          };
          const raw: string = await HttpClient.requestText({
            url: `${this.serverBaseUrl}${MemoraEndpoints.RECOMMENDATIONS_CONTEXT}`,
            method: http.RequestMethod.POST,
            accessToken,
            bodyJson: JSON.stringify(body),
            errorPrefix: 'FETCH_CONTEXT_RECOMMENDATIONS_FAILED',
          });
          const data: Record<string, Object> = HttpClient.parseJsonObject(
            raw,
            'FETCH_CONTEXT_RECOMMENDATIONS_INVALID_RESPONSE'
          );
          const rawListObj: Object | null | undefined = data['recommendations'];
          const rawList: Array<Record<string, Object>> = Array.isArray(rawListObj)
            ? (rawListObj as Array<Record<string, Object>>)
            : [];
          const out: ContextRecommendation[] = [];
          for (let i: number = 0; i < rawList.length; i++) {
            const item: Record<string, Object> = rawList[i];
            const rec: ContextRecommendation = {
              id: `cloud_${String(item['memoryId'] ?? i)}`,
              triggerType: item['triggerType'] === 'geofence' ? 'geofence' : 'deadline',
              bannerLabel: `${String(item['pushTitle'] ?? '为你想起')} · ${String(item['title'] ?? '')}`,
              pushTitle: String(item['pushTitle'] ?? '拾忆提醒'),
              pushBody: String(item['pushBody'] ?? ''),
              targetMemoryId: String(item['memoryId'] ?? ''),
              matchedCount: rawList.length,
            };
            out.push(rec);
          }
          return out;
        }
      );
    } catch (_err) {
      AppLogger.warn('SyncService', 'Failed to fetch cloud context recommendations');
      return [];
    }
  }

  async syncMemoryAndImageToAws(
    accessToken: string,
    cloudSpaceId: string,
    card: MemoryCard,
    localSandboxPath: string,
    byteSize: number
  ): Promise<void> {
    if (card.privacy === MemoryPrivacyConst.LOCAL_ONLY) {
      return;
    }

    // 1. Upsert memory metadata + location context to Aurora DSQL
    const memoryBody: UpsertMemoryBody = {
      memoryId: card.memoryId,
      spaceId: cloudSpaceId,
      threadId: card.threadId,
      lifecycle: card.lifecycle,
      expireArchiveAt: card.expireArchiveAt,
      title: card.title,
      userNote: card.userNote,
      attachedUrl: card.attachedUrl,
      location: card.location,
      aiFields: card.aiFields,
      userFields: card.userFields,
    };
    await HttpClient.requestText({
      url: `${this.serverBaseUrl}${MemoraEndpoints.MEMORIES}`,
      method: http.RequestMethod.POST,
      accessToken,
      bodyJson: JSON.stringify(memoryBody),
      errorPrefix: 'UPSERT_MEMORY_FAILED',
    });

    // 2. If a real local image file exists, request/reuse bounded S3 presigned PUT URL & upload directly
    if (localSandboxPath.length > 0 && byteSize > 0) {
      const digestKey: string = `mem_${card.memoryId}`;
      const presignCacheKey: string = `${cloudSpaceId}|${digestKey}|${byteSize}`;
      let presign: PresignUploadResponse | null = null;
      try {
        presign = await this.presignUploadCache.getOrFetch(
          presignCacheKey,
          async (): Promise<PresignUploadResponse> => {
            const presignBody: PresignUploadBody = {
              spaceId: cloudSpaceId,
              mimeType: 'image/jpeg',
              byteSize,
              sha256: digestKey,
              kind: 'original',
            };
            const presignRaw: string = await HttpClient.requestText({
              url: `${this.serverBaseUrl}${MemoraEndpoints.ASSETS_PRESIGN_UPLOAD}`,
              method: http.RequestMethod.POST,
              accessToken,
              bodyJson: JSON.stringify(presignBody),
              errorPrefix: 'PRESIGN_UPLOAD_FAILED',
            });
            const presignObj: Record<string, Object> = HttpClient.parseJsonObject(
              presignRaw,
              'PRESIGN_UPLOAD_INVALID_RESPONSE'
            );
            const objectKey: string = String(presignObj['objectKey'] ?? '');
            const uploadUrl: string = String(presignObj['uploadUrl'] ?? '');
            if (objectKey.length === 0 || uploadUrl.length === 0) {
              throw new Error('PRESIGN_UPLOAD_INVALID_RESPONSE');
            }
            const slot: PresignUploadResponse = { objectKey, uploadUrl };
            return slot;
          }
        );
      } catch (_err) {
        AppLogger.warn('SyncService', 'Presign upload request failed; memory metadata synced without asset');
      }

      if (presign !== null) {
        await NativeKitsService.uploadFileToPresignedS3(
          localSandboxPath,
          presign.uploadUrl,
          'image/jpeg'
        );
        const assetBody: RegisterAssetBody = {
          memoryId: card.memoryId,
          spaceId: cloudSpaceId,
          sha256: digestKey,
          s3OriginalKey: presign.objectKey,
          mimeType: 'image/jpeg',
          byteSize,
          ocrText: card.ocrText,
        };
        await HttpClient.requestText({
          url: `${this.serverBaseUrl}${MemoraEndpoints.ASSETS}`,
          method: http.RequestMethod.POST,
          accessToken,
          bodyJson: JSON.stringify(assetBody),
          errorPrefix: 'REGISTER_ASSET_FAILED',
        });
        this.presignUploadCache.invalidate(presignCacheKey);
      }
    }
  }
}
