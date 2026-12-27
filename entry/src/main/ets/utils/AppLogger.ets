import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN: number = 0x0000;
const LOG_TAG: string = 'Memora';

/**
 * Lightweight operational logger backed by HarmonyOS PerformanceAnalysisKit hilog.
 * Never pass secrets, API keys, tokens, OCR content, or private URLs to these helpers.
 */
export class AppLogger {
  static warn(scope: string, message: string): void {
    hilog.warn(LOG_DOMAIN, LOG_TAG, '[%{public}s] %{public}s', scope, message);
  }

  static error(scope: string, message: string): void {
    hilog.error(LOG_DOMAIN, LOG_TAG, '[%{public}s] %{public}s', scope, message);
  }
}
