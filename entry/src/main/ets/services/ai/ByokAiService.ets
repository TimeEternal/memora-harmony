import { http } from '@kit.NetworkKit';
import { ByokConfig, ExtractedFields } from '../../model/MemoraModels';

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
    for (let i = 0; i < SENSITIVE_PATTERNS.length; i++) {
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

    const endpoint = `${config.baseUrl.replace(/\/$/, '')}/chat/completions`;
    const req = http.createHttp();
    try {
      const resp = await req.request(endpoint, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${apiKey}`,
          'X-Title': 'Memora HarmonyOS',
        },
        extraData: JSON.stringify({
          model: config.model,
          messages: [
            { role: 'system', content: BYOK_SYSTEM_PROMPT },
            {
              role: 'user',
              content: `用户备注: ${userNote || '(无)'}\n\nOCR 原文:\n"""\n${ocrText}\n"""`,
            },
          ],
        }),
      });

      if (resp.responseCode !== 200) {
        throw new Error(`BYOK_UPSTREAM_ERROR_${resp.responseCode}`);
      }

      const payload = JSON.parse(String(resp.result)) as Record<string, Object>;
      const choices = payload['choices'] as Array<Record<string, Object>>;
      const msg = choices[0]['message'] as Record<string, string>;
      const rawContent = msg['content'] ?? '{}';
      const start = rawContent.indexOf('{');
      const end = rawContent.lastIndexOf('}');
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

    const req = http.createHttp();
    try {
      const resp = await req.request(`${serverBaseUrl.replace(/\/$/, '')}/v1/ai/free-extract`, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${accessToken}`,
        },
        extraData: JSON.stringify({ ocrText, userNote }),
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
}
