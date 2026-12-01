import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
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
  @Get('support/:userId') history(@Param('userId') id: string) {
    return this.support.history(id);
  }
  @Post('support/:userId') send(
    @CurrentUser('id') adminId: string,
    @Param('userId') id: string,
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
  @Post(':resource') create(
    @Param('resource') resource: string,
    @Body() body: unknown,
    @CurrentUser('id') adminId: string,
  ) {
    return this.catalog.save(resource, undefined, body, adminId);
  }
  @Patch(':resource/:id') update(
    @Param('resource') resource: string,
    @Param('id') id: string,
    @Body() body: unknown,
    @CurrentUser('id') adminId: string,
  ) {
    return this.catalog.save(resource, id, body, adminId);
  }
  @Delete(':resource/:id') remove(
    @Param('resource') resource: string,
    @Param('id') id: string,
  ) {
    return this.catalog.remove(resource, id);
  }
}
