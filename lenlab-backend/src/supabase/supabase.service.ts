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

  async catalogImageBytes(value: string): Promise<Buffer> {
    const url = new URL(value);
    const prefix = '/storage/v1/object/public/lenlab-images/';
    if (url.origin !== new URL(this.supabaseUrl).origin ||
        !url.pathname.startsWith(prefix) || url.username || url.password) {
      throw new Error('Unsupported catalog image');
    }
    const path = decodeURIComponent(url.pathname.slice(prefix.length));
    if (path.split('/').some(part => !part || part === '.' || part === '..' || part.includes('\\'))) {
      throw new Error('Invalid catalog path');
    }
    const { data, error } = await this.client.storage.from('lenlab-images').download(path);
    if (error || !data || data.size > 5 * 1024 * 1024) throw new Error('Invalid image');
    return Buffer.from(await data.arrayBuffer());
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
