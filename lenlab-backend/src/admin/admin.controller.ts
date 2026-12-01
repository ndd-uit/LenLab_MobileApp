import { Body, Controller, Get, Param, Patch, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Roles } from '../common/decorators/roles.decorator.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import { RolesGuard } from '../common/guards/roles.guard.js';
import { AdminService } from './admin.service.js';

@ApiTags('Admin (Quản trị viên LENLAB)')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('admin')
@Controller('admin')
export class AdminController {
  constructor(private readonly adminService: AdminService) {}

  @Get('dashboard')
  @ApiOperation({ summary: 'Thống kê tổng quan Dashboard' })
  getDashboard() {
    return this.adminService.getDashboardStats();
  }

  @Get('orders')
  @ApiOperation({ summary: 'Lấy toàn bộ đơn hàng (lọc theo trạng thái)' })
  getAllOrders(@Query('status') status?: string) {
    return this.adminService.getAllOrders(status);
  }

  @Patch('orders/:id/status')
  @ApiOperation({ summary: 'Cập nhật trạng thái đơn hàng (processing, shipping, delivered, cancelled)' })
  updateOrderStatus(@Param('id') id: string, @Body('status') status: string) {
    return this.adminService.updateOrderStatus(id, status);
  }

  @Patch('orders/:id/confirm-payment')
  @ApiOperation({ summary: 'Đối soát và xác nhận tiền chuyển khoản (không dùng ảnh biên lai)' })
  confirmBankTransfer(@Param('id') id: string) {
    return this.adminService.confirmBankTransfer(id);
  }

  @Get('users')
  @ApiOperation({ summary: 'Danh sách người dùng hệ thống' })
  getAllUsers() {
    return this.adminService.getAllUsers();
  }
  @Get('users/:id/orders') userOrders(@Param('id') id:string){return this.adminService.userOrders(id);}
  @Get('users/:id/chat-history') userChat(@Param('id') id:string){return this.adminService.userChat(id);}

  @Patch('users/:id/status')
  @ApiOperation({ summary: 'Khóa / Mở khóa tài khoản người dùng (active / inactive)' })
  toggleUserStatus(@Param('id') id: string, @Body('status') status: 'active' | 'inactive') {
    return this.adminService.toggleUserStatus(id, status);
  }
}

