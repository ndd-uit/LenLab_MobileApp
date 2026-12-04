import {
  BadRequestException,
  Body,
  Controller,
  Get,
  Post,
  ServiceUnavailableException,
  UseGuards,
} from '@nestjs/common';
import { IsString, IsUUID, Length, Matches } from 'class-validator';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { SupabaseService } from '../supabase/supabase.service.js';
export class ReturnRequestDto {
  @IsUUID() orderId!: string;
  @IsString() @Length(1, 4000) @Matches(/\S/) reason!: string;
}
@UseGuards(JwtAuthGuard)
@Controller('returns')
export class ReturnsController {
  constructor(private readonly db: SupabaseService) {}
  @Get() async list(@CurrentUser('id') userId: string) {
    const { data, error } = await this.db.client
      .from('return_requests')
      .select('*,orders(order_code,display_code)')
      .eq('user_id', userId)
      .order('created_at', { ascending: false });
    if (error)
      throw new ServiceUnavailableException('Không tải được yêu cầu đổi/trả');
    return data ?? [];
  }
  @Post() async create(
    @CurrentUser('id') userId: string,
    @Body() dto: ReturnRequestDto,
  ) {
    const { data: order, error: orderError } = await this.db.client
      .from('orders')
      .select('id,status')
      .eq('id', dto.orderId)
      .eq('user_id', userId)
      .maybeSingle();
    if (orderError)
      throw new ServiceUnavailableException('Không kiểm tra được đơn hàng');
    if (!order || !['delivered', 'completed'].includes(order.status))
      throw new BadRequestException(
        'Chỉ gửi yêu cầu đổi/trả cho đơn của bạn đã giao.',
      );
    const { data, error } = await this.db.client
      .from('return_requests')
      .insert({
        user_id: userId,
        order_id: dto.orderId,
        reason: dto.reason.trim(),
      })
      .select('*')
      .single();
    if (error?.code === '23505')
      throw new BadRequestException('Đơn hàng này đã có yêu cầu đổi/trả.');
    if (error)
      throw new ServiceUnavailableException('Không gửi được yêu cầu đổi/trả');
    return data;
  }
}
