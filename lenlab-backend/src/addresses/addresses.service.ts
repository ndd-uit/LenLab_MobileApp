import {
  BadRequestException,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { DemoModeService } from '../common/demo/demo-mode.service.js';
import { DemoAddress, DemoStore } from '../common/demo/demo-store.js';
import { SupabaseService } from '../supabase/supabase.service.js';
import { CreateAddressDto } from './dto/address.dto.js';

@Injectable()
export class AddressesService {
  constructor(
    private readonly supabase: SupabaseService,
    private readonly demoMode: DemoModeService,
    private readonly demoStore: DemoStore,
  ) {}

  async findAll(userId: string) {
    if (this.demoMode.enabled) return this.demoStore.getAddresses(userId);

    const { data: addresses, error } = await this.supabase.client
      .from('addresses')
      .select('*')
      .eq('user_id', userId)
      .order('is_default', { ascending: false });

    if (error)
      throw new ServiceUnavailableException('Không thể tải sổ địa chỉ');
    return addresses ?? [];
  }

  async create(userId: string, dto: CreateAddressDto) {
    if (this.demoMode.enabled) {
      const addresses = [...this.demoStore.getAddresses(userId)];
      if (dto.isDefault ?? true) {
        for (const address of addresses) address.is_default = false;
      }
      const created: DemoAddress = {
        id: this.demoStore.id('address'),
        user_id: userId,
        recipient_name: dto.name,
        phone: dto.phone,
        province: dto.city,
        district: dto.district ?? '',
        ward: dto.ward,
        address_detail: dto.street,
        is_default: dto.isDefault ?? true,
      };
      addresses.push(created);
      this.demoStore.saveAddresses(userId, addresses);
      return created;
    }

    const { data, error } = await this.supabase.client.rpc(
      'save_customer_address',
      {
        p_user: userId,
        p_id: null,
        p_data: { ...dto, district: dto.district ?? '' },
      },
    );

    if (error || !data) {
      throw new ServiceUnavailableException('Không thể tạo địa chỉ');
    }
    return data;
  }

  async update(userId: string, id: string, dto: CreateAddressDto) {
    const { data, error } = await this.supabase.client.rpc(
      'save_customer_address',
      {
        p_user: userId,
        p_id: id,
        p_data: { ...dto, district: dto.district ?? '' },
      },
    );
    if (error?.code === 'P0001') throw new NotFoundException(error.message);
    if (error || !data)
      throw new ServiceUnavailableException('Không thể sửa địa chỉ');
    return data;
  }

  async delete(userId: string, id: string) {
    if (this.demoMode.enabled) {
      const addresses = [...this.demoStore.getAddresses(userId)];
      const target = addresses.find((address) => address.id === id);
      if (!target) throw new NotFoundException('Địa chỉ không tồn tại');
      if (target.is_default) {
        throw new BadRequestException('Không thể xóa địa chỉ mặc định');
      }
      this.demoStore.saveAddresses(
        userId,
        addresses.filter((address) => address.id !== id),
      );
      return { success: true, message: 'Đã xóa địa chỉ' };
    }

    const { data, error } = await this.supabase.client
      .from('addresses')
      .delete()
      .eq('id', id)
      .eq('user_id', userId)
      .eq('is_default', false)
      .select('id')
      .maybeSingle();

    if (error) throw new ServiceUnavailableException('Không thể xóa địa chỉ');
    if (!data) throw new NotFoundException('Địa chỉ không tồn tại');

    return { success: true, message: 'Đã xóa địa chỉ' };
  }

  async setDefault(userId: string, id: string) {
    if (this.demoMode.enabled) {
      const addresses = [...this.demoStore.getAddresses(userId)];
      if (!addresses.some((address) => address.id === id)) {
        throw new NotFoundException('Địa chỉ không tồn tại');
      }
      for (const address of addresses) address.is_default = address.id === id;
      this.demoStore.saveAddresses(userId, addresses);
      return addresses;
    }

    const { data: target, error: targetError } = await this.supabase.client
      .from('addresses')
      .select('id')
      .eq('id', id)
      .eq('user_id', userId)
      .maybeSingle();

    if (targetError)
      throw new ServiceUnavailableException('Không thể kiểm tra địa chỉ');
    if (!target) throw new NotFoundException('Địa chỉ không tồn tại');

    const { error: setError } = await this.supabase.client.rpc(
      'set_customer_default_address',
      { p_user: userId, p_id: id },
    );

    if (setError)
      throw new ServiceUnavailableException(
        'Không thể cập nhật địa chỉ mặc định',
      );

    return this.findAll(userId);
  }
}
