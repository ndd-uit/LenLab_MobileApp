import { Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

@Injectable()
export class DemoModeService {
  readonly enabled: boolean;

  constructor(config: ConfigService) {
    const explicit = config.get<string>('USE_MOCK_DATA')?.trim().toLowerCase();
    const url = config.get<string>('SUPABASE_URL')?.trim().toLowerCase() ?? '';
    const hasPlaceholderUrl =
      url.length === 0 ||
      url.includes('your-project.supabase.co') ||
      url.includes('mock.supabase.co');

    this.enabled = explicit === 'true' || (explicit !== 'false' && hasPlaceholderUrl);
  }
}
