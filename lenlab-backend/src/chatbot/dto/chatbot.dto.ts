import { ApiProperty } from '@nestjs/swagger';
import {
  IsNotEmpty,
  IsOptional,
  IsString,
  MaxLength,
  Matches,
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
}

export class MaterialEstimateDto {
  @ApiProperty({
    example: 'Khăn len ống',
    description: 'Loại sản phẩm cần móc',
  })
  @IsNotEmpty()
  @IsString()
  @MaxLength(200)
  productType!: string;

  @ApiProperty({
    example: 'Dài 1.5m rộng 25cm',
    description: 'Kích thước dự kiến',
  })
  @IsNotEmpty()
  @IsString()
  @MaxLength(200)
  size!: string;
}
