import { LOCAL_AWS_REGION, LOCAL_SERVER_BASE_URL } from './LocalEnv';

/**
 * Memora HarmonyOS runtime endpoints.
 *
 * Actual server URL and region are injected at build time into gitignored `LocalEnv.ets`
 * from GitHub Actions Secrets (`MEMORA_SERVER_BASE_URL`, `MEMORA_AWS_REGION`) or local `.env.local`.
 */
export class AppConfig {
  static readonly SERVER_BASE_URL: string = LOCAL_SERVER_BASE_URL;
  static readonly AWS_REGION: string = LOCAL_AWS_REGION;
  static readonly DEFAULT_PROACTIVE_PUSH_CAP: number = 3;
}
