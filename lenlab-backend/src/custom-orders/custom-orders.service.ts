import {
  BadRequestException,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { DemoModeService } from '../common/demo/demo-mode.service.js';
import { DemoCustomOrder, DemoStore } from '../common/demo/demo-store.js';
import { SupabaseService } from '../supabase/supabase.service.js';
import {
  CreateCustomOrderDto,
  QuoteCustomOrderDto,
} from './dto/custom-order.dto.js';
import { MediaService } from '../features/media.service.js';
import { randomUUID } from 'node:crypto';

@Injectable()
export class CustomOrdersService {
  constructor(
    private readonly supabase: SupabaseService,
    private readonly demoMode: DemoModeService,
    private readonly demoStore: DemoStore,
    private readonly media: MediaService,
  ) {}

  async create(userId: string, dto: CreateCustomOrderDto) {
    if (this.demoMode.enabled) {
      const orders = [...this.demoStore.getCustomOrders(userId)];
      const created: DemoCustomOrder = {
        id: this.demoStore.id('custom'),
        user_id: userId,
        custom_code: `CUS-${this.demoStore.id('request').toUpperCase()}`,
        title: dto.title,
        description: dto.description,
        image: dto.image || 'default-sample.png',
        state: 'waiting',
        price: 0,
        created_at: new Date().toISOString(),
      };
      orders.unshift(created);
      this.demoStore.saveCustomOrders(userId, orders);
      return created;
    }

    if (dto.image && !dto.image.startsWith(`${userId}/custom/`))
      throw new BadRequestException(
        'Ảnh mẫu phải được tải lên từ tài khoản của bạn',
      );
    const customCode = `CUS-${randomUUID()}`;
    const newRequest = {
      user_id: userId,
      custom_code: customCode,
      title: dto.title,
      description: dto.description,
      image: dto.image || null,
      state: 'waiting', // waiting -> quoted -> accepted / rejected
      price: 0,
      created_at: new Date().toISOString(),
    };

    const { data, error } = await this.supabase.client
      .from('custom_product_requests')
      .insert(newRequest)
      .select()
      .maybeSingle();

    if (error || !data) {
      throw new ServiceUnavailableException('Không thể tạo yêu cầu custom');
    }

    return data;
  }

  async findAll(userId: string) {
    if (this.demoMode.enabled) return this.demoStore.getCustomOrders(userId);

    const { data: list, error } = await this.supabase.client
      .from('custom_product_requests')
      .select('*')
      .eq('user_id', userId)
      .order('created_at', { ascending: false });

    if (error) {
      throw new ServiceUnavailableException('Không thể tải yêu cầu custom');
    }

    return Promise.all(
      (list ?? []).map(async (item) => ({
        ...item,
        image: await this.media.customImage(item.image),
        internal_note: undefined,
      })),
    );
  }

  async findOne(userId: string, id: string) {
    if (this.demoMode.enabled) {
      const item = this.demoStore
        .getCustomOrders(userId)
        .find(
          (candidate) => candidate.id === id || candidate.custom_code === id,
        );
      if (!item) throw new NotFoundException('Yêu cầu custom không tồn tại');
      return item;
    }

    const all = await this.findAll(userId);
    const item = all.find((i: any) => i.id === id || i.custom_code === id);
    if (!item) throw new NotFoundException('Yêu cầu custom không tồn tại');
    return item;
  }

  async acceptQuote(userId: string, id: string) {
    const item = await this.findOne(userId, id);
    if (item.state !== 'quoted') {
      throw new BadRequestException(
        'Chỉ có thể đồng ý báo giá khi Admin đã báo giá',
      );
    }

    if (this.demoMode.enabled) {
      item.state = 'accepted';
      return {
        success: true,
        id: item.id,
        state: 'accepted',
        message: 'Bạn đã chốt đơn custom thành công!',
      };
    }

    const { data: accepted, error } = await this.supabase.client
      .from('custom_product_requests')
      .update({ state: 'accepted', updated_at: new Date().toISOString() })
      .eq('id', item.id)
      .eq('user_id', userId)
      .eq('state', 'quoted')
      .select('id')
      .maybeSingle();

    if (error)
      throw new ServiceUnavailableException(
        'Không thể cập nhật yêu cầu custom',
      );
    if (!accepted)
      throw new BadRequestException(
        'Báo giá đã thay đổi. Vui lòng tải lại yêu cầu.',
      );

    return {
      success: true,
      id,
      state: 'accepted',
      message: 'Bạn đã chốt đơn custom thành công!',
    };
  }

  async rejectQuote(userId: string, id: string) {
    const item = await this.findOne(userId, id);
    if (!['waiting', 'quoted'].includes(item.state))
      throw new BadRequestException('Yêu cầu này không thể từ chối nữa');
    if (this.demoMode.enabled) {
      item.state = 'rejected';
      return {
        success: true,
        id: item.id,
        state: 'rejected',
        message: 'Đã từ chối báo giá đơn custom.',
      };
    }

    const { data: rejected, error } = await this.supabase.client
      .from('custom_product_requests')
      .update({ state: 'rejected', updated_at: new Date().toISOString() })
      .eq('id', item.id)
      .eq('user_id', userId)
      .in('state', ['waiting', 'quoted'])
      .select('id')
      .maybeSingle();

    if (error)
      throw new ServiceUnavailableException(
        'Không thể cập nhật yêu cầu custom',
      );
    if (!rejected)
      throw new BadRequestException('Yêu cầu đã thay đổi. Vui lòng tải lại.');

    return {
      success: true,
      id,
      state: 'rejected',
      message: 'Đã từ chối báo giá đơn custom.',
    };
  }

  // Admin methods
  async adminQuote(id: string, dto: QuoteCustomOrderDto) {
    if (this.demoMode.enabled) {
      for (const orders of this.demoStore.customOrdersForAllUsers()) {
        const item = orders.find(
          (candidate) => candidate.id === id || candidate.custom_code === id,
        );
        if (item) {
          item.state = 'quoted';
          item.price = dto.price;
          item.internal_note = dto.note || '';
          return {
            success: true,
            id: item.id,
            price: item.price,
            state: 'quoted',
          };
        }
      }
      throw new NotFoundException('Yêu cầu custom không tồn tại');
    }

    const { data: quoted, error } = await this.supabase.client
      .from('custom_product_requests')
      .update({
        state: 'quoted',
        price: dto.price,
        internal_note: dto.note || '',
        customer_note: dto.note || '',
        updated_at: new Date().toISOString(),
      })
      .eq('id', id)
      .in('state', ['waiting', 'quoted'])
      .select('id')
      .maybeSingle();

    if (error)
      throw new ServiceUnavailableException('Không thể báo giá yêu cầu custom');
    if (!quoted)
      throw new BadRequestException(
        'Yêu cầu đã thay đổi hoặc không còn chờ báo giá',
      );

    return {
      success: true,
      id,
      price: dto.price,
      state: 'quoted',
    };
  }
}
