import { Body, Controller, Get, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { IsString, Length, Matches } from 'class-validator';
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import { MediaService, UploadDto } from './media.service.js';
import { SupportService } from './support.service.js';
import { ContentService } from './content.service.js';

export class SupportMessageDto {
  @IsString() @Length(1, 4000) @Matches(/\S/) message!: string;
}
@ApiTags('Media')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('media')
export class MediaController {
  constructor(private readonly media: MediaService) {}
  @Post() upload(
    @CurrentUser() user: { id: string; role: string },
    @Body() dto: UploadDto,
  ) {
    return this.media.upload(user, dto);
  }
}
@ApiTags('Support')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('support')
export class SupportController {
  constructor(private readonly support: SupportService) {}
  @Get('unread-count') unread(@CurrentUser('id') id: string) {
    return this.support.customerUnreadCount(id);
  }
  @Patch('read') read(@CurrentUser('id') id: string, @Body('ids') ids: unknown) {
    return this.support.customerMarkRead(id, ids);
  }
  @Get() history(@CurrentUser('id') id: string) {
    return this.support.history(id);
  }
  @Post() send(@CurrentUser('id') id: string, @Body() dto: SupportMessageDto) {
    return this.support.send(id, id, 'user', dto.message);
  }
}
@ApiTags('Content')
@Controller('content')
export class ContentController {
  constructor(private readonly content: ContentService) {}
  @Get('banners') banners() {
    return this.content.banners();
  }

  @Get('faq') faq(@Query('q') q?: string) {
    return this.content.faq(q);
  }
}
