import * as fs from 'fs';
import * as path from 'path';
import { hapTasks } from '@ohos/hvigor-ohos-plugin';

function stripMatchingQuotes(raw: string): string {
  if (raw.length >= 2) {
    const first = raw[0];
    const last = raw[raw.length - 1];
    if ((first === '"' && last === '"') || (first === '\'' && last === '\'')) {
      return raw.slice(1, -1);
    }
  }
  return raw;
}

function escapeSingleQuoted(value: string): string {
  return value.replace(/[\r\n]+/g, '').replace(/\\/g, '\\\\').replace(/'/g, "\\'");
}

function loadDotEnv(filePath: string): Record<string, string> {
  const result: Record<string, string> = {};
  if (!fs.existsSync(filePath)) {
    return result;
  }
  const lines = fs.readFileSync(filePath, 'utf8').split(/\r?\n/);
  for (const rawLine of lines) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#')) {
      continue;
    }
    const eqIdx = line.indexOf('=');
    if (eqIdx <= 0) {
      continue;
    }
    const key = line.slice(0, eqIdx).trim();
    const value = stripMatchingQuotes(line.slice(eqIdx + 1).trim());
    if (key) {
      result[key] = value;
    }
  }
  return result;
}

function ensureLocalEnvFile(): void {
  const repoRoot = path.resolve(__dirname, '..');
  const localEnvMap = {
    ...loadDotEnv(path.join(repoRoot, '.env')),
    ...loadDotEnv(path.join(repoRoot, '.env.local')),
  };

  const serverUrl = (
    process.env.MEMORA_SERVER_BASE_URL ||
    localEnvMap.MEMORA_SERVER_BASE_URL ||
    'https://your-memora-api.example.com'
  ).trim().replace(/\/+$/, '');
  const awsRegion = (
    process.env.MEMORA_AWS_REGION ||
    localEnvMap.MEMORA_AWS_REGION ||
    'us-east-1'
  ).trim();

  const targetPath = path.join(__dirname, 'src', 'main', 'ets', 'config', 'LocalEnv.ets');
  const content = [
    '// Auto-generated at build time from environment variables or .env.local (gitignored).',
    `export const LOCAL_SERVER_BASE_URL: string = '${escapeSingleQuoted(serverUrl)}';`,
    `export const LOCAL_AWS_REGION: string = '${escapeSingleQuoted(awsRegion)}';`,
    '',
  ].join('\n');

  if (!fs.existsSync(targetPath) || fs.readFileSync(targetPath, 'utf8') !== content) {
    fs.writeFileSync(targetPath, content, 'utf8');
  }
}

ensureLocalEnvFile();

export default {
  system: hapTasks,
  plugins: []
}
