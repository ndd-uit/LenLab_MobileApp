import { Injectable, UnauthorizedException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { PassportStrategy } from '@nestjs/passport';
import { ExtractJwt, Strategy } from 'passport-jwt';
import { SupabaseService } from '../supabase/supabase.service.js';
import { DemoModeService } from '../common/demo/demo-mode.service.js';
import { DemoStore } from '../common/demo/demo-store.js';

export interface JwtPayload {
  sub: string;
  email: string;
  role: string;
}

@Injectable()
export class JwtStrategy extends PassportStrategy(Strategy) {
  constructor(
    private readonly configService: ConfigService,
    private readonly supabase: SupabaseService,
    private readonly demoMode: DemoModeService,
    private readonly demoStore: DemoStore,
  ) {
    super({
      jwtFromRequest: ExtractJwt.fromAuthHeaderAsBearerToken(),
      ignoreExpiration: false,
      secretOrKey: configService.get<string>('JWT_SECRET') || 'default-super-secret-key-at-least-32-chars',
    });
  }

  async validate(payload: JwtPayload) {
    if (!payload.sub) {
      throw new UnauthorizedException('Token không hợp lệ');
    }
    if (this.demoMode.enabled) {
      const user = this.demoStore.getUser(payload.sub);
      if (!user) throw new UnauthorizedException('Tài khoản không tồn tại');
      return { id: user.id, email: user.email, role: user.role };
    }
    const { data: user, error } = await this.supabase.client.from('users')
      .select('id, email, role, status').eq('id', payload.sub).maybeSingle();
    if (error || !user || user.status !== 'active') throw new UnauthorizedException('Tài khoản không hợp lệ hoặc đã bị khóa');
    return { id: user.id, email: user.email, role: user.role };
  }
}

