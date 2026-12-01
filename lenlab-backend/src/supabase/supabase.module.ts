import { Global, Module } from '@nestjs/common';
import { DemoModeService } from '../common/demo/demo-mode.service.js';
import { DemoStore } from '../common/demo/demo-store.js';
import { SupabaseService } from './supabase.service.js';

@Global()
@Module({
  providers: [DemoModeService, DemoStore, SupabaseService],
  exports: [DemoModeService, DemoStore, SupabaseService],
})
export class SupabaseModule {}

