import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsNotEmpty,
  IsNumber,
  IsOptional,
  IsString,
  MaxLength,
  Min,
} from 'class-validator';

export class CreateCustomOrderDto {
  @ApiProperty({
    example: 'Áo cardigan hoa nhí theo mẫu riêng',
    description: 'Tiêu đề sản phẩm đặt làm',
  })
  @IsNotEmpty()
  @IsString()
  @MaxLength(200)
  title!: string;

  @ApiProperty({
    example: 'Size M, màu be phối viền nâu, len Milk Cotton, nhận trước 20/11',
    description: 'Mô tả chi tiết',
  })
  @IsNotEmpty()
  @IsString()
  @MaxLength(4000)
  description!: string;

  @ApiPropertyOptional({
    example: 'https://example.com/sample-image.jpg',
    description: 'Ảnh mẫu tham khảo (KHÔNG phải biên lai chuyển khoản)',
  })
  @IsOptional()
  @IsString()
  image?: string;
}

export class QuoteCustomOrderDto {
  @ApiProperty({ example: 450000, description: 'Giá báo cho khách hàng' })
  @IsNumber()
  @Min(1)
  price!: number;

  @ApiPropertyOptional({
    example: 'Thời gian làm dự kiến 5 ngày',
    description: 'Ghi chú báo giá',
  })
  @IsOptional()
  @IsString()
  note?: string;
}
