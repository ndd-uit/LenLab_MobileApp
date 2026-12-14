import { ConfigService } from '@nestjs/config';
import { describe, expect, it, vi } from 'vitest';
import { jwtSecret } from './jwt-secret.js';

describe('JWT configuration', () => {
  it('rejects an absent key', () => {
    const config = new ConfigService();
    vi.spyOn(config, 'get').mockReturnValue(undefined);
    expect(() => jwtSecret(config)).toThrow('JWT_SECRET');
  });
  it.each(['', '  ', 'default-super-secret-key-at-least-32-chars', 'replace-with-a-long-random-secret'])('rejects blank or legacy keys [%s]', (key) => {
    expect(() => jwtSecret(new ConfigService({ JWT_SECRET: key }))).toThrow('JWT_SECRET');
  });
  it('keeps the configured signing key unchanged', () => {
    const key = 'an-existing-test-key ';
    expect(jwtSecret(new ConfigService({ JWT_SECRET: key }))).toBe(key);
  });
});
