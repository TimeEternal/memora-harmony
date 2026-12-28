import { http } from '@kit.NetworkKit';
import { AppConfig } from '../../config/AppConfig';
import {
  ContextRecommendation,
  ExtractedFields,
  LocationContext,
  MemoryCard,
  MemoryLifecycle,
  MemoryLink,
  MemoryRelationType,
  SpaceItem,
  SpaceType,
} from '../../model/MemoraModels';
import { AppLogger } from '../../utils/AppLogger';
import { NativeKitsService } from '../harmony/NativeKitsService';
import { HttpClient } from '../network/HttpClient';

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

/**
 * Local-First sync client communicating with live AWS memora-server (Aurora DSQL + Private S3).
 */
export class SyncService {
  private static instance: SyncService | null = null;
  private readonly serverBaseUrl: string;

  private constructor(serverBaseUrl: string) {
    this.serverBaseUrl = HttpClient.normalizeBaseUrl(serverBaseUrl);
  }

  static getInstance(): SyncService {
    if (SyncService.instance === null) {
      SyncService.instance = new SyncService(AppConfig.SERVER_BASE_URL);
    }
    return SyncService.instance;
  }

  async listSpaces(accessToken: string): Promise<SpaceItem[]> {
    const raw: string = await HttpClient.requestText({
      url: `${this.serverBaseUrl}/v1/spaces`,
      method: http.RequestMethod.GET,
      accessToken,
      errorPrefix: 'LIST_SPACES_FAILED',
    });
    const data: Record<string, Object> = HttpClient.parseJsonObject(raw, 'LIST_SPACES_INVALID_RESPONSE');
    const rawSpaces: Object | null | undefined = data['spaces'];
    return Array.isArray(rawSpaces) ? (rawSpaces as SpaceItem[]) : [];
  }

  async createSpace(accessToken: string, name: string, spaceType: SpaceType): Promise<SpaceItem> {
    const body: CreateSpaceBody = { name, spaceType };
    const raw: string = await HttpClient.requestText({
      url: `${this.serverBaseUrl}/v1/spaces`,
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
    return rawSpace as SpaceItem;
  }

  async joinSharedSpace(accessToken: string, inviteCode: string): Promise<SpaceItem> {
    const body: JoinSpaceBody = { inviteCode };
    const raw: string = await HttpClient.requestText({
      url: `${this.serverBaseUrl}/v1/spaces/join`,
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
      url: `${this.serverBaseUrl}/v1/links`,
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
      url: `${this.serverBaseUrl}/v1/devices/push-token`,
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
    const body: ContextRecommendationsBody = {
      latitude,
      longitude,
      businessDistrict,
      limit: 3,
    };
    try {
      const raw: string = await HttpClient.requestText({
        url: `${this.serverBaseUrl}/v1/recommendations/context`,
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
        out.push({
          id: `cloud_${String(item['memoryId'] ?? i)}`,
          triggerType: item['triggerType'] === 'geofence' ? 'geofence' : 'deadline',
          bannerLabel: `${String(item['pushTitle'] ?? '为你想起')} · ${String(item['title'] ?? '')}`,
          pushTitle: String(item['pushTitle'] ?? '拾忆提醒'),
          pushBody: String(item['pushBody'] ?? ''),
          targetMemoryId: String(item['memoryId'] ?? ''),
          matchedCount: rawList.length,
        });
      }
      return out;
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
    if (card.privacy === 'local_only') {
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
      url: `${this.serverBaseUrl}/v1/memories`,
      method: http.RequestMethod.POST,
      accessToken,
      bodyJson: JSON.stringify(memoryBody),
      errorPrefix: 'UPSERT_MEMORY_FAILED',
    });

    // 2. If a real local image file exists, request short-lived S3 presigned PUT URL & upload directly
    if (localSandboxPath.length > 0 && byteSize > 0) {
      const presignBody: PresignUploadBody = {
        spaceId: cloudSpaceId,
        mimeType: 'image/jpeg',
        byteSize,
        sha256: `mem_${card.memoryId}`,
        kind: 'original',
      };
      let presign: PresignUploadResponse | null = null;
      try {
        const presignRaw: string = await HttpClient.requestText({
          url: `${this.serverBaseUrl}/v1/assets/presign-upload`,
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
        if (objectKey.length > 0 && uploadUrl.length > 0) {
          presign = { objectKey, uploadUrl };
        }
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
          sha256: `mem_${card.memoryId}`,
          s3OriginalKey: presign.objectKey,
          mimeType: 'image/jpeg',
          byteSize,
          ocrText: card.ocrText,
        };
        await HttpClient.requestText({
          url: `${this.serverBaseUrl}/v1/assets`,
          method: http.RequestMethod.POST,
          accessToken,
          bodyJson: JSON.stringify(assetBody),
          errorPrefix: 'REGISTER_ASSET_FAILED',
        });
      }
    }
  }
}
