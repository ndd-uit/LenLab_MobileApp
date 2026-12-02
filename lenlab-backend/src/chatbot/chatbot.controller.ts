import { Body, Controller, Get, Post, UseGuards } from '@nestjs/common';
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
  @ApiOperation({ summary: 'Trò chuyện hỏi đáp với Chatbot AI Gemini' })
  @ApiResponse({ status: 200, description: 'Phản hồi từ AI' })
  sendMessage(@Body() dto: ChatMessageDto) {
    return this.chatbotService.processMessage(null, dto);
  }
  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Post('conversation')
  conversation(@CurrentUser('id') id: string, @Body() dto: ChatMessageDto) {
    return this.chatbotService.processMessage(id, dto);
  }

  @Public()
  @Post('material-estimate')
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
  getChatHistory(@CurrentUser('id') userId: string) {
    return this.chatbotService.getChatHistory(userId);
  }
}
