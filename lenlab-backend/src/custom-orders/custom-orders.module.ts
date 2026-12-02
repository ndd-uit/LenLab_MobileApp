import { Module } from '@nestjs/common';
import { CustomOrdersController } from './custom-orders.controller.js';
import { CustomOrdersService } from './custom-orders.service.js';
import { FeaturesModule } from '../features/features.module.js';

@Module({
  imports: [FeaturesModule],
  controllers: [CustomOrdersController],
  providers: [CustomOrdersService],
  exports: [CustomOrdersService],
})
export class CustomOrdersModule {}
