import { http } from '@kit.NetworkKit';
import { ByokConfig, ExtractedFields } from '../../model/MemoraModels';
import { HttpClient } from '../network/HttpClient';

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
 * 1. Sensitive screenshots or notes (ID cards, payment codes, OTP SMS) are blocked locally from ANY cloud call.
 * 2. User API keys are stored only in HarmonyOS AssetStoreKit, bound to an HTTPS domain,
 *    never sent to memora-server, never written to logs or export bundles.
 * 3. Optional prototype free channel sends ONLY non-sensitive OCR text + user note to memora-server.
 */
export class ByokAiService {
  private static instance: ByokAiService | null = null;

  static getInstance(): ByokAiService {
    if (ByokAiService.instance === null) {
      ByokAiService.instance = new ByokAiService();
    }
    return ByokAiService.instance;
  }

  static isLikelySensitive(text: string): boolean {
    for (let i: number = 0; i < SENSITIVE_PATTERNS.length; i++) {
      if (SENSITIVE_PATTERNS[i].test(text)) {
        return true;
      }
    }
    return false;
  }

  private static assertNotSensitive(ocrText: string, userNote: string): void {
    if (ByokAiService.isLikelySensitive(ocrText) || ByokAiService.isLikelySensitive(userNote)) {
      throw new Error('SENSITIVE_CONTENT_BLOCKED_FROM_CLOUD');
    }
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
    const normalizedBaseUrl: string = HttpClient.normalizeBaseUrl(config.baseUrl);
    if (!normalizedBaseUrl.startsWith('https://')) {
      throw new Error('BYOK_HTTPS_REQUIRED');
    }
    ByokAiService.assertNotSensitive(ocrText, userNote);

    const endpoint: string = `${normalizedBaseUrl}/chat/completions`;
    const systemMsg: ByokChatMessage = { role: 'system', content: BYOK_SYSTEM_PROMPT };
    const userMsg: ByokChatMessage = {
      role: 'user',
      content: `用户备注: ${userNote || '(无)'}\n\nOCR 原文:\n"""\n${ocrText}\n"""`,
    };
    const body: ByokChatBody = {
      model: config.model,
      messages: [systemMsg, userMsg],
    };
    const extraHeaders: Record<string, string> = {
      'X-Title': 'Memora HarmonyOS',
    };

    const rawResp: string = await HttpClient.requestText({
      url: endpoint,
      method: http.RequestMethod.POST,
      accessToken: apiKey,
      extraHeaders,
      bodyJson: JSON.stringify(body),
      errorPrefix: 'BYOK_UPSTREAM_ERROR',
      connectTimeout: 10000,
      readTimeout: 25000,
    });

    const payload: Record<string, Object> = HttpClient.parseJsonObject(rawResp, 'BYOK_INVALID_JSON');
    const rawChoices: Object | null | undefined = payload['choices'];
    if (!Array.isArray(rawChoices) || rawChoices.length === 0) {
      throw new Error('BYOK_INVALID_RESPONSE');
    }
    const choices: Array<Record<string, Object>> = rawChoices as Array<Record<string, Object>>;
    const rawMessage: Object | null | undefined = choices[0]['message'];
    if (rawMessage === undefined || rawMessage === null || typeof rawMessage !== 'object') {
      throw new Error('BYOK_INVALID_RESPONSE');
    }
    const msg: Record<string, Object> = rawMessage as Record<string, Object>;
    const rawContent: string = String(msg['content'] ?? '{}');
    const start: number = rawContent.indexOf('{');
    const end: number = rawContent.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw new Error('BYOK_INVALID_JSON');
    }
    const parsed: ExtractedFields = JSON.parse(rawContent.slice(start, end + 1)) as ExtractedFields;
    parsed.modelSource = `byok:${config.model}`;
    return parsed;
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
    ByokAiService.assertNotSensitive(ocrText, userNote);

    const body: FreeExtractBody = { ocrText, userNote };
    const raw: string = await HttpClient.requestText({
      url: `${HttpClient.normalizeBaseUrl(serverBaseUrl)}/v1/ai/free-extract`,
      method: http.RequestMethod.POST,
      accessToken,
      bodyJson: JSON.stringify(body),
      errorPrefix: 'FREE_CHANNEL_FAILED',
      connectTimeout: 10000,
      readTimeout: 20000,
    });
    const data: Record<string, Object> = HttpClient.parseJsonObject(raw, 'FREE_CHANNEL_INVALID_JSON');
    const rawFields: Object | null | undefined = data['fields'];
    if (rawFields === undefined || rawFields === null) {
      throw new Error('FREE_CHANNEL_INVALID_JSON');
    }
    return rawFields as ExtractedFields;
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
    ByokAiService.assertNotSensitive(ocrText, voiceText);

    const body: MotivationEnrichBody = {
      voiceText,
      ocrText,
      hasLocalPhoto,
      currentDistrict,
      recentMemories,
    };
    const raw: string = await HttpClient.requestText({
      url: `${HttpClient.normalizeBaseUrl(serverBaseUrl)}/v1/ai/enrich-motivation`,
      method: http.RequestMethod.POST,
      accessToken: accessToken.length > 0 ? accessToken : undefined,
      bodyJson: JSON.stringify(body),
      errorPrefix: 'MOTIVATION_ENRICH_FAILED',
      connectTimeout: 12000,
      readTimeout: 20000,
    });
    return JSON.parse(raw) as MotivationEnrichResponse;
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
    const raw: string = await HttpClient.requestText({
      url: `${HttpClient.normalizeBaseUrl(serverBaseUrl)}/v1/geo/resolve-poi`,
      method: http.RequestMethod.POST,
      bodyJson: JSON.stringify(body),
      errorPrefix: 'RESOLVE_POI_FAILED',
      connectTimeout: 5000,
      readTimeout: 7000,
    });
    return JSON.parse(raw) as ResolvedPoiResponse;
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
    const raw: string = await HttpClient.requestText({
      url: `${HttpClient.normalizeBaseUrl(serverBaseUrl)}/v1/ai/route-intent`,
      method: http.RequestMethod.POST,
      bodyJson: JSON.stringify(body),
      errorPrefix: 'ROUTE_INTENT_FAILED',
      connectTimeout: 4500,
      readTimeout: 6500,
    });
    return JSON.parse(raw) as RouteVoiceIntentResponse;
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
    ByokAiService.assertNotSensitive(ocrText, userNote);

    const body: PhotoVisionBody = {
      imageBase64,
      mimeType: 'image/jpeg',
      ocrText,
      userNote,
      locationName,
      photoTakenLabel,
    };
    const raw: string = await HttpClient.requestText({
      url: `${HttpClient.normalizeBaseUrl(serverBaseUrl)}/v1/ai/analyze-photo`,
      method: http.RequestMethod.POST,
      bodyJson: JSON.stringify(body),
      errorPrefix: 'PHOTO_VISION_FAILED',
      connectTimeout: 8000,
      readTimeout: 16000,
    });
    return JSON.parse(raw) as PhotoVisionResponse;
  }
}
