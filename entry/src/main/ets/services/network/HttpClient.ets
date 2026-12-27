import { http } from '@kit.NetworkKit';

export interface HttpJsonRequestOptions {
  url: string;
  method: http.RequestMethod;
  accessToken?: string;
  extraHeaders?: Record<string, string>;
  bodyJson?: string;
  expectedStatus?: number;
  errorPrefix: string;
  connectTimeout?: number;
  readTimeout?: number;
}

const DEFAULT_CONNECT_TIMEOUT_MS: number = 10000;
const DEFAULT_READ_TIMEOUT_MS: number = 15000;

/**
 * Shared ArkTS-strict HTTP helper built on @kit.NetworkKit.
 * Guarantees http.HttpRequest cleanup in finally, explicit timeouts, typed headers,
 * and consistent HTTP status / JSON parsing validation across all services.
 */
export class HttpClient {
  static normalizeBaseUrl(rawUrl: string): string {
    return rawUrl.trim().replace(/\/+$/, '');
  }

  static buildHeaders(
    hasJsonBody: boolean,
    accessToken?: string,
    extraHeaders?: Record<string, string>
  ): Record<string, string> {
    const headers: Record<string, string> = {};
    if (hasJsonBody) {
      headers['Content-Type'] = 'application/json';
    }
    if (accessToken !== undefined && accessToken.length > 0) {
      headers['Authorization'] = `Bearer ${accessToken}`;
    }
    if (extraHeaders !== undefined) {
      const keys: string[] = Object.keys(extraHeaders);
      for (let i: number = 0; i < keys.length; i++) {
        const key: string = keys[i];
        headers[key] = extraHeaders[key];
      }
    }
    return headers;
  }

  static async requestText(options: HttpJsonRequestOptions): Promise<string> {
    const hasBody: boolean = options.bodyJson !== undefined && options.bodyJson.length > 0;
    const headers: Record<string, string> = HttpClient.buildHeaders(
      hasBody,
      options.accessToken,
      options.extraHeaders
    );
    const requestOptions: http.HttpRequestOptions = {
      method: options.method,
      header: headers,
      connectTimeout: options.connectTimeout ?? DEFAULT_CONNECT_TIMEOUT_MS,
      readTimeout: options.readTimeout ?? DEFAULT_READ_TIMEOUT_MS,
    };
    if (hasBody) {
      requestOptions.extraData = options.bodyJson;
    }

    const req: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await req.request(options.url, requestOptions);
      const expected: number = options.expectedStatus ?? 200;
      if (resp.responseCode !== expected) {
        throw new Error(`${options.errorPrefix}_${resp.responseCode}`);
      }
      return String(resp.result);
    } finally {
      req.destroy();
    }
  }

  static parseJsonObject(raw: string, errorCode: string): Record<string, Object> {
    try {
      const parsed: Object | null | undefined = JSON.parse(raw) as Object | null | undefined;
      if (parsed === null || parsed === undefined || typeof parsed !== 'object') {
        throw new Error(errorCode);
      }
      return parsed as Record<string, Object>;
    } catch (_err) {
      throw new Error(errorCode);
    }
  }
}
