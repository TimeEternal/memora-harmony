import { http } from '@kit.NetworkKit';
import { MemoryCard, MemoryLink, MemoryRelationType, SpaceItem, SpaceType } from '../../model/MemoraModels';

/**
 * Local-First sync client communicating with memora-server for:
 * - Personal & shared spaces (people-level org relationships)
 * - Memory threads & links (content-level org relationships)
 * - Private S3 presigned uploads & incremental cursor sync
 */
export class SyncService {
  private readonly serverBaseUrl: string;

  constructor(serverBaseUrl: string) {
    this.serverBaseUrl = serverBaseUrl.replace(/\/$/, '');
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

  async upsertCloudMemory(accessToken: string, card: MemoryCard): Promise<void> {
    if (card.privacy === 'local_only') {
      // Hard privacy boundary: local-only memories never leave the device
      return;
    }
    const req = http.createHttp();
    try {
      const resp = await req.request(`${this.serverBaseUrl}/v1/memories`, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${accessToken}`,
        },
        extraData: JSON.stringify({
          memoryId: card.memoryId,
          spaceId: card.spaceId,
          threadId: card.threadId,
          lifecycle: card.lifecycle,
          title: card.title,
          userNote: card.userNote,
          attachedUrl: card.attachedUrl,
          aiFields: card.aiFields,
          userFields: card.userFields,
        }),
      });
      if (resp.responseCode !== 200) {
        throw new Error(`UPSERT_MEMORY_FAILED_${resp.responseCode}`);
      }
    } finally {
      req.destroy();
    }
  }
}
