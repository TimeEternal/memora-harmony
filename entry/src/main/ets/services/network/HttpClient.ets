import { http } from '@kit.NetworkKit';

export interface TimeoutProfileSpec {
  connectMs: number;
  readMs: number;
}

export class ApiTimeoutProfile {
  static readonly FAST_REALTIME: TimeoutProfileSpec = { connectMs: 5000, readMs: 7000 };
  static readonly PHOTO_VISION: TimeoutProfileSpec = { connectMs: 8000, readMs: 16000 };
  static readonly STANDARD: TimeoutProfileSpec = { connectMs: 10000, readMs: 20000 };
  static readonly AI_ENRICH: TimeoutProfileSpec = { connectMs: 12000, readMs: 20000 };
  static readonly BYOK_COMPLETION: TimeoutProfileSpec = { connectMs: 10000, readMs: 25000 };
}

export class MemoraEndpoints {
  static readonly AUTH_HUAWEI: string = '/v1/auth/huawei';
  static readonly AUTH_SMS_SEND: string = '/v1/auth/sms/send';
  static readonly AUTH_SMS_VERIFY: string = '/v1/auth/sms/verify';
  static readonly ACCOUNT: string = '/v1/account';

  static readonly SPACES: string = '/v1/spaces';
  static readonly SPACES_JOIN: string = '/v1/spaces/join';
  static readonly LINKS: string = '/v1/links';
  static readonly DEVICES_PUSH_TOKEN: string = '/v1/devices/push-token';
  static readonly RECOMMENDATIONS_CONTEXT: string = '/v1/recommendations/context';
  static readonly MEMORIES: string = '/v1/memories';
  static readonly ASSETS_PRESIGN_UPLOAD: string = '/v1/assets/presign-upload';
  static readonly ASSETS: string = '/v1/assets';

  static readonly AI_FREE_EXTRACT: string = '/v1/ai/free-extract';
  static readonly AI_ENRICH_MOTIVATION: string = '/v1/ai/enrich-motivation';
  static readonly AI_ROUTE_INTENT: string = '/v1/ai/route-intent';
  static readonly AI_ANALYZE_PHOTO: string = '/v1/ai/analyze-photo';
  static readonly GEO_RESOLVE_POI: string = '/v1/geo/resolve-poi';
  static readonly CHAT_COMPLETIONS: string = '/chat/completions';
}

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
  timeoutProfile?: TimeoutProfileSpec;
}

export interface HttpRequestContext {
  url: string;
  method: http.RequestMethod;
  hasJsonBody: boolean;
  accessToken?: string;
  headers: Record<string, string>;
}

export interface HttpRequestInterceptor {
  id: string;
  intercept(context: HttpRequestContext): HttpRequestContext;
}

interface TimedCacheEntry<V> {
  value: V;
  expiresAtMs: number;
}

/**
 * Bounded LRU + TTL cache with single-flight Promise coalescing.
 * Prevents duplicate concurrent HTTP calls (e.g. listSpaces, recommendations, presigned S3 slots)
 * and never caches failed Promises.
 */
export class BoundedSingleFlightCache<V> {
  private readonly maxEntries: number;
  private readonly defaultTtlMs: number;
  private store: Map<string, TimedCacheEntry<V>> = new Map<string, TimedCacheEntry<V>>();
  private inFlight: Map<string, Promise<V>> = new Map<string, Promise<V>>();

  constructor(maxEntries: number = 64, defaultTtlMs: number = 60000) {
    this.maxEntries = maxEntries;
    this.defaultTtlMs = defaultTtlMs;
  }

  async getOrFetch(
    key: string,
    loader: () => Promise<V>,
    ttlMs: number = this.defaultTtlMs
  ): Promise<V> {
    const now: number = Date.now();
    const cached: TimedCacheEntry<V> | undefined = this.store.get(key);
    if (cached !== undefined) {
      if (cached.expiresAtMs > now) {
        this.store.delete(key);
        this.store.set(key, cached);
        return cached.value;
      }
      this.store.delete(key);
    }

    const active: Promise<V> | undefined = this.inFlight.get(key);
    if (active !== undefined) {
      return active;
    }

    const task: Promise<V> = this.runAndCache(key, loader, ttlMs);
    this.inFlight.set(key, task);
    return task;
  }

