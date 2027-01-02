import { http } from '@kit.NetworkKit';
import { AppConfig } from '../../config/AppConfig';
import {
  HttpClient,
  HttpRequestContext,
  HttpRequestInterceptor,
  MemoraEndpoints,
} from '../network/HttpClient';
import { SecureVaultService } from '../security/SecureVaultService';
import { SyncService } from '../storage/SyncService';

export interface AuthTokenBundle {
  userId: string;
  nickname: string;
  defaultSpaceId: string;
  accessToken: string;
  refreshToken: string;
}

export interface SmsSendResult {
  cooldownSeconds: number;
  devCode?: string;
}

interface HuaweiLoginBody {
  authorizationCode: string;
}

interface SmsSendBody {
  phone: string;
}

interface SmsVerifyBody {
  phone: string;
  code: string;
}

class ServerBearerInterceptor implements HttpRequestInterceptor {
  readonly id: string = 'memora_server_auth';
  private readonly serverBaseUrl: string;
  private readonly tokenProvider: () => string;

  constructor(serverBaseUrl: string, tokenProvider: () => string) {
    this.serverBaseUrl = serverBaseUrl;
    this.tokenProvider = tokenProvider;
  }

  intercept(context: HttpRequestContext): HttpRequestContext {
    if (this.serverBaseUrl.length === 0 || !context.url.startsWith(this.serverBaseUrl)) {
      return context;
    }
    if (context.headers['X-Memora-Client'] === undefined) {
      context.headers['X-Memora-Client'] = 'harmonyos';
    }
    const explicitToken: string = context.accessToken ?? '';
    const activeToken: string = explicitToken.length > 0 ? explicitToken : this.tokenProvider();
    if (activeToken.length > 0) {
      context.accessToken = activeToken;
    }
    return context;
  }
}

const VAULT_ACCESS_TOKEN = 'memora_access_token';
const VAULT_REFRESH_TOKEN = 'memora_refresh_token';
const VAULT_DEFAULT_SPACE = 'memora_default_space_id';

/**
 * AuthService handles:
 * 1. HarmonyOS Account Kit login (sends authorizationCode to live AWS /v1/auth/huawei).
 * 2. Live SMS OTP fallback login (/v1/auth/sms/send & /v1/auth/sms/verify).
 * 3. Hardware-backed token persistence via @kit.AssetStoreKit (SecureVaultService).
 * 4. Self-service account deletion (DELETE /v1/account).
 */
export class AuthService {
  private static instance: AuthService | null = null;
  private readonly serverBaseUrl: string;
  private accessToken: string = '';
  private refreshToken: string = '';
  private defaultSpaceId: string = '';

  private constructor(serverBaseUrl: string) {
    this.serverBaseUrl = HttpClient.normalizeBaseUrl(serverBaseUrl);
    HttpClient.registerInterceptor(
      new ServerBearerInterceptor(this.serverBaseUrl, (): string => this.accessToken)
    );
  }

  static getInstance(): AuthService {
    if (AuthService.instance === null) {
      AuthService.instance = new AuthService(AppConfig.SERVER_BASE_URL);
    }
    return AuthService.instance;
  }

  async restoreSession(): Promise<boolean> {
    this.accessToken = await SecureVaultService.getSecret(VAULT_ACCESS_TOKEN);
    this.refreshToken = await SecureVaultService.getSecret(VAULT_REFRESH_TOKEN);
    this.defaultSpaceId = await SecureVaultService.getSecret(VAULT_DEFAULT_SPACE);
    return this.accessToken.length > 0;
  }

  getAccessToken(): string {
    return this.accessToken;
  }

  getDefaultSpaceId(): string {
    return this.defaultSpaceId;
  }

  isSignedIn(): boolean {
    return this.accessToken.length > 0;
  }

  private async persistSession(bundle: AuthTokenBundle): Promise<void> {
    this.accessToken = bundle.accessToken;
    this.refreshToken = bundle.refreshToken;
    this.defaultSpaceId = bundle.defaultSpaceId;
    await SecureVaultService.setSecret(VAULT_ACCESS_TOKEN, bundle.accessToken);
    await SecureVaultService.setSecret(VAULT_REFRESH_TOKEN, bundle.refreshToken);
    await SecureVaultService.setSecret(VAULT_DEFAULT_SPACE, bundle.defaultSpaceId);
  }

