import { http } from '@kit.NetworkKit';
import { AppConfig } from '../../config/AppConfig';
import { SecureVaultService } from '../security/SecureVaultService';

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
    this.serverBaseUrl = serverBaseUrl.replace(/\/$/, '');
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

  async loginWithHuaweiAuthCode(authorizationCode: string): Promise<AuthTokenBundle> {
    const req = http.createHttp();
    try {
      const resp = await req.request(`${this.serverBaseUrl}/v1/auth/huawei`, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: JSON.stringify({ authorizationCode }),
      });
      if (resp.responseCode !== 200) {
        throw new Error(`HUAWEI_LOGIN_FAILED_${resp.responseCode}`);
      }
      const data = JSON.parse(String(resp.result)) as Record<string, Object>;
      const user = data['user'] as Record<string, string>;
      const bundle: AuthTokenBundle = {
        userId: user['userId'],
        nickname: user['nickname'],
        defaultSpaceId: String(data['defaultSpaceId'] ?? ''),
        accessToken: String(data['accessToken'] ?? ''),
        refreshToken: String(data['refreshToken'] ?? ''),
      };
      await this.persistSession(bundle);
      return bundle;
    } finally {
      req.destroy();
    }
  }

  async sendSmsOtp(phoneE164: string): Promise<SmsSendResult> {
    const req = http.createHttp();
    try {
      const resp = await req.request(`${this.serverBaseUrl}/v1/auth/sms/send`, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: JSON.stringify({ phone: phoneE164 }),
      });
      if (resp.responseCode !== 200) {
        throw new Error(`SMS_SEND_FAILED_${resp.responseCode}`);
      }
      const data = JSON.parse(String(resp.result)) as Record<string, Object>;
      return {
        cooldownSeconds: Number(data['cooldownSeconds'] ?? 60),
        devCode: data['devCode'] !== undefined ? String(data['devCode']) : undefined,
      };
    } finally {
      req.destroy();
    }
  }

  async verifySmsOtp(phoneE164: string, code: string): Promise<AuthTokenBundle> {
    const req = http.createHttp();
    try {
      const resp = await req.request(`${this.serverBaseUrl}/v1/auth/sms/verify`, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: JSON.stringify({ phone: phoneE164, code }),
      });
      if (resp.responseCode !== 200) {
        throw new Error(`SMS_VERIFY_FAILED_${resp.responseCode}`);
      }
      const data = JSON.parse(String(resp.result)) as Record<string, Object>;
      const user = data['user'] as Record<string, string>;
      const bundle: AuthTokenBundle = {
        userId: user['userId'],
        nickname: user['nickname'],
        defaultSpaceId: String(data['defaultSpaceId'] ?? ''),
        accessToken: String(data['accessToken'] ?? ''),
        refreshToken: String(data['refreshToken'] ?? ''),
      };
      await this.persistSession(bundle);
      return bundle;
    } finally {
      req.destroy();
    }
  }

  async signOutLocal(): Promise<void> {
    this.accessToken = '';
    this.refreshToken = '';
    this.defaultSpaceId = '';
    await SecureVaultService.removeSecret(VAULT_ACCESS_TOKEN);
    await SecureVaultService.removeSecret(VAULT_REFRESH_TOKEN);
    await SecureVaultService.removeSecret(VAULT_DEFAULT_SPACE);
  }

  async deleteAccount(): Promise<void> {
    const req = http.createHttp();
    try {
      const resp = await req.request(`${this.serverBaseUrl}/v1/account`, {
        method: http.RequestMethod.DELETE,
        header: {
          'Authorization': `Bearer ${this.accessToken}`,
        },
      });
      if (resp.responseCode !== 200) {
        throw new Error(`ACCOUNT_DELETE_FAILED_${resp.responseCode}`);
      }
      await this.signOutLocal();
    } finally {
      req.destroy();
    }
  }
}
