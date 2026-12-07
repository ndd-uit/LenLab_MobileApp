import { Controller, Get, Param, Query } from '@nestjs/common';
import { ApiOperation, ApiResponse, ApiTags } from '@nestjs/swagger';
import { Public } from '../common/decorators/public.decorator.js';
import { QueryProductsDto } from './dto/product.dto.js';
import { ProductsService } from './products.service.js';

@ApiTags('Products (Sản phẩm)')
@Controller('products')
export class ProductsController {
  constructor(private readonly productsService: ProductsService) {}

  @Public()
  @Get()
  @ApiOperation({ summary: 'Lấy danh sách sản phẩm (hỗ trợ lọc, tìm kiếm, phân trang)' })
  @ApiResponse({ status: 200, description: 'Danh sách sản phẩm' })
  findAll(@Query() query: QueryProductsDto) {
    return this.productsService.findAll(query);
  }

  @Public()
  @Get('categories')
  categories() {
    return this.productsService.categories();
  }

  @Public()
  @Get(':id')
  @ApiOperation({ summary: 'Xem chi tiết sản phẩm theo ID' })
  @ApiResponse({ status: 200, description: 'Thông tin chi tiết sản phẩm' })
  @ApiResponse({ status: 404, description: 'Không tìm thấy sản phẩm' })
  findOne(@Param('id') id: string) {
    return this.productsService.findOne(id);
  }
}
