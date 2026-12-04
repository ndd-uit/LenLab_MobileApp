import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { createClient, SupabaseClient } from '@supabase/supabase-js';

@Injectable()
export class SupabaseService {
  private readonly logger = new Logger(SupabaseService.name);
  public client!: SupabaseClient;
  private readonly supabaseUrl: string;

  constructor(private readonly configService: ConfigService) {
    const supabaseUrl = this.configService.get<string>('SUPABASE_URL') || 'https://mock.supabase.co';
    this.supabaseUrl = supabaseUrl;
    const supabaseKey = this.configService.get<string>('SUPABASE_SERVICE_ROLE_KEY') || this.configService.get<string>('SUPABASE_ANON_KEY') || 'mock-key';

    try {
      this.client = createClient(supabaseUrl, supabaseKey, {
        auth: {
          persistSession: false,
          autoRefreshToken: false,
        },
      });
      this.logger.log(`Supabase client initialized with URL: ${supabaseUrl}`);
    } catch (err) {
      this.logger.error('Failed to initialize Supabase client:', err);
    }
  }

  isLocalPublicImageUrl(value: string) {
    try {
      const image = new URL(value);
      return image.protocol === 'http:' &&
        (image.hostname === 'localhost' || image.hostname === '127.0.0.1') &&
        image.origin === new URL(this.supabaseUrl).origin &&
        !image.username && !image.password &&
        image.pathname.startsWith('/storage/v1/object/public/lenlab-images/');
    } catch {
      return false;
    }
  }
}
