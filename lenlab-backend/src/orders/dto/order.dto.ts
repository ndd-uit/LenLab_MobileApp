import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { ArrayMinSize, IsArray, IsEnum, IsInt, IsNotEmpty, IsNumber, IsOptional, IsString, IsUUID, Min, ValidateNested } from 'class-validator';
import { Type } from 'class-transformer';

export class SelectedCartItemDto {
  @IsUUID() id!: string;
  @IsInt() @Min(1) quantity!: number;
  @IsNumber() @Min(0) unitPrice!: number;
}

export enum PaymentMethod {
  COD = 'cod',
  BANK_TRANSFER = 'bankTransfer',
  VNPAY = 'vnpay',
}

export class CreateOrderDto {
  @ApiPropertyOptional({type: SelectedCartItemDto,description:'Mua ngay theo ID phân loại. Gửi voucherCode nếu có và expectedDiscount bằng số tiền giảm đã xem trước, mặc định gửi 0.'})
  @IsOptional() @ValidateNested() @Type(() => SelectedCartItemDto)
  direct?: SelectedCartItemDto;

  @ApiPropertyOptional({ description: 'Mã chống tạo trùng cho lượt đặt đơn' })
  @IsOptional() @IsUUID() requestId?: string;

  @ApiPropertyOptional({ type: [SelectedCartItemDto] })
  @IsOptional() @IsArray() @ArrayMinSize(1) @ValidateNested({ each: true }) @Type(() => SelectedCartItemDto)
  items?: SelectedCartItemDto[];

  @ApiPropertyOptional() @IsOptional() @IsNumber() @Min(0)
  expectedDiscount?: number;
  @ApiPropertyOptional({ description: 'ID sổ địa chỉ đã lưu hoặc object địa chỉ mới' })
  @IsOptional()
  @IsString()
  addressId?: string;

  @ApiProperty({ description: 'Thông tin người nhận' })
  @IsNotEmpty()
  recipientName!: string;

  @ApiProperty({ description: 'Số điện thoại nhận hàng' })
  @IsNotEmpty()
  phone!: string;

  @ApiProperty({ description: 'Địa chỉ đầy đủ (Số nhà, đường, phường, quận, tỉnh)' })
  @IsNotEmpty()
  address!: string;

  @ApiProperty({ enum: PaymentMethod, default: PaymentMethod.COD, description: 'Phương thức thanh toán' })
  @IsEnum(PaymentMethod)
  paymentMethod!: PaymentMethod;

  @ApiPropertyOptional({ description: 'Mã giảm giá (nếu có)' })
  @IsOptional()
  @IsString()
  voucherCode?: string;

  @ApiPropertyOptional({ description: 'Ghi chú cho đơn hàng' })
  @IsOptional()
  @IsString()
  note?: string;
}
