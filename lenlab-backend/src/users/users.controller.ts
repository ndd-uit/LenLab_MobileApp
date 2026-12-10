import { Body, Controller, Delete, Get, Param, ParseUUIDPipe, Patch, Put, UseGuards } from '@nestjs/common';
import { FavoritesService } from './favorites.service.js';
import { ApiBearerAuth, ApiOperation, ApiResponse, ApiTags } from '@nestjs/swagger';
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import { UpdateProfileDto } from './dto/user.dto.js';
import { UsersService } from './users.service.js';

@ApiTags('Users (Hồ sơ cá nhân)')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('users')
export class UsersController {
  constructor(private readonly usersService: UsersService, private readonly favorites: FavoritesService) {}

  @Get('me/favorites')
  listFavorites(@CurrentUser('id') userId: string) {
    return this.favorites.list(userId);
  }

  @Put('me/favorites/:productId')
  saveFavorite(@CurrentUser('id') userId: string, @Param('productId', new ParseUUIDPipe()) productId: string) {
    return this.favorites.save(userId, productId);
  }

  @Delete('me/favorites/:productId')
  removeFavorite(@CurrentUser('id') userId: string, @Param('productId', new ParseUUIDPipe()) productId: string) {
    return this.favorites.remove(userId, productId);
  }

  @Get('me')
  @ApiOperation({ summary: 'Xem thông tin hồ sơ của tài khoản đang đăng nhập' })
  @ApiResponse({ status: 200, description: 'Thông tin hồ sơ' })
  getProfile(@CurrentUser('id') userId: string) {
    return this.usersService.getProfile(userId);
  }

  @Patch('me')
  @ApiOperation({ summary: 'Cập nhật thông tin hồ sơ (họ tên, sđt, ngày sinh, giới tính, avatar)' })
  @ApiResponse({ status: 200, description: 'Hồ sơ sau khi cập nhật' })
  updateProfile(@CurrentUser('id') userId: string, @Body() dto: UpdateProfileDto) {
    return this.usersService.updateProfile(userId, dto);
  }
}
