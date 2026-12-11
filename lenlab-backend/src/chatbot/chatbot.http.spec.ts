import 'reflect-metadata';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { Test } from '@nestjs/testing';
import { ConfigModule } from '@nestjs/config';
import type { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { ChatbotModule } from './chatbot.module.js';
import { ChatbotService } from './chatbot.service.js';
import { SupabaseModule } from '../supabase/supabase.module.js';
import { SupabaseService } from '../supabase/supabase.service.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import { AllExceptionsFilter } from '../common/filters/http-exception.filter.js';

describe('chatbot HTTP boundaries', () => {
  let app: INestApplication;
  const processMessage = vi.fn().mockResolvedValue({ reply: 'ok' });
  async function start() {
    const module = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({ isGlobal: true, ignoreEnvFile: true }),
        SupabaseModule,
        ChatbotModule,
      ],
    })
      .overrideProvider(SupabaseService)
      .useValue({ client: {} })
      .overrideProvider(ChatbotService)
      .useValue({
        processMessage,
        getChatHistory: vi.fn().mockResolvedValue({
          messages: [{ id: 'latest' }],
          nextCursor: 'next',
        }),
      })
      .overrideGuard(JwtAuthGuard)
      .useValue({
        canActivate(context: any) {
          const req = context.switchToHttp().getRequest();
          req.user = { id: req.headers['x-test-user'] ?? 'a' };
          return true;
        },
      })
      .compile();
    app = module.createNestApplication();
    app.useGlobalFilters(new AllExceptionsFilter());
    await app.init();
    return request(app.getHttpServer());
  }
  afterEach(async () => {
    await app?.close();
    vi.clearAllMocks();
  });
  it('limits anonymous AI requests and returns a readable 429', async () => {
    const http = await start();
    for (let i = 0; i < 6; i++)
      await http.post('/chatbot/message').send({ message: 'hi' }).expect(201);
    const blocked = await http
      .post('/chatbot/message')
      .send({ message: 'hi' })
      .expect(429);
    expect(blocked.body.error.message).toContain('thử lại sau một phút');
    expect(blocked.headers['retry-after-client']).toBeDefined();
    expect(processMessage).toHaveBeenCalledTimes(6);
    // Refresh/history does not spend the AI allowance.
    await http.get('/chatbot/history?page=true').expect(200);
  });
  it('removes the retired material estimator endpoint', async () => {
    const http = await start();
    await http.post('/chatbot/material-estimate').send({}).expect(404);
  });
  it('limits each account even across different IPs and enforces the global budget', async () => {
    const http = await start();
    for (let i = 0; i < 12; i++)
      await http
        .post('/chatbot/conversation')
        .set('x-test-user', 'a')
        .set('X-Forwarded-For', '203.0.113.' + i)
        .send({ message: 'hi' })
        .expect(201);
    await http
      .post('/chatbot/conversation')
      .set('x-test-user', 'a')
      .send({ message: 'hi' })
      .expect(429);
    for (let i = 0; i < 18; i++)
      await http
        .post('/chatbot/conversation')
        .set('x-test-user', 'user-' + i)
        .send({ message: 'hi' })
        .expect(201);
    await http
      .post('/chatbot/conversation')
      .set('x-test-user', 'last')
      .send({ message: 'hi' })
      .expect(429);
    expect(processMessage).toHaveBeenCalledTimes(30);
  });
  it('returns a paginated object to new apps and a bounded list to older apps', async () => {
    const http = await start();
    const latest = await http.get('/chatbot/history?page=true').expect(200);
    expect(latest.body).toEqual({
      messages: [{ id: 'latest' }],
      nextCursor: 'next',
    });
    expect((await http.get('/chatbot/history').expect(200)).body).toEqual([
      { id: 'latest' },
    ]);
  });
});
