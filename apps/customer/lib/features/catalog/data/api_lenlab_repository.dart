import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:lenlab_shared/lenlab_shared.dart';

class ApiLenlabRepository implements LenlabRepository {
  ApiLenlabRepository({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl =
          baseUrl ??
          const String.fromEnvironment(
            'LENLAB_API_URL',
            defaultValue: 'http://10.0.2.2:3000/api',
          );
  final http.Client _client;
  final String _baseUrl;

  Future<dynamic> _get(String path) async {
    try {
      final response = await _client
          .get(Uri.parse('$_baseUrl$path'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200)
        throw const RepositoryException('Không thể tải sản phẩm.');
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on TimeoutException {
      throw const RepositoryException('Kết nối quá thời gian.');
    } on http.ClientException {
      throw const RepositoryException('Không kết nối được backend.');
    } on FormatException {
      throw const RepositoryException('Dữ liệu sản phẩm không hợp lệ.');
    }
  }

  @override
  Future<List<Product>> products() async {
    final List<dynamic> all = [];
    var page = 1;
    while (true) {
      final result = await _get('/products?page=$page&limit=100');
      if (result is! Map || result['data'] is! List)
        throw const RepositoryException('Dữ liệu sản phẩm không hợp lệ.');
      final batch = result['data'] as List;
      all.addAll(batch);
      final total = result['total'];
      if (batch.isEmpty || total is! num || all.length >= total) break;
      page++;
    }
    return all.map((data) {
      final variants = (data['product_variants'] as List?) ?? [];
      final images = (data['product_images'] as List?) ?? [];
      final category = data['categories'];
      final stock = variants.fold<int>(
        0,
        (sum, v) => sum + ((v['stock'] as num?)?.toInt() ?? 0),
      );
      final primary = images
          .where((image) => image['is_primary'] == true)
          .toList();
      final image = primary.isNotEmpty
          ? primary.first
          : images.isNotEmpty
          ? images.first
          : null;
      final standard = variants
          .where((variant) => variant['name'] == 'Tiêu chuẩn')
          .toList();
      return Product(
        id: data['id'] as String,
        name: data['name'] as String,
        type: data['type'] as String? ?? 'physical',
        variants: variants
            .map(
              (v) => ProductVariant(
                name: v['name'] as String,
                price: (v['price'] as num).round(),
                stock: (v['stock'] as num).toInt(),
                sku: v['sku'] as String? ?? '',
              ),
            )
            .toList(),
        images: images.map((i) => i['url'] as String).toList(),
        price: (data['price'] as num).round(),
        image: image == null ? '' : (image['url'] as String? ?? ''),
        category: category is Map ? category['name'] as String? ?? '' : '',
        stock: stock,
        sku: standard.isEmpty ? '' : (standard.first['sku'] as String? ?? ''),
        detail: data['detail'] as String? ?? '',
        oldPrice: (data['old_price'] as num?)?.round(),
        rating: (data['avg_rating'] as num?)?.toDouble() ?? 0,
        published: data['status'] == 'active',
        description: data['description'] as String? ?? '',
      );
    }).toList();
  }

  @override
  Future<void> saveProduct(Product product) async =>
      throw const RepositoryException(
        'Chức năng quản lý sản phẩm chưa được kết nối.',
      );
}
