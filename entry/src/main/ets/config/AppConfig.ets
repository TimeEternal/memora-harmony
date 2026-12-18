/**
 * Memora HarmonyOS runtime endpoints.
 * Points to the live AWS Serverless prototype backend (ap-southeast-2).
 */
export class AppConfig {
  static readonly SERVER_BASE_URL: string = 'https://64shc1nvu7.execute-api.ap-southeast-2.amazonaws.com';
  static readonly AWS_REGION: string = 'ap-southeast-2';
  static readonly DEFAULT_PROACTIVE_PUSH_CAP: number = 3;
}