  private async runAndCache(
    key: string,
    loader: () => Promise<V>,
    ttlMs: number
  ): Promise<V> {
    try {
      const value: V = await loader();
      if (ttlMs > 0) {
        if (this.store.has(key)) {
          this.store.delete(key);
        } else if (this.store.size >= this.maxEntries) {
          const oldestKey: string | undefined = this.store.keys().next().value;
          if (oldestKey !== undefined) {
            this.store.delete(oldestKey);
          }
        }
        const entry: TimedCacheEntry<V> = {
          value,
          expiresAtMs: Date.now() + ttlMs,
        };
        this.store.set(key, entry);
      }
      return value;
    } finally {
      this.inFlight.delete(key);
    }
  }

  invalidate(key: string): void {
    this.store.delete(key);
  }

  clear(): void {
    this.store.clear();
  }
}

/**
 * Shared ArkTS-strict HTTP helper built on @kit.NetworkKit.
 * Guarantees http.HttpRequest cleanup in finally, standardized timeout profiles,
 * composable auth/header interceptors, and consistent 2xx status validation.
 */
export class HttpClient {
  private static interceptors: HttpRequestInterceptor[] = [];

  static normalizeBaseUrl(rawUrl: string): string {
    return rawUrl.trim().replace(/\/+$/, '');
  }

  static registerInterceptor(interceptor: HttpRequestInterceptor): void {
    const filtered: HttpRequestInterceptor[] = [];
    for (let i: number = 0; i < HttpClient.interceptors.length; i++) {
      if (HttpClient.interceptors[i].id !== interceptor.id) {
        filtered.push(HttpClient.interceptors[i]);
      }
    }
    filtered.push(interceptor);
    HttpClient.interceptors = filtered;
  }

  static unregisterInterceptor(id: string): void {
    HttpClient.interceptors = HttpClient.interceptors.filter(
      (item: HttpRequestInterceptor) => item.id !== id
    );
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

  private static resolveRequestContext(options: HttpJsonRequestOptions, hasBody: boolean): HttpRequestContext {
    const initialHeaders: Record<string, string> = HttpClient.buildHeaders(
      hasBody,
      options.accessToken,
      options.extraHeaders
    );
    let ctx: HttpRequestContext = {
      url: options.url,
      method: options.method,
      hasJsonBody: hasBody,
      accessToken: options.accessToken,
      headers: initialHeaders,
    };
    for (let i: number = 0; i < HttpClient.interceptors.length; i++) {
      ctx = HttpClient.interceptors[i].intercept(ctx);
    }
    if (
      ctx.accessToken !== undefined &&
      ctx.accessToken.length > 0 &&
      ctx.headers['Authorization'] === undefined
    ) {
      ctx.headers['Authorization'] = `Bearer ${ctx.accessToken}`;
    }
    return ctx;
  }

  static async requestText(options: HttpJsonRequestOptions): Promise<string> {
    const hasBody: boolean = options.bodyJson !== undefined && options.bodyJson.length > 0;
    const resolved: HttpRequestContext = HttpClient.resolveRequestContext(options, hasBody);
    const profile: TimeoutProfileSpec = options.timeoutProfile ?? ApiTimeoutProfile.STANDARD;
    const requestOptions: http.HttpRequestOptions = {
      method: resolved.method,
      header: resolved.headers,
      connectTimeout: options.connectTimeout ?? profile.connectMs,
      readTimeout: options.readTimeout ?? profile.readMs,
    };
    if (hasBody) {
      requestOptions.extraData = options.bodyJson;
    }

    const req: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await req.request(resolved.url, requestOptions);
      const expected: number = options.expectedStatus ?? 200;
      const statusMatches: boolean =
        resp.responseCode === expected ||
        (expected === 200 && resp.responseCode >= 200 && resp.responseCode <= 299);
      if (!statusMatches) {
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
