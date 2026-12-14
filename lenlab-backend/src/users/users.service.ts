import { Injectable, NotFoundException, ServiceUnavailableException } from '@nestjs/common';
import { DemoModeService } from '../common/demo/demo-mode.service.js';
import { DemoStore } from '../common/demo/demo-store.js';
import { SupabaseService } from '../supabase/supabase.service.js';
import { UpdateProfileDto } from './dto/user.dto.js';

@Injectable()
export class UsersService {
  constructor(
    private readonly supabase: SupabaseService,
    private readonly demoMode: DemoModeService,
    private readonly demoStore: DemoStore,
  ) {}

  async getProfile(userId: string) {
    if (this.demoMode.enabled) {
      const user = this.demoStore.getUser(userId);
      if (!user) throw new NotFoundException('Người dùng không tồn tại');
      return this.toProfile(user);
    }

    const { data: user, error } = await this.supabase.client
      .from('users')
      .select('id, email, full_name, phone, gender, birth_date, avatar, role, password')
      .eq('id', userId)
      .maybeSingle();

    if (error) throw new ServiceUnavailableException('Không thể tải hồ sơ');
    if (!user) throw new NotFoundException('Người dùng không tồn tại');
    return this.toProfile(user);
  }

  async updateProfile(userId: string, dto: UpdateProfileDto) {
    const updateData: any = {};
    if (dto.name !== undefined) updateData.full_name = dto.name;
    if (dto.phone !== undefined) updateData.phone = dto.phone;
    if (dto.gender !== undefined) updateData.gender = dto.gender;
    if (dto.birthday !== undefined) updateData.birth_date = dto.birthday;
    if (dto.avatar !== undefined) updateData.avatar = dto.avatar;

    if (this.demoMode.enabled) {
      const user = this.demoStore.updateUser(userId, {
        ...(dto.name !== undefined ? { full_name: dto.name } : {}),
        ...(dto.phone !== undefined ? { phone: dto.phone } : {}),
        ...(dto.avatar !== undefined ? { avatar: dto.avatar } : {}),
      });
      if (!user) throw new NotFoundException('Người dùng không tồn tại');
      return this.toProfile(user);
    }

    const { error } = await this.supabase.client.from('users').update(updateData).eq('id', userId);
    if (error) throw new ServiceUnavailableException('Không thể cập nhật hồ sơ');

    return this.getProfile(userId);
  }

  private toProfile(user: any) {
    return {
      id: user.id,
      name: user.full_name,
      email: user.email,
      phone: user.phone || null,
      gender: user.gender || null,
      birthday: user.birth_date || null,
      avatar: user.avatar,
      role: user.role,
      hasPassword: Boolean(user.password),
    };
  }
}
