import { Body, Controller, Get, Param, ParseUUIDPipe, Patch, Query, UseGuards } from '@nestjs/common';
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

  @Get('dashboard/revenue')
  getDashboardRevenue(@Query('from') from: string, @Query('to') to: string) {
    return this.adminService.getDashboardRevenue(from, to);
  }

  @Get('dashboard/low-stock')
  getLowStockVariants() {
    return this.adminService.getLowStockVariants();
  }

  @Get('orders')
  @ApiOperation({ summary: 'Lấy toàn bộ đơn hàng (lọc theo trạng thái)' })
  getAllOrders(
    @Query('status') status?: string,
    @Query('page') page?: string,
    @Query('q') search = '',
    @Query('payment') payment?: string,
  ) {
    return page === undefined
      ? this.adminService.getAllOrders(status)
      : this.adminService.orderPage(page, search, status, payment);
  }

  @Get('orders/recent')
  getRecentOrders() {
    return this.adminService.getRecentOrders();
  }

  @Get('orders/by-code/:code')
  getOrderByCode(@Param('code') code: string) {
    return this.adminService.getOrderByCode(code);
  }

  @Get('orders/by-code/:code/history')
  getOrderHistory(@Param('code') code: string) {
    return this.adminService.getOrderHistory(code);
  }

  @Patch('orders/:id/status')
  @ApiOperation({ summary: 'Cập nhật trạng thái đơn hàng (processing, shipping, delivered, cancelled)' })
  updateOrderStatus(@Param('id') id: string, @Body('status') status: string) {
    return this.adminService.updateOrderStatus(id, status);
  }


  @Get('users')
  @ApiOperation({ summary: 'Danh sách người dùng hệ thống' })
  getAllUsers(
    @Query('page') page?: string,
    @Query('q') search = '',
    @Query('role') role?: string,
    @Query('status') status?: string,
  ) {
    return page === undefined
      ? this.adminService.getAllUsers()
      : this.adminService.userPage(page, search, role, status);
  }
  @Get('users/:id')
  user(@Param('id', ParseUUIDPipe) id: string) {
    return this.adminService.getUserSummary(id);
  }
  @Get('users/:id/orders') userOrders(@Param('id') id:string){return this.adminService.userOrders(id);}
  @Get('users/:id/chat-history') userChat(@Param('id') id:string){return this.adminService.userChat(id);}

  @Patch('users/:id/status')
  @ApiOperation({ summary: 'Khóa / Mở khóa tài khoản người dùng (active / inactive)' })
  toggleUserStatus(@Param('id') id: string, @Body('status') status: 'active' | 'inactive') {
    return this.adminService.toggleUserStatus(id, status);
  }
}
