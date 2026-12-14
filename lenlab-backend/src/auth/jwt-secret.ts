import type { ConfigService } from '@nestjs/config';

export function jwtSecret(config: ConfigService): string {
  const secret = config.get<string>('JWT_SECRET');
  if (
    !secret?.trim() ||
    secret.trim() === 'default-super-secret-key-at-least-32-chars' ||
    secret.trim() === 'replace-with-a-long-random-secret'
  ) {
    throw new Error('Configure JWT_SECRET before starting LENLAB.');
  }
  return secret;
}
