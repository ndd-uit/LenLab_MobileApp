import { afterEach, describe, expect, it, vi } from 'vitest';
import { ConfigService } from '@nestjs/config';
import { GeminiRecovery, newGeminiTurn } from './gemini-recovery.js';
const primary = 'gemini-3.1-flash-lite',
  lite = 'gemini-3.5-flash-lite';
const error = (status: number, message = 'provider response') =>
  Object.assign(new Error(message), { status });
const recovery = (config = {}) => new GeminiRecovery(new ConfigService(config));
afterEach(() => vi.restoreAllMocks());

describe('Gemini recovery and project call budgets', () => {
  it('tries primary once more, then keeps fallback for answer and the next turn', async () => {
    const r = recovery(),
      turn = newGeminiTurn();
    const call = vi
      .fn()
      .mockRejectedValueOnce(error(503))
      .mockRejectedValueOnce(error(503))
      .mockResolvedValue('ok');
    await r.run('plan', turn, Date.now() + 22000, call);
    await r.run('answer', turn, Date.now() + 22000, call);
    await r.run('plan', newGeminiTurn(), Date.now() + 22000, call);
    expect(call.mock.calls.map((c) => c[0])).toEqual([
      primary,
      primary,
      lite,
      lite,
      lite,
    ]);
    expect(turn.remainingCalls).toBe(2);
  });
  it('walks through all three backups on quota without retrying the same model', async () => {
    const r = recovery(),
      turn = newGeminiTurn();
    const call = vi
      .fn()
      .mockRejectedValueOnce(error(429))
      .mockRejectedValueOnce(error(429))
      .mockRejectedValueOnce(error(429))
      .mockResolvedValue('ok');
    expect(await r.run('plan', turn, Date.now() + 22000, call)).toBe('ok');
    expect(call.mock.calls.map((c) => c[0])).toEqual([
      primary,
      lite,
      'gemini-3.6-flash',
      'gemini-3.8-flash',
    ]);
    expect(turn.model).toBe('gemini-3.8-flash');
  });
  it.each([400, 401, 403, 404])(
    'does not retry or switch on configuration/auth error %s',
    async (status) => {
      const call = vi.fn().mockRejectedValue(error(status));
      await expect(
        recovery().run('plan', newGeminiTurn(), Date.now() + 22000, call),
      ).rejects.toThrow('tạm thời');
      expect(call).toHaveBeenCalledOnce();
    },
  );
  it('counts provider invocations across both stages and never exceeds the turn budget', async () => {
    const turn = newGeminiTurn();
    turn.remainingCalls = 2;
    turn.retried = true;
    const call = vi.fn().mockRejectedValue(error(503));
    const r = recovery();
    await expect(
      r.run('plan', turn, Date.now() + 22000, call),
    ).rejects.toThrow();
    await expect(
      r.run('answer', turn, Date.now() + 22000, call),
    ).rejects.toThrow();
    expect(call).toHaveBeenCalledTimes(2);
  });
  it('reserves rolling RPM slots before concurrent calls, including failed calls', async () => {
    const r = recovery({ GEMINI_FALLBACK_MODELS: 'off' });
    const call = vi.fn().mockResolvedValue('ok');
    const sends = await Promise.allSettled(
      Array.from({ length: 16 }, () =>
        r.run('plan', newGeminiTurn(), Date.now() + 22000, call),
      ),
    );
    expect(sends.filter((s) => s.status === 'fulfilled')).toHaveLength(12);
    expect(call).toHaveBeenCalledTimes(12);
    const now = Date.now();
    vi.spyOn(Date, 'now').mockReturnValue(now + 60001);
    await expect(
      r.run('plan', newGeminiTurn(), Date.now() + 22000, call),
    ).resolves.toBe('ok');
  });
  it('gives Flash only four RPM slots and switches to next eligible backup locally', async () => {
    const r = recovery({
      GEMINI_MODEL: 'gemini-3.6-flash',
      GEMINI_FALLBACK_MODELS: lite,
    });
    const call = vi.fn().mockResolvedValue('ok');
    for (let i = 0; i < 5; i++)
      await r.run('plan', newGeminiTurn(), Date.now() + 22000, call);
    expect(call.mock.calls.map((c) => c[0])).toEqual([
      'gemini-3.6-flash',
      'gemini-3.6-flash',
      'gemini-3.6-flash',
      'gemini-3.6-flash',
      lite,
    ]);
  });
  it('retries the primary after its overload cooldown expires', async () => {
    let now = Date.parse('2026-12-11T12:00:00Z');
    vi.spyOn(Date, 'now').mockImplementation(() => now);
    const r = recovery();
    const call = vi
      .fn()
      .mockRejectedValueOnce(error(429))
      .mockResolvedValue('ok');
    await r.run('plan', newGeminiTurn(), now + 22000, call);
    now += 60001;
    await r.run('plan', newGeminiTurn(), now + 22000, call);
    expect(call.mock.calls.map((c) => c[0])).toEqual([primary, lite, primary]);
  });
  it('daily quota pauses that model until Pacific midnight, not just a minute', async () => {
    let now = Date.parse('2026-12-11T23:00:00Z');
    vi.spyOn(Date, 'now').mockImplementation(() => now);
    const r = recovery();
    const call = vi
      .fn()
      .mockRejectedValueOnce(
        error(429, 'GenerateRequestsPerDayPerProjectPerModel'),
      )
      .mockResolvedValue('ok');
    await r.run('plan', newGeminiTurn(), now + 22000, call);
    now += 3600000;
    await r.run('plan', newGeminiTurn(), now + 22000, call);
    expect(call.mock.calls.at(-1)?.[0]).toBe(lite);
    now = Date.parse('2026-12-12T08:00:02Z');
    await r.run('plan', newGeminiTurn(), now + 22000, call);
    expect(call.mock.calls.at(-1)?.[0]).toBe(primary);
  });
  it('switches immediately on timeout, with no blind same-model retry', async () => {
    const call = vi
      .fn()
      .mockRejectedValueOnce(
        Object.assign(new Error('aborted'), { name: 'TimeoutError' }),
      )
      .mockResolvedValue('ok');
    await recovery().run('plan', newGeminiTurn(), Date.now() + 22000, call);
    expect(call.mock.calls.map((c) => c[0])).toEqual([primary, lite]);
  });
  it('does not spend calls on four exhausted models until the next quota day', async () => {
    let now = Date.parse('2026-12-14T02:20:13Z');
    vi.spyOn(Date, 'now').mockImplementation(() => now);
    const r = recovery(),
      call = vi
        .fn()
        .mockRejectedValue(
          error(429, 'GenerateRequestsPerDayPerProjectPerModel'),
        );
    await expect(
      r.run('plan', newGeminiTurn(), now + 22000, call),
    ).rejects.toThrow();
    expect(call).toHaveBeenCalledTimes(4);
    now += 3600000;
    await expect(
      r.run('plan', newGeminiTurn(), now + 22000, call),
    ).rejects.toThrow();
    expect(call).toHaveBeenCalledTimes(4);
    now = Date.parse('2026-12-14T08:00:03Z');
    call.mockResolvedValue('ok');
    await expect(
      r.run('plan', newGeminiTurn(), now + 22000, call),
    ).resolves.toBe('ok');
    expect(call).toHaveBeenCalledTimes(5);
  });
  it('expired deadline makes no provider call', async () => {
    const call = vi.fn();
    await expect(
      recovery().run('plan', newGeminiTurn(), Date.now() - 1, call),
    ).rejects.toThrow();
    expect(call).not.toHaveBeenCalled();
  });
  it('passes the remaining turn time to the client abort budget', async () => {
    const call = vi.fn().mockResolvedValue('ok');
    await recovery().run('answer', newGeminiTurn(), Date.now() + 1000, call);
    expect(call.mock.calls[0][1]).toBeGreaterThan(0);
    expect(call.mock.calls[0][1]).toBeLessThanOrEqual(1000);
  });
});
