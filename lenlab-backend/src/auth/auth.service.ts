import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  Logger,
  UnauthorizedException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcrypt';
import { DemoModeService } from '../common/demo/demo-mode.service.js';
import { DemoStore } from '../common/demo/demo-store.js';
import { SupabaseService } from '../supabase/supabase.service.js';
import { GoogleAuthDto, LoginDto, RegisterDto } from './dto/auth.dto.js';
import { OAuth2Client } from 'google-auth-library';
import { ConfigService } from '@nestjs/config';

@Injectable()
export class AuthService {
  private readonly logger = new Logger(AuthService.name);

  constructor(
    private readonly supabase: SupabaseService,
    private readonly jwtService: JwtService,
    private readonly demoMode: DemoModeService,
    private readonly demoStore: DemoStore,
    private readonly config: ConfigService,
  ) {}

  async google(dto: GoogleAuthDto) {
    const audience = this.config.get<string>('GOOGLE_WEB_CLIENT_ID');
    if (!audience)
      throw new ServiceUnavailableException('Chưa cấu hình đăng nhập Google.');
    let claims;
    try {
      claims = (
        await new OAuth2Client().verifyIdToken({ idToken: dto.token, audience })
      ).getPayload();
    } catch {
      throw new UnauthorizedException('Không thể xác minh tài khoản Google.');
    }
    if (!claims?.sub || !claims.email || !claims.email_verified)
      throw new UnauthorizedException('Google chưa xác thực email.');
    const email = claims.email.toLowerCase().trim();
    const { data: existing, error } = await this.supabase.client
      .from('users')
      .select('*')
      .eq('google_id', claims.sub)
      .maybeSingle();
    if (error)
      throw new ServiceUnavailableException('Không thể tải tài khoản.');
    if (existing) {
      if (existing.status !== 'active' || existing.role !== 'customer')
        throw new ForbiddenException('Tài khoản không khả dụng.');
      return this.generateAuthResponse(existing);
    }
    const { data: emailUser, error: emailError } = await this.supabase.client
      .from('users')
      .select('id')
      .eq('email', email)
      .maybeSingle();
    if (emailError)
      throw new ServiceUnavailableException('Không thể kiểm tra tài khoản.');
    if (emailUser)
      throw new ConflictException(
        'Email đã có tài khoản. Hãy đăng nhập bằng mật khẩu hiện tại.',
      );
    const { data: user, error: insertError } = await this.supabase.client
      .from('users')
      .insert({
        email,
        google_id: claims.sub,
        full_name: claims.name?.trim() || email,
        role: 'customer',
        status: 'active',
      })
      .select('*')
      .single();
    if (insertError || !user)
      throw new ConflictException(
        'Không thể tạo tài khoản Google. Vui lòng thử lại.',
      );
    return this.generateAuthResponse(user);
  }

  async register(dto: RegisterDto) {
    if (this.demoMode.enabled) {
      if (
        this.demoStore.findUser(dto.email) ||
        (dto.phone && this.demoStore.findUser(dto.phone))
      ) {
        throw new ConflictException(
          'Email này đã được sử dụng. Vui lòng đăng nhập.',
        );
      }
      const user = this.demoStore.addUser({
        email: dto.email.toLowerCase().trim(),
        password: dto.password,
        full_name: dto.fullName.trim(),
        phone: dto.phone || null,
      });
      return this.generateAuthResponse(user);
    }

    // 1. Kiểm tra email đã tồn tại chưa
    const { data: existingUser } = await this.supabase.client
      .from('users')
      .select('id')
      .eq('email', dto.email.toLowerCase().trim())
      .maybeSingle();

    if (existingUser) {
      throw new ConflictException(
        'Email này đã được sử dụng. Vui lòng đăng nhập.',
      );
    }

    // 2. Hash mật khẩu
    const hashedPassword = await bcrypt.hash(dto.password, 10);

    // 3. Tạo user mới
    const { data: newUser, error } = await this.supabase.client
      .from('users')
      .insert({
        full_name: dto.fullName.trim(),
        email: dto.email.toLowerCase().trim(),
        password: hashedPassword,
        phone: dto.phone || null,
        role: 'customer',
        status: 'active',
      })
      .select('id, email, full_name, role, status, avatar, phone')
      .single();

    if (error || !newUser) {
      this.logger.error('Error creating user:', error);
      throw new BadRequestException(
        'Không thể đăng ký tài khoản. Vui lòng thử lại.',
      );
    }

    return this.generateAuthResponse(newUser, true);
  }

  async login(dto: LoginDto) {
    if (this.demoMode.enabled) {
      const user = this.demoStore.findUser(dto.email);
      if (!user || user.password !== dto.password) {
        throw new UnauthorizedException(
          'Tài khoản hoặc mật khẩu không chính xác',
        );
      }
      return this.generateAuthResponse(user);
    }

    const emailOrPhone = dto.email.toLowerCase().trim();

    // Tìm theo email hoặc sđt
    const { data: user, error } = await this.supabase.client
      .from('users')
      .select('*')
      .or(`email.eq.${emailOrPhone},phone.eq.${emailOrPhone}`)
      .maybeSingle();

    if (error || !user) {
      throw new UnauthorizedException(
        'Tài khoản hoặc mật khẩu không chính xác',
      );
    }

    if (user.status === 'inactive') {
      throw new ForbiddenException(
        'Tài khoản của bạn đã bị khóa. Vui lòng liên hệ Admin.',
      );
    }

    if (!user.password) {
      throw new UnauthorizedException(
        'Tài khoản này được đăng nhập qua Google. Vui lòng chọn Đăng nhập Google.',
      );
    }

    const isMatch = await bcrypt.compare(dto.password, user.password);
    if (!isMatch) {
      throw new UnauthorizedException(
        'Tài khoản hoặc mật khẩu không chính xác',
      );
    }

    return this.generateAuthResponse(user);
  }

  generateAuthResponse(user: {
    id: string;
    email: string;
    full_name: string;
    role: string;
    password?: string | null;
    avatar?: string | null;
    phone?: string | null;
  }, hasPassword = Boolean(user.password)) {
    const payload = {
      sub: user.id,
      email: user.email,
      role: user.role,
    };

    const accessToken = this.jwtService.sign(payload, { expiresIn: '7d' });
    const refreshToken = this.jwtService.sign(payload, { expiresIn: '30d' });

    return {
      accessToken,
      refreshToken,
      user: {
        id: user.id,
        email: user.email,
        fullName: user.full_name,
        hasPassword,
        role: user.role,
        avatar: user.avatar || null,
        phone: user.phone || null,
      },
    };
  }
}
