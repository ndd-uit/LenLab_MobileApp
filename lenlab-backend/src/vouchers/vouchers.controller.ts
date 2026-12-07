import { Body, Controller, Get, Post, UseGuards } from '@nestjs/common';
import { ApiProperty, ApiOperation, ApiTags } from '@nestjs/swagger';
import { IsNotEmpty, IsInt, IsString, Min } from 'class-validator';
import { Public } from '../common/decorators/public.decorator.js';
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import { VouchersService } from './vouchers.service.js';

export class ValidateVoucherDto {
  @ApiProperty({ example: 'LENLAB50', description: 'Mã giảm giá cần áp dụng' })
  @IsNotEmpty({ message: 'Vui lòng nhập mã voucher' })
  @IsString()
  code!: string;

  @ApiProperty({ example: 350000, description: 'Tạm tính tiền hàng' })
  @IsInt()
  @Min(0)
  subtotal!: number;
}

@ApiTags('Vouchers (Khuyến mãi & Mã giảm giá)')
@UseGuards(JwtAuthGuard)
@Controller('vouchers')
export class VouchersController {
  constructor(private readonly vouchersService: VouchersService) {}

  @Public()
  @Get('available')
  @ApiOperation({ summary: 'Lấy danh sách mã giảm giá đang hoạt động' })
  getAvailable() {
    return this.vouchersService.getAvailable();
  }

  @Public()
  @Post('validate')
  @ApiOperation({ summary: 'Kiểm tra điều kiện áp dụng mã giảm giá cho giỏ hàng' })
  validate(@Body() body: ValidateVoucherDto) {
    return this.vouchersService.validateVoucher(body.code, Number(body.subtotal || 0));
  }

  @Get('mine')
  getMine(@CurrentUser('id') userId: string) {
    return this.vouchersService.getForCustomer(userId);
  }

  @Post('validate-for-me')
  validateForMe(@CurrentUser('id') userId: string, @Body() body: ValidateVoucherDto) {
    return this.vouchersService.validateVoucher(body.code, body.subtotal, userId);
  }
}
