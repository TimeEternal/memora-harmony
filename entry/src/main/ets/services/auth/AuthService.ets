import { http } from '@kit.NetworkKit';

export interface AuthTokenBundle {
  userId: string;
  nickname: string;
  defaultSpaceId: string;
  accessToken: string;
  refreshToken: string;
}

/**
 * AuthService handles:
 * 1. HarmonyOS Account Kit login (sends authorizationCode to memora-server for unionId exchange).
 * 2. SMS OTP fallback login (/v1/auth/sms/send & /v1/auth/sms/verify).
 * 3. Token persistence via HarmonyOS AssetStoreKit (hardware-backed secure storage).
 * 4. Self-service account deletion (DELETE /v1/account).
 */
export class AuthService {
  private readonly serverBaseUrl: string;
  private accessToken: string = '';
  private refreshToken: string = '';

  constructor(serverBaseUrl: string) {
    this.serverBaseUrl = serverBaseUrl.replace(/\/$/, '');
  }

  getAccessToken(): string {
    return this.accessToken;
  }

  /**
   * Call after @kit.AccountKit authentication.HuaweiIDProvider returns authorizationCode.
   */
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
      this.accessToken = String(data['accessToken'] ?? '');
      this.refreshToken = String(data['refreshToken'] ?? '');
      // TODO: persist accessToken & refreshToken into @kit.AssetStoreKit (never plaintext Preferences)
      return {
        userId: user['userId'],
        nickname: user['nickname'],
        defaultSpaceId: String(data['defaultSpaceId'] ?? ''),
        accessToken: this.accessToken,
        refreshToken: this.refreshToken,
      };
    } finally {
      req.destroy();
    }
  }

  async sendSmsOtp(phoneE164: string): Promise<void> {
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
      this.accessToken = String(data['accessToken'] ?? '');
      this.refreshToken = String(data['refreshToken'] ?? '');
      return {
        userId: user['userId'],
        nickname: user['nickname'],
        defaultSpaceId: String(data['defaultSpaceId'] ?? ''),
        accessToken: this.accessToken,
        refreshToken: this.refreshToken,
      };
    } finally {
      req.destroy();
    }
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
      this.accessToken = '';
      this.refreshToken = '';
    } finally {
      req.destroy();
    }
  }
}
