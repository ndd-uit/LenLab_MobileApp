import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  ArrayMaxSize,
  IsArray,
  IsInt,
  IsNotEmpty,
  IsOptional,
  IsString,
  IsUrl,
  Max,
  MaxLength,
  Min,
} from 'class-validator';

export class CreateReviewDto {
  @ApiProperty({ example: 'WOOL-8805', description: 'Mã đơn hàng đã hoàn tất' })
  @IsNotEmpty()
  @IsString()
  orderId!: string;

  @ApiProperty({ example: 5, description: 'Đánh giá sao từ 1 đến 5' })
  @IsInt()
  @Min(1)
  @Max(5)
  rating!: number;

  @ApiPropertyOptional({
    example: 'Len rất mềm, không bị xù lông, đóng gói cẩn thận!',
    description: 'Nội dung nhận xét',
  })
  @IsOptional()
  @IsString()
  @MaxLength(4000)
  comment?: string;

  @ApiPropertyOptional({
    description: 'Danh sách link ảnh đính kèm',
    type: [String],
  })
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(5)
  @IsUrl({ require_protocol: true, protocols: ['https'] }, { each: true })
  photos?: string[];
}
