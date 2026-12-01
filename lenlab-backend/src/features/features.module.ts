import { Module } from '@nestjs/common';
import {
  MediaController,
  SupportController,
  ContentController,
} from './features.controller.js';
import { MediaService } from './media.service.js';
import { SupportService } from './support.service.js';
import { ContentService } from './content.service.js';
import {
  DigitalLibraryController,
  DigitalLibraryService,
} from './digital.controller.js';
import { ReturnsController } from './returns.controller.js';
@Module({
  controllers: [
    MediaController,
    SupportController,
    ContentController,
    DigitalLibraryController,
    ReturnsController,
  ],
  providers: [
    MediaService,
    SupportService,
    ContentService,
    DigitalLibraryService,
  ],
  exports: [MediaService, SupportService],
})
export class FeaturesModule {}
