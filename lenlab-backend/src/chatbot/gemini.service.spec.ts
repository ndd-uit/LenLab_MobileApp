import { describe, expect, it, vi } from 'vitest';
import { ConfigService } from '@nestjs/config';
import { GeminiService } from './gemini.service.js';

const generateContent = vi.hoisted(() => vi.fn());
vi.mock('@google/generative-ai', () => ({
  GoogleGenerativeAI: class {
    getGenerativeModel() { return { generateContent }; }
  },
}));

describe('Gemini configuration', () => {
  it('rejects an empty key before contacting the provider', async () => {
    const service = new GeminiService(new ConfigService({ GEMINI_API_KEY: '   ' }));
    await expect(service.generateAnswer('hello')).rejects.toThrow('chưa được cấu hình');
    expect(generateContent).not.toHaveBeenCalled();
  });

  it('uses the configured key with the provider', async () => {
    generateContent.mockResolvedValue({ response: { text: () => 'ok' } });
    const service = new GeminiService(new ConfigService({ GEMINI_API_KEY: 'test-only' }));
    await expect(service.generateAnswer('hello')).resolves.toBe('ok');
    expect(generateContent).toHaveBeenCalledOnce();
  });
});
