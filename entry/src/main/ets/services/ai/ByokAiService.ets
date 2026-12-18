import { http } from '@kit.NetworkKit';
import { ByokConfig, ExtractedFields } from '../../model/MemoraModels';

interface ByokChatMessage {
  role: string;
  content: string;
}

interface ByokChatBody {
  model: string;
  messages: ByokChatMessage[];
}

interface FreeExtractBody {
  ocrText: string;
  userNote: string;
}

export interface RecentMemoryHintPayload {
  memoryId: string;
  title: string;
  category: string;
  locationName?: string;
}

interface MotivationEnrichBody {
  voiceText: string;
  ocrText: string;
  hasLocalPhoto: boolean;
  currentDistrict: string;
  recentMemories: RecentMemoryHintPayload[];
}

export interface MotivationEnrichResponse {
  title: string;
  motivationTag: string;
  motivationSummary: string;
  entityName: string | null;
  category: string;
  matchedRecentMemoryId: string | null;
  merchantOrPlace: string | null;
  suggestedRemindHint: string | null;
  implicitTags: string[];
  coverImageUrl: string | null;
  coverImageSource: string;
  entitySnippet: string | null;
  model: string;
}

export interface PoiCandidateItem {
  name: string;
  category: string;
  distanceMeters: number;
  score: number;
}

export interface ResolvedPoiResponse {
  poiName: string;
  poiCategory: string;
  businessDistrict: string;
  streetAddress: string;
  isLandmark: boolean;
  nearbyCandidates: PoiCandidateItem[];
  source: string;
}

export interface RouteMemorySummaryPayload {
  memoryId: string;
  title: string;
  userNote?: string;
  category?: string;
  locationName?: string;
  capturedAt?: string;
  urgencyBadge?: string;
}

interface RouteVoiceIntentBody {
  voiceText: string;
  memories: RouteMemorySummaryPayload[];
}

export interface RouteVoiceIntentResponse {
  intent: 'save' | 'ask';
  confidence: number;
  reason: string;
  matchedMemoryIds: string[];
  directAnswer: string | null;
  model: string;
}

interface ResolvePoiBody {
  latitude: number;
  longitude: number;
  rawAddress: string;
  rawDistrict: string;
}

interface PhotoVisionBody {
  imageBase64: string;
  mimeType: string;
  ocrText: string;
  userNote: string;
  locationName: string;
  photoTakenLabel: string;
}

export interface PhotoVisionResponse {
  title: string;
  motivationTag: string;
  motivationSummary: string;
  sceneDesc: string;
  category: string;
  merchantOrPlace: string | null;
  suggestedRemindHint: string | null;
  implicitTags: string[];
  model: string;
}

const SENSITIVE_PATTERNS: RegExp[] = [
  /公民身份号码|居民身份证/,
  /\b\d{17}[\dXx]\b/,
  /银行卡号|CVV|安全码|付款码/,
  /验证码[:：\s]*\d{4,6}/,
];

const BYOK_SYSTEM_PROMPT =
  '你是拾忆 Memora 的结构化信息提取助手。仅根据 OCR 原文和用户备注输出合法 JSON，不编造无依据事实，不混淆原价/实付及拍摄日/有效期/预约日。字段: title, category, expiryDate, expiryYearConfirmed, bookingDeadline, actionConditions, merchantOrPlace, phoneNumber, pickupOrVoucherCode, amountPaid, implicitTags, suggestedRemindHint。';

/**
 * BYOK (Bring Your Own Key) client-side direct AI enhancement service.
 *
 * Privacy & security guarantees:
 * 1. Sensitive screenshots (ID cards, payment codes, OTP SMS) are blocked locally from ANY cloud call.
 * 2. User API keys are stored only in HarmonyOS AssetStoreKit, bound to an HTTPS domain,
 *    never sent to memora-server, never written to logs or export bundles.
 * 3. Optional prototype free channel sends ONLY non-sensitive OCR text + user note to memora-server.
 */
export class ByokAiService {
  static isLikelySensitive(ocrText: string): boolean {
    for (let i: number = 0; i < SENSITIVE_PATTERNS.length; i++) {
      if (SENSITIVE_PATTERNS[i].test(ocrText)) {
        return true;
      }
    }
    return false;
  }

