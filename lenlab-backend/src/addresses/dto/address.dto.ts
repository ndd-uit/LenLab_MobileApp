import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsNotEmpty, IsOptional, IsString } from 'class-validator';

export class CreateAddressDto {
  @ApiProperty({ example: 'Nguyễn Văn A' })
  @IsNotEmpty()
  @IsString()
  name!: string;

  @ApiProperty({ example: '0000000000' })
  @IsNotEmpty()
  @IsString()
  phone!: string;

  @ApiProperty({ example: 'TP. Hồ Chí Minh' })
  @IsNotEmpty()
  @IsString()
  city!: string;

  @ApiPropertyOptional({ example: 'Quận 1', description: 'Dành cho địa chỉ cũ' })
  @IsOptional()
  @IsString()
  district?: string;

  @ApiProperty({ example: 'Phường Bến Nghé' })
  @IsNotEmpty()
  @IsString()
  ward!: string;

  @ApiProperty({ example: '123 Đường Nguyễn Huệ' })
  @IsNotEmpty()
  @IsString()
  street!: string;

  @ApiPropertyOptional({ default: true })
  @IsOptional()
  @IsBoolean()
  isDefault?: boolean;
}
