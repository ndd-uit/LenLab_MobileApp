import {
  BadRequestException,
  Injectable,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { createHash, randomBytes } from 'node:crypto';
import * as bcrypt from 'bcrypt';
import { IsString, Length, Matches } from 'class-validator';
import { SupabaseService } from '../supabase/supabase.service.js';
export class ResetPasswordDto {
  @IsString() @Matches(/^[a-f0-9]{64}$/) token!: string;
  @IsString() @Length(6, 128) password!: string;
}
export class ChangePasswordDto {
  @IsString() @Length(1, 128) currentPassword!: string;
  @IsString() @Length(6, 128) password!: string;
}
@Injectable()
export class CredentialsService {
  constructor(
    private readonly db: SupabaseService,
    private readonly config: ConfigService,
  ) {}
  private mailConfig() {
    const apiKey = this.config.get<string>('RESEND_API_KEY')?.trim();
    const from = this.config.get<string>('EMAIL_FROM')?.trim();
    return apiKey && from ? { apiKey, from } : null;
  }

  recoveryEnabled() {
    return !!this.mailConfig();
  }

  async forgot(email: string) {
    const mail = this.mailConfig();
    if (!mail)
      throw new ServiceUnavailableException(
        'Chức năng khôi phục mật khẩu cần được cấu hình dịch vụ email.',
      );
    const { apiKey, from } = mail;
    const generic = {
      message:
        'Nếu tài khoản dùng mật khẩu tồn tại, hướng dẫn khôi phục sẽ được gửi đến email.',
    };
    const { data: user, error } = await this.db.client
      .from('users')
      .select('id,email,password,status')
      .eq('email', email.trim().toLowerCase())
      .maybeSingle();
    if (error)
      throw new ServiceUnavailableException(
        'Không thể yêu cầu khôi phục mật khẩu',
      );
    if (!user || !user.password || user.status !== 'active') return generic;
    const { data: recent, error: recentError } = await this.db.client
      .from('password_resets')
      .select('id')
      .eq('user_id', user.id)
      .gt('created_at', new Date(Date.now() - 60000).toISOString())
      .limit(1);
    if (recentError)
      throw new ServiceUnavailableException(
        'Không thể yêu cầu khôi phục mật khẩu',
      );
    if (recent?.length) return generic;
    const token = randomBytes(32).toString('hex');
    const { data: reset, error: insertError } = await this.db.client
      .from('password_resets')
      .insert({
        user_id: user.id,
        token_hash: createHash('sha256').update(token).digest('hex'),
        expires_at: new Date(Date.now() + 15 * 60000).toISOString(),
      })
      .select('id')
      .single();
    if (insertError)
      throw new ServiceUnavailableException('Không thể tạo mã khôi phục');
    try {
      const response = await fetch('https://api.resend.com/emails', {
        method: 'POST',
        signal: AbortSignal.timeout(15000),
        headers: {
          Authorization: `Bearer ${apiKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          from,
          to: [user.email],
          subject: 'LENLAB - Khôi phục mật khẩu',
          text: `Mã khôi phục dùng một lần (hết hạn sau 15 phút):\n${token}\nMở ứng dụng LENLAB, chọn Quên mật khẩu và nhập mã cùng mật khẩu mới. Nếu không yêu cầu, hãy bỏ qua email này.`,
        }),
      });
      if (!response.ok) throw new Error('mail provider rejected request');
    } catch {
      await this.db.client.from('password_resets').delete().eq('id', reset.id);
      throw new ServiceUnavailableException(
        'Không gửi được email. Vui lòng thử lại sau.',
      );
    }
    return generic;
  }
  async reset(dto: ResetPasswordDto) {
    const hash = await bcrypt.hash(dto.password, 12);
    const { data, error } = await this.db.client.rpc(
      'reset_customer_password',
      {
        p_hash: createHash('sha256').update(dto.token).digest('hex'),
        p_password: hash,
      },
    );
    if (error)
      throw new ServiceUnavailableException('Không thể đặt lại mật khẩu');
    if (!data)
      throw new BadRequestException('Mã khôi phục đã dùng hoặc hết hạn');
    return { message: 'Đã đặt lại mật khẩu. Vui lòng đăng nhập.' };
  }
  async change(userId: string, dto: ChangePasswordDto) {
    const { data: user, error } = await this.db.client
      .from('users')
      .select('password')
      .eq('id', userId)
      .single();
    if (error)
      throw new ServiceUnavailableException('Không thể kiểm tra tài khoản');
    if (
      !user.password ||
      !(await bcrypt.compare(dto.currentPassword, user.password))
    )
      throw new UnauthorizedException(
        'Mật khẩu hiện tại không đúng. Tài khoản Google tiếp tục dùng đăng nhập Google.',
      );
    const { data: updated, error: updateError } = await this.db.client
      .from('users')
      .update({
        password: await bcrypt.hash(dto.password, 12),
        updated_at: new Date().toISOString(),
      })
      .eq('id', userId)
      .eq('password', user.password)
      .select('id')
      .maybeSingle();
    if (updateError)
      throw new ServiceUnavailableException('Không thể đổi mật khẩu');
    if (!updated)
      throw new BadRequestException(
        'Tài khoản vừa thay đổi. Hãy tải lại và thử lại.',
      );
    return { message: 'Đã đổi mật khẩu.' };
  }
}
