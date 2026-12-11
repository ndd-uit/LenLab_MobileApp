import { ApiProperty } from '@nestjs/swagger';
import {
  IsNotEmpty,
  IsOptional,
  IsString,
  MaxLength,
  Matches,
  IsUUID,
} from 'class-validator';

export class ChatMessageDto {
  @ApiProperty({
    example: 'Áo cardigan hoa tulip giặt như thế nào vậy shop?',
    description: 'Nội dung câu hỏi của khách hàng',
  })
  @IsNotEmpty()
  @IsString()
  @MaxLength(2000)
  @Matches(/\S/)
  message!: string;

  @ApiProperty({
    example: 'faq',
    description: 'Intent gợi ý hoặc session',
    required: false,
  })
  @IsOptional()
  @IsString()
  sessionId?: string;

  @ApiProperty({
    required: false,
    description: 'UUID của một lần gửi; giữ nguyên khi thử lại cùng tin nhắn.',
  })
  @IsOptional()
  @IsUUID('4')
  requestId?: string;
}
