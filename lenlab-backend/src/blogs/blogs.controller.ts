import { Controller, Get, Param } from '@nestjs/common';
import { ApiOperation, ApiTags } from '@nestjs/swagger';
import { Public } from '../common/decorators/public.decorator.js';
import { BlogsService } from './blogs.service.js';

@ApiTags('Blogs (Bài viết & Mua nhanh từ bài hướng dẫn)')
@Controller('blogs')
export class BlogsController {
  constructor(private readonly blogsService: BlogsService) {}

  @Public()
  @Get()
  @ApiOperation({ summary: 'Lấy danh sách các bài viết Blog/Tin tức/Hướng dẫn' })
  findAll() {
    return this.blogsService.findAll();
  }

  @Public()
  @Get(':id')
  @ApiOperation({ summary: 'Xem chi tiết bài viết Blog kèm danh sách bộ nguyên liệu đan móc (Blog CTA)' })
  findOne(@Param('id') id: string) {
    return this.blogsService.findOne(id);
  }
}

