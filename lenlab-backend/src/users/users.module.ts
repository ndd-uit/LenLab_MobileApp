import { Module } from '@nestjs/common';
import { UsersController } from './users.controller.js';
import { UsersService } from './users.service.js';
import { FavoritesService } from './favorites.service.js';

@Module({
  controllers: [UsersController],
  providers: [UsersService, FavoritesService],
  exports: [UsersService],
})
export class UsersModule {}
