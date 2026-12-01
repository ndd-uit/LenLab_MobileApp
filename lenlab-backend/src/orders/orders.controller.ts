import { Body, Controller, Get, Param, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiResponse, ApiTags } from '@nestjs/swagger';
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import { CancelOrderDto, CreateOrderDto } from './dto/order.dto.js';
import { OrdersService } from './orders.service.js';

@ApiTags('Orders (Đơn hàng & Checkout)')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('orders')
export class OrdersController {
  constructor(private readonly ordersService: OrdersService) {}

  @Post()
  @ApiOperation({ summary: 'Đặt hàng mới (Checkout COD / Chuyển khoản / VNPay)' })
  @ApiResponse({ status: 201, description: 'Đơn hàng được tạo thành công kèm thông tin thanh toán' })
  createOrder(@CurrentUser('id') userId: string, @Body() dto: CreateOrderDto) {
    return this.ordersService.createOrder(userId, dto);
  }

  @Get()
  @ApiOperation({ summary: 'Lấy lịch sử đơn hàng của tài khoản' })
  getOrders(@CurrentUser('id') userId: string) {
    return this.ordersService.getOrders(userId);
  }

  @Get(':id')
  @ApiOperation({ summary: 'Xem chi tiết một đơn hàng' })
  getOrderById(@CurrentUser('id') userId: string, @Param('id') id: string) {
    return this.ordersService.getOrderById(userId, id);
  }

  @Post(':id/cancel')
  @ApiOperation({ summary: 'Hủy đơn hàng (khi đơn đang chờ xác nhận)' })
  cancelOrder(
    @CurrentUser('id') userId: string,
    @Param('id') id: string,
    @Body() dto: CancelOrderDto,
  ) {
    return this.ordersService.cancelOrder(userId, id, dto);
  }

  @Post(':id/reorder')
  @ApiOperation({ summary: 'Mua lại (thêm toàn bộ sản phẩm của đơn cũ vào giỏ hàng)' })
  reorder(@CurrentUser('id') userId: string, @Param('id') id: string) {
    return this.ordersService.reorder(userId, id);
  }
}