  private parseAuthBundle(rawResponse: string, errorCode: string): AuthTokenBundle {
    const data: Record<string, Object> = HttpClient.parseJsonObject(rawResponse, errorCode);
    const rawUser: Object | null | undefined = data['user'];
    if (rawUser === undefined || rawUser === null || typeof rawUser !== 'object') {
      throw new Error(errorCode);
    }
    const user: Record<string, Object> = rawUser as Record<string, Object>;
    const accessToken: string = String(data['accessToken'] ?? '');
    if (accessToken.length === 0) {
      throw new Error(errorCode);
    }
    return {
      userId: String(user['userId'] ?? ''),
      nickname: String(user['nickname'] ?? ''),
      defaultSpaceId: String(data['defaultSpaceId'] ?? ''),
      accessToken,
      refreshToken: String(data['refreshToken'] ?? ''),
    };
  }

  async loginWithHuaweiAuthCode(authorizationCode: string): Promise<AuthTokenBundle> {
    const body: HuaweiLoginBody = { authorizationCode };
    const raw: string = await HttpClient.requestText({
      url: `${this.serverBaseUrl}${MemoraEndpoints.AUTH_HUAWEI}`,
      method: http.RequestMethod.POST,
      bodyJson: JSON.stringify(body),
      errorPrefix: 'HUAWEI_LOGIN_FAILED',
    });
    const bundle: AuthTokenBundle = this.parseAuthBundle(raw, 'HUAWEI_LOGIN_INVALID_RESPONSE');
    await this.persistSession(bundle);
    SyncService.getInstance().invalidateAllCaches();
    return bundle;
  }

  async sendSmsOtp(phoneE164: string): Promise<SmsSendResult> {
    const body: SmsSendBody = { phone: phoneE164 };
    const raw: string = await HttpClient.requestText({
      url: `${this.serverBaseUrl}${MemoraEndpoints.AUTH_SMS_SEND}`,
      method: http.RequestMethod.POST,
      bodyJson: JSON.stringify(body),
      errorPrefix: 'SMS_SEND_FAILED',
    });
    const data: Record<string, Object> = HttpClient.parseJsonObject(raw, 'SMS_SEND_INVALID_RESPONSE');
    const rawCooldown: number = Number(data['cooldownSeconds'] ?? 60);
    const cooldownSeconds: number = isNaN(rawCooldown) || rawCooldown <= 0 ? 60 : rawCooldown;
    const devCodeRaw: Object | null | undefined = data['devCode'];
    return {
      cooldownSeconds,
      devCode: devCodeRaw !== undefined && devCodeRaw !== null ? String(devCodeRaw) : undefined,
    };
  }

  async verifySmsOtp(phoneE164: string, code: string): Promise<AuthTokenBundle> {
    const body: SmsVerifyBody = { phone: phoneE164, code };
    const raw: string = await HttpClient.requestText({
      url: `${this.serverBaseUrl}${MemoraEndpoints.AUTH_SMS_VERIFY}`,
      method: http.RequestMethod.POST,
      bodyJson: JSON.stringify(body),
      errorPrefix: 'SMS_VERIFY_FAILED',
    });
    const bundle: AuthTokenBundle = this.parseAuthBundle(raw, 'SMS_VERIFY_INVALID_RESPONSE');
    await this.persistSession(bundle);
    SyncService.getInstance().invalidateAllCaches();
    return bundle;
  }

  async signOutLocal(): Promise<void> {
    this.accessToken = '';
    this.refreshToken = '';
    this.defaultSpaceId = '';
    SyncService.getInstance().invalidateAllCaches();
    await SecureVaultService.removeSecret(VAULT_ACCESS_TOKEN);
    await SecureVaultService.removeSecret(VAULT_REFRESH_TOKEN);
    await SecureVaultService.removeSecret(VAULT_DEFAULT_SPACE);
  }

  async deleteAccount(): Promise<void> {
    await HttpClient.requestText({
      url: `${this.serverBaseUrl}${MemoraEndpoints.ACCOUNT}`,
      method: http.RequestMethod.DELETE,
      accessToken: this.accessToken,
      errorPrefix: 'ACCOUNT_DELETE_FAILED',
    });
    await this.signOutLocal();
  }
}
