import {
  Body,
  Controller,
  Get,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import type { Request } from 'express';
import { ThrottlerGuard } from '@nestjs/throttler';
import {
  ApiBearerAuth,
  ApiOperation,
  ApiResponse,
  ApiTags,
} from '@nestjs/swagger';
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { Public } from '../common/decorators/public.decorator.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import { ChatbotService } from './chatbot.service.js';
import { ChatMessageDto, MaterialEstimateDto } from './dto/chatbot.dto.js';

@ApiTags('Chatbot & AI (Trợ lý tư vấn len)')
@Controller('chatbot')
export class ChatbotController {
  constructor(private readonly chatbotService: ChatbotService) {}

  @Public()
  @Post('message')
  @UseGuards(ThrottlerGuard)
  @ApiOperation({ summary: 'Trò chuyện hỏi đáp với Chatbot AI Gemini' })
  @ApiResponse({ status: 200, description: 'Phản hồi từ AI' })
  sendMessage(@Body() dto: ChatMessageDto, @Req() request: Request) {
    return this.chatbotService.processMessage(null, dto, `guest:${request.ip}`);
  }
  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard, ThrottlerGuard)
  @Post('conversation')
  conversation(@CurrentUser('id') id: string, @Body() dto: ChatMessageDto) {
    return this.chatbotService.processMessage(id, dto);
  }

  @Public()
  @Post('material-estimate')
  @UseGuards(ThrottlerGuard)
  @ApiOperation({
    summary: 'Tính nguyên liệu thông minh (ước tính số cuộn len cần dùng)',
  })
  estimateMaterial(@Body() dto: MaterialEstimateDto) {
    return this.chatbotService.estimateMaterial(dto);
  }

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Get('history')
  @ApiOperation({ summary: 'Lấy lịch sử trò chuyện của tài khoản' })
  async getChatHistory(
    @CurrentUser('id') userId: string,
    @Query('page') page?: string,
    @Query('before') before?: string,
  ) {
    const result = await this.chatbotService.getChatHistory(userId, before);
    // Older app versions still accept a list, now bounded to the latest 30 messages.
    return page === 'true' ? result : result.messages;
  }
}
