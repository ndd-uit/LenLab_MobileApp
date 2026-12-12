import { Body, Controller, Get, Header, Headers, Param, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiResponse, ApiTags } from '@nestjs/swagger';
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { Public } from '../common/decorators/public.decorator.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import { PaymentsService } from './payments.service.js';

@ApiTags('Payments (Thanh toán)')
@Controller('payments')
export class PaymentsController {
  constructor(private readonly paymentsService: PaymentsService) {}

  @Public()
  @Post('sepay/webhook')
  handleSepayWebhook(@Headers('authorization') auth: string | undefined, @Body() payload: Record<string, unknown>) {
    return this.paymentsService.handleSepayWebhook(auth, payload);
  }

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Get('bank-transfer/:orderCode/qr-image')
  @Header('Cache-Control', 'no-store')
  @ApiOperation({ summary: 'Tải ảnh QR của đơn đang chờ thanh toán (base64)' })
  downloadBankTransferQr(
    @CurrentUser('id') userId: string,
    @Param('orderCode') orderCode: string,
  ) {
    return this.paymentsService.downloadBankTransferQr(orderCode, userId);
  }

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Get('bank-transfer/:orderCode')
  @ApiOperation({ summary: 'Lấy thông tin tài khoản ngân hàng & mã QR chuyển khoản' })
  getBankTransferInfo(
    @CurrentUser('id') userId: string,
    @Param('orderCode') orderCode: string,
  ) {
    return this.paymentsService.getBankTransferInfo(orderCode, userId);
  }

  @Public()
  @Get('vnpay/ipn')
  @ApiOperation({ summary: 'VNPay IPN webhook (Server-to-Server)' })
  handleVNPayIpn(@Query() query: Record<string, any>) {
    return this.paymentsService.handleVNPayIpn(query);
  }

  @Public()
  @Get('vnpay/return')
  @ApiOperation({ summary: 'VNPay redirect URL sau khi thanh toán' })
  handleVNPayReturn(@Query() query: Record<string, any>) {
    const rspCode = query['vnp_ResponseCode'];
    const orderCode = query['vnp_TxnRef'];
    return {
      orderCode,
      responseCode: rspCode,
      message: 'Đã nhận kết quả chuyển hướng. Trạng thái thanh toán được xác nhận bởi IPN.',
    };
  }

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Get('verify/:orderId')
  @ApiOperation({ summary: 'Khách hàng kiểm tra trạng thái thanh toán từ Backend' })
  @ApiResponse({ status: 200, description: 'Trạng thái thanh toán mới nhất' })
  verifyPaymentStatus(
    @CurrentUser('id') userId: string,
    @Param('orderId') orderId: string,
  ) {
    return this.paymentsService.verifyPaymentStatus(orderId, userId);
  }
}