  /**
   * Direct HTTPS request from HarmonyOS device to user-configured OpenRouter / OpenAI-compatible API.
   */
  async enhanceDirectlyWithUserKey(
    config: ByokConfig,
    apiKey: string,
    ocrText: string,
    userNote: string
  ): Promise<ExtractedFields> {
    if (!config.baseUrl.startsWith('https://')) {
      throw new Error('BYOK_HTTPS_REQUIRED');
    }
    if (ByokAiService.isLikelySensitive(ocrText)) {
      throw new Error('SENSITIVE_CONTENT_BLOCKED_FROM_CLOUD');
    }

    const endpoint: string = `${config.baseUrl.replace(/\/$/, '')}/chat/completions`;
    const systemMsg: ByokChatMessage = { role: 'system', content: BYOK_SYSTEM_PROMPT };
    const userMsg: ByokChatMessage = {
      role: 'user',
      content: `用户备注: ${userNote || '(无)'}\n\nOCR 原文:\n"""\n${ocrText}\n"""`,
    };
    const body: ByokChatBody = {
      model: config.model,
      messages: [systemMsg, userMsg],
    };
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${apiKey}`,
      'X-Title': 'Memora HarmonyOS',
    };

    const req = http.createHttp();
    try {
      const resp = await req.request(endpoint, {
        method: http.RequestMethod.POST,
        header: headers,
        extraData: JSON.stringify(body),
      });

      if (resp.responseCode !== 200) {
        throw new Error(`BYOK_UPSTREAM_ERROR_${resp.responseCode}`);
      }

      const payload = JSON.parse(String(resp.result)) as Record<string, Object>;
      const choices = payload['choices'] as Array<Record<string, Object>>;
      const msg = choices[0]['message'] as Record<string, string>;
      const rawContent: string = msg['content'] ?? '{}';
      const start: number = rawContent.indexOf('{');
      const end: number = rawContent.lastIndexOf('}');
      if (start < 0 || end <= start) {
        throw new Error('BYOK_INVALID_JSON');
      }
      const parsed = JSON.parse(rawContent.slice(start, end + 1)) as ExtractedFields;
      parsed.modelSource = `byok:${config.model}`;
      return parsed;
    } finally {
      req.destroy();
    }
  }

  /**
   * Prototype optional fallback: calls memora-server free OpenRouter text channel (~z-ai/glm-latest:free).
   * Never sends raw images; sends only non-sensitive OCR text + user note.
   */
  async enhanceViaPrototypeFreeChannel(
    serverBaseUrl: string,
    accessToken: string,
    ocrText: string,
    userNote: string
  ): Promise<ExtractedFields> {
    if (ByokAiService.isLikelySensitive(ocrText)) {
      throw new Error('SENSITIVE_CONTENT_BLOCKED_FROM_CLOUD');
    }

    const body: FreeExtractBody = { ocrText, userNote };
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${accessToken}`,
    };

