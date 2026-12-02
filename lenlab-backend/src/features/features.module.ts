import { Module } from '@nestjs/common';
import {
  MediaController,
  SupportController,
  ContentController,
} from './features.controller.js';
import { MediaService } from './media.service.js';
import { SupportService } from './support.service.js';
import { ContentService } from './content.service.js';
@Module({
  controllers: [
    MediaController,
    SupportController,
    ContentController,
  ],
  providers: [
    MediaService,
    SupportService,
    ContentService,
  ],
  exports: [MediaService, SupportService],
})
export class FeaturesModule {}
