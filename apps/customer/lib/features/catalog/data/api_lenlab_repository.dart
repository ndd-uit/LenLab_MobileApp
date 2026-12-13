import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:lenlab_shared/lenlab_shared.dart';

class ApiLenlabRepository implements LenlabRepository {
  Future<List<dynamic>> categories() async {
    final result = await _get('/products/categories');
    if (result is! List)
      throw const RepositoryException('Dữ liệu danh mục không hợp lệ.');
    return result;
  }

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
      final variants = ((data['product_variants'] as List?) ?? [])
          .where((v) => v['is_sellable'] != false)
          .toList();
      final images = List<dynamic>.from(
        (data['product_images'] as List?) ?? [],
      );
      images.sort((a, b) {
        final primary = (b['is_primary'] == true ? 1 : 0).compareTo(
          a['is_primary'] == true ? 1 : 0,
        );
        if (primary != 0) return primary;
        final order = ((a['sort_order'] as num?) ?? 0).compareTo(
          (b['sort_order'] as num?) ?? 0,
        );
        return order != 0
            ? order
            : '${a['id'] ?? ''}'.compareTo('${b['id'] ?? ''}');
      });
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
      final availablePrices =
          variants
              .where((v) => (v['stock'] as num) > 0)
              .map((v) => (v['price'] as num).round())
              .toList()
            ..sort();
      final allPrices =
          variants.map((v) => (v['price'] as num).round()).toList()..sort();
      return Product(
        id: data['id'] as String,
        name: data['name'] as String,
        type: data['type'] as String? ?? 'physical',
        firstLabel: data['option_label_1'] as String? ?? 'Màu sắc',
        secondLabel: data['option_label_2'] as String? ?? 'Kích thước',
        variants: variants
            .map(
              (v) => ProductVariant(
                id: v['id'] as String? ?? '',
                imageUrl: v['image_id'] == null
                    ? null
                    : images
                              .where((i) => i['id'] == v['image_id'])
                              .firstOrNull?['url']
                          as String?,
                name: v['name'] as String,
                price: (v['price'] as num).round(),
                oldPrice: (v['old_price'] as num?)?.round(),
                stock: (v['stock'] as num).toInt(),
                sku: v['sku'] as String? ?? '',
                color: v['color'] as String?,
                size: v['size'] as String?,
              ),
            )
            .toList(),
        images: images.map((i) => i['url'] as String).toList(),
        price:
            availablePrices.firstOrNull ??
            allPrices.firstOrNull ??
            (data['price'] as num).round(),
        image: image == null ? '' : (image['url'] as String? ?? ''),
        category: category is Map ? category['name'] as String? ?? '' : '',
        categoryIcon: category is Map
            ? category['icon'] as String? ?? 'default'
            : 'default',
        stock: stock,
        sku: standard.isEmpty ? '' : (standard.first['sku'] as String? ?? ''),
        detail: data['detail'] as String? ?? '',
        oldPrice:
            variants
                .where(
                  (v) =>
                      (v['stock'] as num) > 0 &&
                      (v['price'] as num).round() ==
                          (availablePrices.firstOrNull ??
                              allPrices.firstOrNull),
                )
                .map((v) => (v['old_price'] as num?)?.round())
                .toSet()
                .singleOrNull ??
            (variants.length == 1 &&
                    (data['old_price'] as num? ?? 0) >
                        (availablePrices.firstOrNull ??
                            allPrices.firstOrNull ??
                            0)
                ? (data['old_price'] as num).round()
                : null),
        catalogRating: (data['avg_rating'] as num?)?.toDouble(),
        soldCount: (data['delivered_count'] as num?)?.toInt() ?? 0,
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
