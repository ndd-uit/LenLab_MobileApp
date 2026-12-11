import { beforeEach, describe, expect, it, vi } from 'vitest';
import { ConfigService } from '@nestjs/config';
import { GeminiService } from './gemini.service.js';
const generateContent = vi.hoisted(() => vi.fn());
vi.mock('@google/genai', async (original) => {
  const actual = await original<typeof import('@google/genai')>();
  return {
    ...actual,
    GoogleGenAI: class {
      models = { generateContent };
    },
  };
});
const service = (config = {}) =>
  new GeminiService(
    new ConfigService({
      GEMINI_API_KEY: 'test-only',
      GEMINI_FALLBACK_MODELS: 'off',
      ...config,
    }),
  );

describe('Gemini adapter', () => {
  beforeEach(() => vi.resetAllMocks());
  it('rejects an empty key before contacting provider', async () => {
    await expect(
      service({ GEMINI_API_KEY: ' ' }).generateAnswer('hello'),
    ).rejects.toThrow('Trợ lý LENLAB tạm thời chưa thể trả lời');
    expect(generateContent).not.toHaveBeenCalled();
  });
  it('uses configured model, system rules and native history with validated cards', async () => {
    generateContent.mockResolvedValue({
      text: JSON.stringify({
        reply: 'Mũ xanh còn hàng.',
        productIds: ['fake', 'hat', 'hat'],
      }),
    });
    const result = await service({
      GEMINI_MODEL: 'configured-model',
    }).generateAnswer(
      'Màu nào?',
      '{"products":[{"id":"hat"}]}',
      [
        { role: 'user', text: 'Tìm mũ' },
        { role: 'model', text: 'Bạn thích màu nào?' },
      ],
      ['hat'],
    );
    expect(result.productIds).toEqual(['hat']);
    expect(generateContent.mock.calls[0][0]).toMatchObject({
      model: 'configured-model',
      config: {
        systemInstruction: expect.stringContaining('Không đặt theo mẫu'),
        responseMimeType: 'application/json',
        maxOutputTokens: 1200,
        thinkingConfig: { thinkingLevel: 'MINIMAL' },
        httpOptions: { retryOptions: { attempts: 1 } },
      },
      contents: [
        { role: 'user', parts: [{ text: 'Tìm mũ' }] },
        { role: 'model', parts: [{ text: 'Bạn thích màu nào?' }] },
        {
          role: 'user',
          parts: [{ text: expect.stringContaining('Màu nào?') }],
        },
      ],
    });
    expect(
      generateContent.mock.calls[0][0].config.httpOptions.timeout,
    ).toBeLessThanOrEqual(20000);
  });
  it.each(['', 'not-json', '{"reply":"","productIds":[]}', '{"reply":"ok"}'])(
    'rejects malformed output: %s',
    async (raw) => {
      generateContent.mockResolvedValue({ text: raw });
      await expect(service().generateAnswer('hello')).rejects.toThrow(
        'Trợ lý LENLAB tạm thời chưa thể trả lời',
      );
    },
  );
  it('keeps Flash-Lite default and distinguishes provider quota from ordinary outage', async () => {
    generateContent.mockRejectedValueOnce(
      Object.assign(new Error('secret provider details'), { status: 429 }),
    );
    await expect(service().generateAnswer('hello')).rejects.toThrow(
      'Trợ lý LENLAB đang bận',
    );
    expect(generateContent.mock.calls[0][0].model).toBe(
      'gemini-3.1-flash-lite',
    );
    generateContent.mockRejectedValueOnce(new Error('secret provider details'));
    await expect(service().generateAnswer('hello')).rejects.toThrow(
      'Trợ lý LENLAB tạm thời chưa thể trả lời',
    );
  });
  it('allows only a bounded plan of registered read-only tools', async () => {
    generateContent.mockResolvedValueOnce({
      functionCalls: [
        { name: 'searchProducts', args: { query: 'mũ', maxPrice: 100000 } },
      ],
    });
    expect(
      await service().plan('mũ dưới 100k', [], Date.now() + 22000),
    ).toEqual([
      { name: 'searchProducts', args: { query: 'mũ', maxPrice: 100000 } },
    ]);
    expect(
      generateContent.mock.calls[0][0].config.toolConfig.functionCallingConfig
        .mode,
    ).toBe('ANY');
    for (const calls of [
      [],
      [{ name: 'cancelOrder' }],
      Array(4).fill({ name: 'lookupFaq' }),
    ]) {
      generateContent.mockResolvedValueOnce({ functionCalls: calls });
      await expect(
        service().plan('hi', [], Date.now() + 22000),
      ).rejects.toThrow('chưa xác định');
    }
  });
  it('uses a supported thinking level for the 3.8 backup', async () => {
    generateContent.mockResolvedValue({
      text: '{"reply":"Xin chào","productIds":[]}',
    });
    await service({ GEMINI_MODEL: 'gemini-3.8-flash' }).generateAnswer(
      'Chào bạn',
    );
    expect(
      generateContent.mock.calls[0][0].config.thinkingConfig.thinkingLevel,
    ).toBe('LOW');
  });
  it('shares the total deadline rather than starting a fresh timeout for each round', async () => {
    generateContent.mockResolvedValue({
      text: '{"reply":"ok","productIds":[]}',
    });
    await service().generateAnswer('hi', '{}', [], [], Date.now() + 1000);
    expect(generateContent.mock.calls[0][0].config.httpOptions.timeout).toBe(
      10000,
    );
    expect(generateContent.mock.calls[0][0].config.abortSignal).toBeInstanceOf(
      AbortSignal,
    );
    generateContent.mockClear();
    await expect(
      service().generateAnswer('hi', '{}', [], [], Date.now() - 1),
    ).rejects.toThrow();
    expect(generateContent).not.toHaveBeenCalled();
  });
});
