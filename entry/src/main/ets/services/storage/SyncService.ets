import { http } from '@kit.NetworkKit';
import { AppConfig } from '../../config/AppConfig';
import {
  ContextRecommendation,
  MemoryCard,
  MemoryLink,
  MemoryRelationType,
  SpaceItem,
  SpaceType,
} from '../../model/MemoraModels';
import { NativeKitsService } from '../harmony/NativeKitsService';

interface PresignUploadResponse {
  objectKey: string;
  uploadUrl: string;
}

/**
 * Local-First sync client communicating with live AWS memora-server (Aurora DSQL + Private S3).
 */
export class SyncService {
  private static instance: SyncService | null = null;
  private readonly serverBaseUrl: string;

  private constructor(serverBaseUrl: string) {
    this.serverBaseUrl = serverBaseUrl.replace(/\/$/, '');
  }

  static getInstance(): SyncService {
    if (SyncService.instance === null) {
      SyncService.instance = new SyncService(AppConfig.SERVER_BASE_URL);
    }
    return SyncService.instance;
  }

  async listSpaces(accessToken: string): Promise<SpaceItem[]> {
    const req = http.createHttp();
    try {
      const resp = await req.request(`${this.serverBaseUrl}/v1/spaces`, {
        method: http.RequestMethod.GET,
        header: { 'Authorization': `Bearer ${accessToken}` },
      });
      if (resp.responseCode !== 200) {
        throw new Error(`LIST_SPACES_FAILED_${resp.responseCode}`);
      }
      const data = JSON.parse(String(resp.result)) as Record<string, Object>;
      return (data['spaces'] as SpaceItem[]) ?? [];
    } finally {
      req.destroy();
    }
  }

  async createSpace(accessToken: string, name: string, spaceType: SpaceType): Promise<SpaceItem> {
    const req = http.createHttp();
    try {
      const resp = await req.request(`${this.serverBaseUrl}/v1/spaces`, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${accessToken}`,
        },
        extraData: JSON.stringify({ name, spaceType }),
      });
      if (resp.responseCode !== 201) {
        throw new Error(`CREATE_SPACE_FAILED_${resp.responseCode}`);
      }
      const data = JSON.parse(String(resp.result)) as Record<string, Object>;
      return data['space'] as SpaceItem;
    } finally {
      req.destroy();
    }
  }

  async joinSharedSpace(accessToken: string, inviteCode: string): Promise<SpaceItem> {
    const req = http.createHttp();
    try {
      const resp = await req.request(`${this.serverBaseUrl}/v1/spaces/join`, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${accessToken}`,
        },
        extraData: JSON.stringify({ inviteCode }),
      });
      if (resp.responseCode !== 200) {
        throw new Error(`JOIN_SPACE_FAILED_${resp.responseCode}`);
      }
      const data = JSON.parse(String(resp.result)) as Record<string, Object>;
      return data['space'] as SpaceItem;
    } finally {
      req.destroy();
    }
  }

  async linkMemories(
    accessToken: string,
    spaceId: string,
    fromMemoryId: string,
    toMemoryId: string,
    relationType: MemoryRelationType
  ): Promise<MemoryLink> {
    const req = http.createHttp();
    try {
      const resp = await req.request(`${this.serverBaseUrl}/v1/links`, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${accessToken}`,
        },
        extraData: JSON.stringify({ spaceId, fromMemoryId, toMemoryId, relationType }),
      });
      if (resp.responseCode !== 201) {
        throw new Error(`LINK_MEMORIES_FAILED_${resp.responseCode}`);
      }
      const data = JSON.parse(String(resp.result)) as Record<string, Object>;
      return data['link'] as MemoryLink;
    } finally {
      req.destroy();
    }
  }

  async registerPushToken(
    accessToken: string,
    deviceId: string,
    pushToken: string
  ): Promise<void> {
    if (pushToken.length === 0) {
      return;
    }
    const req = http.createHttp();
    try {
      await req.request(`${this.serverBaseUrl}/v1/devices/push-token`, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${accessToken}`,
        },
        extraData: JSON.stringify({
          deviceId,
          pushToken,
          proactivePushEnabled: true,
          dailyPushCap: AppConfig.DEFAULT_PROACTIVE_PUSH_CAP,
        }),
      });
    } finally {
      req.destroy();
    }
  }

  async fetchCloudContextRecommendations(
    accessToken: string,
    latitude?: number,
    longitude?: number,
    businessDistrict?: string
  ): Promise<ContextRecommendation[]> {
    const req = http.createHttp();
    try {
      const resp = await req.request(`${this.serverBaseUrl}/v1/recommendations/context`, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${accessToken}`,
        },
        extraData: JSON.stringify({ latitude, longitude, businessDistrict, limit: 3 }),
      });
      if (resp.responseCode !== 200) {
        return [];
      }
      const data = JSON.parse(String(resp.result)) as Record<string, Object>;
      const rawList = (data['recommendations'] as Array<Record<string, Object>>) ?? [];
      const out: ContextRecommendation[] = [];
      for (let i: number = 0; i < rawList.length; i++) {
        const item = rawList[i];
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
    } finally {
      req.destroy();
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
    const reqMem = http.createHttp();
    try {
      const resp = await reqMem.request(`${this.serverBaseUrl}/v1/memories`, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${accessToken}`,
        },
        extraData: JSON.stringify({
          memoryId: card.memoryId,
          spaceId: cloudSpaceId,
          threadId: card.threadId,
          lifecycle: card.lifecycle,
          title: card.title,
          userNote: card.userNote,
          attachedUrl: card.attachedUrl,
          location: card.location,
          aiFields: card.aiFields,
          userFields: card.userFields,
        }),
      });
      if (resp.responseCode !== 200) {
        throw new Error(`UPSERT_MEMORY_FAILED_${resp.responseCode}`);
      }
    } finally {
      reqMem.destroy();
    }

    // 2. If a real local image file exists, request short-lived S3 presigned PUT URL & upload directly
    if (localSandboxPath.length > 0 && byteSize > 0) {
      const reqSign = http.createHttp();
      let presign: PresignUploadResponse | null = null;
      try {
        const resp = await reqSign.request(`${this.serverBaseUrl}/v1/assets/presign-upload`, {
          method: http.RequestMethod.POST,
          header: {
            'Content-Type': 'application/json',
            'Authorization': `Bearer ${accessToken}`,
          },
          extraData: JSON.stringify({
            spaceId: cloudSpaceId,
            mimeType: 'image/jpeg',
            byteSize,
            sha256: `mem_${card.memoryId}`,
            kind: 'original',
          }),
        });
        if (resp.responseCode === 200) {
          presign = JSON.parse(String(resp.result)) as PresignUploadResponse;
        }
      } finally {
        reqSign.destroy();
      }

      if (presign !== null) {
        await NativeKitsService.uploadFileToPresignedS3(
          localSandboxPath,
          presign.uploadUrl,
          'image/jpeg'
        );
        const reqAsset = http.createHttp();
        try {
          await reqAsset.request(`${this.serverBaseUrl}/v1/assets`, {
            method: http.RequestMethod.POST,
            header: {
              'Content-Type': 'application/json',
              'Authorization': `Bearer ${accessToken}`,
            },
            extraData: JSON.stringify({
              memoryId: card.memoryId,
              spaceId: cloudSpaceId,
              sha256: `mem_${card.memoryId}`,
              s3OriginalKey: presign.objectKey,
              mimeType: 'image/jpeg',
              byteSize,
              ocrText: card.ocrText,
            }),
          });
        } finally {
          reqAsset.destroy();
        }
      }
    }
  }
}
