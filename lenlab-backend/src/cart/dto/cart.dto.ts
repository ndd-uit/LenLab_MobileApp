import { ApiProperty } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsArray, IsInt, IsNotEmpty, IsString, Min, ValidateNested } from 'class-validator';

export class AddCartItemDto {
  @ApiProperty({ example: 'sweater', description: 'ID sản phẩm' })
  @IsNotEmpty()
  @IsString()
  productId!: string;

  @ApiProperty({ example: 'Xanh đậm · Size M', description: 'Biến thể (màu sắc, size)' })
  @IsNotEmpty()
  @IsString()
  variant!: string;

  @ApiProperty({ example: 1, description: 'Số lượng mua', default: 1 })
  @IsInt()
  @Min(1)
  quantity!: number;
}

export class UpdateCartItemDto {
  @ApiProperty({ example: 2, description: 'Số lượng mới' })
  @IsInt()
  @Min(1)
  quantity!: number;
}

export class AddBundleDto {
  @ApiProperty({ description: 'Danh sách sản phẩm trong bundle nguyên liệu', type: [AddCartItemDto] })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => AddCartItemDto)
  items!: AddCartItemDto[];
}

