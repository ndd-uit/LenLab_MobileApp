import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsNotEmpty, IsOptional, IsString } from 'class-validator';

export class CreateAddressDto {
  @ApiProperty({ example: 'Nguyễn Văn A' })
  @IsNotEmpty()
  @IsString()
  name!: string;

  @ApiProperty({ example: '0901234567' })
  @IsNotEmpty()
  @IsString()
  phone!: string;

  @ApiProperty({ example: 'TP. Hồ Chí Minh' })
  @IsNotEmpty()
  @IsString()
  city!: string;

  @ApiProperty({ example: 'Quận 1' })
  @IsNotEmpty()
  @IsString()
  district!: string;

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