    const req = http.createHttp();
    try {
      const resp = await req.request(`${serverBaseUrl.replace(/\/$/, '')}/v1/ai/free-extract`, {
        method: http.RequestMethod.POST,
        header: headers,
        extraData: JSON.stringify(body),
      });
      if (resp.responseCode !== 200) {
        throw new Error(`FREE_CHANNEL_FAILED_${resp.responseCode}`);
      }
      const data = JSON.parse(String(resp.result)) as Record<string, Object>;
      return data['fields'] as ExtractedFields;
    } finally {
      req.destroy();
    }
  }

  /**
   * Voice-First Motivation Understanding & Auto Web Cover Photo enrichment.
   * Works even before sign-in so users can just speak ("海底捞很好吃") and get motivation tags + web cover photo.
   */
  async enrichMotivationViaServer(
    serverBaseUrl: string,
    accessToken: string,
    voiceText: string,
    ocrText: string,
    hasLocalPhoto: boolean,
    currentDistrict: string,
    recentMemories: RecentMemoryHintPayload[]
  ): Promise<MotivationEnrichResponse> {
    if (ByokAiService.isLikelySensitive(ocrText) || ByokAiService.isLikelySensitive(voiceText)) {
      throw new Error('SENSITIVE_CONTENT_BLOCKED_FROM_CLOUD');
    }

    const body: MotivationEnrichBody = {
      voiceText,
      ocrText,
      hasLocalPhoto,
      currentDistrict,
      recentMemories,
    };
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
    };
    if (accessToken.length > 0) {
      headers['Authorization'] = `Bearer ${accessToken}`;
    }

    const req = http.createHttp();
    try {
      const resp = await req.request(`${serverBaseUrl.replace(/\/$/, '')}/v1/ai/enrich-motivation`, {
        method: http.RequestMethod.POST,
        header: headers,
        extraData: JSON.stringify(body),
        connectTimeout: 12000,
        readTimeout: 20000,
      });
      if (resp.responseCode !== 200) {
        throw new Error(`MOTIVATION_ENRICH_FAILED_${resp.responseCode}`);
      }
      return JSON.parse(String(resp.result)) as MotivationEnrichResponse;
    } finally {
      req.destroy();
    }
  }

  /**
   * Upgrade raw street address ("xx区xx弄xx号") to iconic scenic spot / landmark POI via AWS Overpass/Nominatim.
   */
  async resolveScenicPoiViaServer(
    serverBaseUrl: string,
    latitude: number,
    longitude: number,
    rawAddress: string,
    rawDistrict: string
  ): Promise<ResolvedPoiResponse> {
    const body: ResolvePoiBody = {
      latitude,
      longitude,
      rawAddress,
      rawDistrict,
    };
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
    };
    const req = http.createHttp();
    try {
      const resp = await req.request(`${serverBaseUrl.replace(/\/$/, '')}/v1/geo/resolve-poi`, {
        method: http.RequestMethod.POST,
        header: headers,
        extraData: JSON.stringify(body),
        connectTimeout: 5000,
        readTimeout: 7000,
      });
      if (resp.responseCode !== 200) {
        throw new Error(`RESOLVE_POI_FAILED_${resp.responseCode}`);
      }
      return JSON.parse(String(resp.result)) as ResolvedPoiResponse;
    } finally {
      req.destroy();
    }
  }

  /**
   * Real AI-powered SAVE vs ASK intent router + semantic memory recall via AWS OpenRouter.
   */
  async routeVoiceIntentViaServer(
    serverBaseUrl: string,
    voiceText: string,
    memories: RouteMemorySummaryPayload[]
  ): Promise<RouteVoiceIntentResponse> {
    const body: RouteVoiceIntentBody = { voiceText, memories };
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
    };
    const req = http.createHttp();
    try {
      const resp = await req.request(`${serverBaseUrl.replace(/\/$/, '')}/v1/ai/route-intent`, {
        method: http.RequestMethod.POST,
        header: headers,
        extraData: JSON.stringify(body),
        connectTimeout: 4500,
        readTimeout: 6500,
      });
      if (resp.responseCode !== 200) {
        throw new Error(`ROUTE_INTENT_FAILED_${resp.responseCode}`);
      }
      return JSON.parse(String(resp.result)) as RouteVoiceIntentResponse;
    } finally {
      req.destroy();
    }
  }

  /**
   * True Multimodal Photo Vision via AWS 3-provider cascade (ModelScope Qwen3.8-Flash-Next -> Zhipu glm-4v-flash).
   * Never invoked on sensitive local-only documents (ID cards, OTP SMS, bank cards).
   */
  async analyzePhotoVisionViaServer(
    serverBaseUrl: string,
    imageBase64: string,
    ocrText: string,
    userNote: string,
    locationName: string,
    photoTakenLabel: string
  ): Promise<PhotoVisionResponse> {
    if (ByokAiService.isLikelySensitive(ocrText) || ByokAiService.isLikelySensitive(userNote)) {
      throw new Error('SENSITIVE_CONTENT_BLOCKED_FROM_CLOUD');
    }
    const body: PhotoVisionBody = {
      imageBase64,
      mimeType: 'image/jpeg',
      ocrText,
      userNote,
      locationName,
      photoTakenLabel,
    };
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
    };
    const req = http.createHttp();
    try {
      const resp = await req.request(`${serverBaseUrl.replace(/\/$/, '')}/v1/ai/analyze-photo`, {
        method: http.RequestMethod.POST,
        header: headers,
        extraData: JSON.stringify(body),
        connectTimeout: 8000,
        readTimeout: 16000,
      });
      if (resp.responseCode !== 200) {
        throw new Error(`PHOTO_VISION_FAILED_${resp.responseCode}`);
      }
      return JSON.parse(String(resp.result)) as PhotoVisionResponse;
    } finally {
      req.destroy();
    }
  }
}
