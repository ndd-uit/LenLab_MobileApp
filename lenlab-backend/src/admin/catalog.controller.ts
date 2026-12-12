import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { Roles } from '../common/decorators/roles.decorator.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import { RolesGuard } from '../common/guards/roles.guard.js';
import { AdminCatalogService } from './catalog.service.js';
import { SupportService } from '../features/support.service.js';
import { SupportMessageDto } from '../features/features.controller.js';
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('admin')
@Controller('admin/manage')
export class AdminCatalogController {
  constructor(
    private readonly catalog: AdminCatalogService,
    private readonly support: SupportService,
  ) {}
  @Get('metadata') metadata() {
    return this.catalog.metadata();
  }
  @Get('customs') customs() {
    return this.catalog.customs();
  }
  @Patch('customs/:id/progress') progress(
    @Param('id') id: string,
    @Body('state') state: string,
  ) {
    return this.catalog.progress(id, state);
  }
  @Get('support') inbox(
    @Query('page') page = '1',
    @Query('paged') paged?: string,
    @Query('q') search = '',
  ) {
    return paged === 'true'
      ? this.support.inboxPage(page, search)
      : this.support.inbox(Number(page));
  }
  @Get('support/unread-count') supportUnread() {
    return this.support.unreadCount();
  }
  @Get('support/:userId') history(@Param('userId') id: string) {
    return this.support.history(id, true);
  }
  @Patch('support/:userId/read') read(
    @Param('userId', ParseUUIDPipe) id: string,
    @Body('ids') ids: unknown,
  ) {
    return this.support.markRead(id, ids);
  }
  @Patch('support/:userId/resolve/:messageId') resolve(
    @Param('userId', ParseUUIDPipe) id: string,
    @Param('messageId', ParseUUIDPipe) messageId: string,
  ) {
    return this.support.resolve(id, messageId);
  }
  @Post('support/:userId') send(
    @Param('userId') id: string,
    @CurrentUser('id') adminId: string,
    @Body() dto: SupportMessageDto,
  ) {
    return this.support.send(id, adminId, 'admin', dto.message);
  }
  @Get(':resource') list(
    @Param('resource') resource: string,
    @Query('page') page?: string,
  ) {
    return this.catalog.list(resource, page === undefined ? 1 : Number(page));
  }
  @Post('products/:id/variants')
  createVariants(@Param('id', ParseUUIDPipe) id: string, @Body('rows') rows: unknown) {
    return this.catalog.createVariants(id, rows);
  }
  @Patch('products/:id/labels')
  labels(@Param('id', ParseUUIDPipe) id: string, @Body() body: unknown) {
    return this.catalog.updateLabels(id, body);
  }
  @Get('products/:id/variants') productVariants(
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.catalog.productVariants(id);
  }
  @Get('products/:id/images') productImages(
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.catalog.productImages(id);
  }
  @Post('products/hide')
  @HttpCode(200)
  hideProducts(@Body('ids') ids: unknown) {
    return this.catalog.setProductsVisibility(ids, false);
  }
  @Post('products/show')
  @HttpCode(200)
  showProducts(@Body('ids') ids: unknown) {
    return this.catalog.setProductsVisibility(ids, true);
  }
  @Patch('banners/reorder') reorderBanners(@Body() body: unknown) {
    return this.catalog.reorderBanners(body);
  }
  @Post(':resource') create(
    @Param('resource') resource: string,
    @Body() body: unknown,
  ) {
    return this.catalog.save(resource, undefined, body);
  }
  @Patch(':resource/:id') update(
    @Param('resource') resource: string,
    @Param('id') id: string,
    @Body() body: unknown,
  ) {
    return this.catalog.save(resource, id, body);
  }
  @Delete(':resource/:id') remove(
    @Param('resource') resource: string,
    @Param('id') id: string,
    @Query('expectedVersion') expectedVersion?: string,
  ) {
    return this.catalog.remove(resource, id, expectedVersion);
  }
}
