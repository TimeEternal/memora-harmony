import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppLogger } from '../../utils/AppLogger';

const ASSET_ERROR_NOT_FOUND: number = 24000002;

/**
 * Hardware-backed secure storage powered by HarmonyOS AssetStoreKit.
 * Stores JWT access/refresh tokens and user BYOK API keys — never plaintext Preferences or logs.
 */
export class SecureVaultService {
  private static readonly memoryFallback: Map<string, string> = new Map<string, string>();

  private static encode(str: string): Uint8Array {
    const encoder: util.TextEncoder = new util.TextEncoder();
    return encoder.encodeInto(str);
  }

  private static decode(bytes: Uint8Array): string {
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
    return decoder.decodeToString(bytes, { stream: false });
  }

  static async setSecret(alias: string, secretValue: string): Promise<void> {
    SecureVaultService.memoryFallback.set(alias, secretValue);
    try {
      const attr: asset.AssetMap = new Map();
      attr.set(asset.Tag.ALIAS, SecureVaultService.encode(alias));
      attr.set(asset.Tag.SECRET, SecureVaultService.encode(secretValue));
      attr.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
      attr.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
      await asset.add(attr);
    } catch (_err) {
      // Fallback already populated for Previewer / non-TEE test environments
    }
  }

  static async getSecret(alias: string): Promise<string> {
    try {
      const query: asset.AssetMap = new Map();
      query.set(asset.Tag.ALIAS, SecureVaultService.encode(alias));
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const results: asset.AssetMap[] = await asset.query(query);
      if (results.length > 0) {
        const raw: asset.Value | undefined = results[0].get(asset.Tag.SECRET);
        if (raw !== undefined) {
          const val: string = SecureVaultService.decode(raw as Uint8Array);
          SecureVaultService.memoryFallback.set(alias, val);
          return val;
        }
      }
    } catch (_err) {
      // Fall back to in-memory cache
    }
    return SecureVaultService.memoryFallback.get(alias) ?? '';
  }

  static async removeSecret(alias: string): Promise<void> {
    SecureVaultService.memoryFallback.delete(alias);
    try {
      const query: asset.AssetMap = new Map();
      query.set(asset.Tag.ALIAS, SecureVaultService.encode(alias));
      await asset.remove(query);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      if (err.code !== ASSET_ERROR_NOT_FOUND) {
        AppLogger.warn('SecureVaultService', `Asset removal failed with code=${err.code}`);
      }
    }
  }
}
