import { ChatKnowledge } from './chat-knowledge.js';
import { Module } from '@nestjs/common';
import { ChatbotController } from './chatbot.controller.js';
import { ChatbotService } from './chatbot.service.js';
import { GeminiService } from './gemini.service.js';
import { ThrottlerGuard, ThrottlerModule } from '@nestjs/throttler';
import { ChatRepository } from './chat.repository.js';
import { ChatTools } from './chat.tools.js';

@Module({
  imports: [
    ThrottlerModule.forRoot({
      errorMessage:
        'Bạn gửi quá nhanh hoặc trợ lý đang bận. Vui lòng thử lại sau một phút.',
      throttlers: [
        {
          name: 'client',
          ttl: 60000,
          limit: (context) =>
            context.switchToHttp().getRequest().user?.id ? 12 : 6,
          getTracker: (req) =>
            req.user?.id ? `user:${req.user.id}` : `guest:${req.ip}`,
          generateKey: (_, tracker) => `chatbot:client:${tracker}`,
        },
        {
          name: 'budget',
          ttl: 60000,
          limit: 30,
          getTracker: () => 'all',
          generateKey: () => 'chatbot:global-budget',
        },
      ],
    }),
  ],
  controllers: [ChatbotController],
  providers: [
    ChatKnowledge,
    ChatbotService,
    GeminiService,
    ChatRepository,
    ChatTools,
    ThrottlerGuard,
  ],
  exports: [ChatbotService, GeminiService],
})
export class ChatbotModule {}
