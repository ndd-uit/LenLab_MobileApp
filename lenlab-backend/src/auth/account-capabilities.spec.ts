import { AuthController } from './auth.controller.js';
import { IS_PUBLIC_KEY } from '../common/decorators/public.decorator.js';
import { describe, expect, it } from 'vitest';
import { ConfigService } from '@nestjs/config';
import { ServiceUnavailableException } from '@nestjs/common';
import { CredentialsService } from './credentials.service.js';
import { AuthService } from './auth.service.js';
import { UsersService } from '../users/users.service.js';

describe('account capabilities', () => {
  it('allows recovery and capability checks before login', () => {
    for (const handler of [
      AuthController.prototype.capabilities,
      AuthController.prototype.forgotPassword,
      AuthController.prototype.reset,
    ]) {
      expect(Reflect.getMetadata(IS_PUBLIC_KEY, handler)).toBe(true);
    }
  });

  it('requires both email settings and rejects unconfigured requests before user lookup', async () => {
    for (const [key, sender] of [
      ['', 'sender'],
      ['key', '  '],
      ['', ''],
    ]) {
      const service = new CredentialsService(
        {} as never,
        new ConfigService({ RESEND_API_KEY: key, EMAIL_FROM: sender }),
      );
      expect(service.recoveryEnabled()).toBe(false);
      await expect(
        service.forgot('unused@example.invalid'),
      ).rejects.toBeInstanceOf(ServiceUnavailableException);
    }
    const configured = new CredentialsService(
      {} as never,
      new ConfigService({
        RESEND_API_KEY: 'key',
        EMAIL_FROM: 'shop@example.invalid',
      }),
    );
    expect(configured.recoveryEnabled()).toBe(true);
  });

  it.each([null, 'test-hash'])(
    'keeps password capability consistent on session restore without exposing the hash',
    async (password) => {
      const row = {
        id: 'u1',
        email: 'customer@example.invalid',
        role: 'customer',
        full_name: 'Test',
        password,
      };
      const auth = new AuthService(
        {} as never,
        { sign: () => 'token' } as never,
        {} as never,
        {} as never,
        {} as never,
      );
      const query = {
        select: () => query,
        eq: () => query,
        maybeSingle: async () => ({ data: row }),
      };
      const users = new UsersService(
        { client: { from: () => query } } as never,
        { enabled: false } as never,
        {} as never,
      );
      for (const result of [
        auth.generateAuthResponse(row).user,
        await users.getProfile(row.id),
      ]) {
        expect(result.hasPassword).toBe(Boolean(password));
        expect(result).not.toHaveProperty('password');
      }
    },
  );
});
