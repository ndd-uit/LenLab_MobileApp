import { ProductExcelController } from './product-excel.controller.js';
import { Module } from '@nestjs/common';
import { AdminController } from './admin.controller.js';
import { AdminService } from './admin.service.js';
import { FeaturesModule } from '../features/features.module.js';
import { AdminCatalogController } from './catalog.controller.js';
import { AdminCatalogService } from './catalog.service.js';
import { ErpController } from './erp.controller.js';
import { ErpService } from './erp.service.js';

@Module({
  imports: [FeaturesModule],
  controllers: [
    ProductExcelController,
    AdminController,
    AdminCatalogController,
    ErpController,
  ],
  providers: [AdminService, AdminCatalogService, ErpService],
  exports: [AdminService],
})
export class AdminModule {}
