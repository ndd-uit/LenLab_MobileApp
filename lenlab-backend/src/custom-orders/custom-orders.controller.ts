import {
  Body,
  Controller,
  Get,
  Param,
  Patch,
  Post,
  UseGuards,
} from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiOperation,
  ApiResponse,
  ApiTags,
} from '@nestjs/swagger';
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { Roles } from '../common/decorators/roles.decorator.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import { RolesGuard } from '../common/guards/roles.guard.js';
import { CustomOrdersService } from './custom-orders.service.js';
import {
  CreateCustomOrderDto,
  QuoteCustomOrderDto,
} from './dto/custom-order.dto.js';

@ApiTags('Custom Orders (Đặt sản phẩm len theo yêu cầu)')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('custom-orders')
export class CustomOrdersController {
  constructor(private readonly customOrdersService: CustomOrdersService) {}

  @Post()
  @ApiOperation({ summary: 'Tạo yêu cầu đặt hàng custom mới' })
  @ApiResponse({ status: 201, description: 'Yêu cầu được gửi thành công' })
  create(@CurrentUser('id') userId: string, @Body() dto: CreateCustomOrderDto) {
    return this.customOrdersService.create(userId, dto);
  }

  @Get()
  @ApiOperation({ summary: 'Lấy danh sách các yêu cầu custom của tôi' })
  findAll(@CurrentUser('id') userId: string) {
    return this.customOrdersService.findAll(userId);
  }

  @Get(':id')
  @ApiOperation({ summary: 'Xem chi tiết yêu cầu custom' })
  findOne(@CurrentUser('id') userId: string, @Param('id') id: string) {
    return this.customOrdersService.findOne(userId, id);
  }

  @Post(':id/accept')
  @ApiOperation({ summary: 'Khách hàng chốt / đồng ý với mức giá báo' })
  acceptQuote(@CurrentUser('id') userId: string, @Param('id') id: string) {
    return this.customOrdersService.acceptQuote(userId, id);
  }

  @Post(':id/reject')
  @ApiOperation({ summary: 'Khách hàng từ chối báo giá' })
  rejectQuote(@CurrentUser('id') userId: string, @Param('id') id: string) {
    return this.customOrdersService.rejectQuote(userId, id);
  }

  @UseGuards(RolesGuard)
  @Roles('admin')
  @Patch(':id/quote')
  @ApiOperation({ summary: '[Admin] Gửi báo giá cho yêu cầu custom' })
  adminQuote(@Param('id') id: string, @Body() dto: QuoteCustomOrderDto) {
    return this.customOrdersService.adminQuote(id, dto);
  }
}
