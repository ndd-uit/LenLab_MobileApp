import {
  Body,
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import {
  IsBoolean,
  IsInt,
  IsISO8601,
  IsString,
  Length,
  Max,
  Min,
  Matches,
  IsIn,
  ValidateIf,
} from 'class-validator';
import { Transform } from 'class-transformer';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import { RolesGuard } from '../common/guards/roles.guard.js';
import { Roles } from '../common/decorators/roles.decorator.js';
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { ErpService } from './erp.service.js';
class AdjustStockDto {
  @IsInt() @Min(-2147483647) @Max(2147483647) delta!: number;
  @IsInt() @Min(0) @Max(2147483647) expectedStock!: number;
  @IsString() @Length(3, 1000) reason!: string;
}
class NoteDto {
  @IsString() @Length(1, 4000) @Matches(/\S/) body!: string;
  @IsBoolean() flagged!: boolean;
}
class AdvanceOrderDto {
  @IsIn(['processing', 'shipping', 'delivered', 'cancelled']) status!: string;
  @IsString() expectedStatus!: string;
}
class UpdateOrderRecipientDto {
  @Transform(({ value }) => typeof value === 'string' ? value.trim() : value)
  @IsString() @Length(1, 255) recipientName!: string;

  @Transform(({ value }) => typeof value === 'string' ? value.replace(/\s+/g, '') : value)
  @IsString() @Length(8, 16) @Matches(/^\+?[0-9]{8,15}$/)
  phone!: string;

  @ValidateIf((_object, value) => value !== null)
  @IsISO8601()
  expectedUpdatedAt!: string | null;
}
@Controller('admin/erp')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('admin')
export class ErpController {
  constructor(private readonly erp: ErpService) {}
  @Get('revenue') revenue(
    @Query('from') from?: string,
    @Query('to') to?: string,
  ) {
    return this.erp.revenue(from, to);
  }
  @Get('orders') orders(
    @Query('page') page?: string,
    @Query('status') status?: string,
    @Query('q') q?: string,
  ) {
    return this.erp.orders(page, status, q);
  }
  @Get('orders/:id') order(@Param('id') id: string) {
    return this.erp.order(id);
  }
  @Patch('orders/:id/status') advance(
    @Param('id') id: string,
    @Body() body: AdvanceOrderDto,
    @CurrentUser('id') admin: string,
  ) {
    return this.erp.advanceOrder(id, body.status, body.expectedStatus, admin);
  }
  @Patch('orders/:id/recipient')
  updateRecipient(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() body: UpdateOrderRecipientDto,
  ) {
    return this.erp.updateOrderRecipient(id, body);
  }
  @Get('cases') cases(@Query('page') page?: string) {
    return this.erp.cases(page);
  }
  @Get('customers') customers(
    @Query('page') page?: string,
    @Query('q') q?: string,
  ) {
    return this.erp.customers(page, q);
  }
  @Get('customers/:id') customer(@Param('id') id: string) {
    return this.erp.customer(id);
  }
  @Get('inventory') inventory(
    @Query('page') page?: string,
    @Query('q') q?: string,
    @Query('low') low?: string,
  ) {
    return this.erp.inventory(page, q, low);
  }
  @Get('movements') movements(
    @Query('page') page?: string,
    @Query('variant') variant?: string,
  ) {
    return this.erp.movements(page, variant);
  }
  @Post('inventory/:id/adjust') adjust(
    @Param('id') id: string,
    @Body() dto: AdjustStockDto,
    @CurrentUser('id') admin: string,
  ) {
    return this.erp.adjust(id, dto, admin);
  }
  @Get('notes/:type/:id') notes(
    @Param('type') type: string,
    @Param('id') id: string,
  ) {
    return this.erp.notes(type, id);
  }
  @Post('notes/:type/:id') note(
    @Param('type') type: string,
    @Param('id') id: string,
    @Body() dto: NoteDto,
    @CurrentUser('id') admin: string,
  ) {
    return this.erp.addNote(type, id, dto, admin);
  }
  @Patch('notes/:id/resolve') resolve(
    @Param('id') id: string,
    @CurrentUser('id') admin: string,
  ) {
    return this.erp.resolveNote(id, admin);
  }
  @Get('audit') audit(@Query('page') page?: string) {
    return this.erp.audits(page);
  }
  @Get('media') media(
    @Query('bucket') bucket = 'lenlab-images',
    @Query('prefix') prefix = '',
    @Query('page') page?: string,
  ) {
    return this.erp.media(bucket, prefix, page);
  }
}
