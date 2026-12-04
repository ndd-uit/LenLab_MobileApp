import 'package:flutter/foundation.dart';

import '../../../data/admin_api.dart';
import 'admin_products_source.dart';

class AdminProductVariant {
  const AdminProductVariant({
    required this.id,
    required this.name,
    required this.sku,
    required this.price,
    required this.stock,
    this.color,
    this.size,
  });

  final String id, name, sku;
  final int price, stock;
  final String? color, size;
}

class ApiAdminProductsSource extends ChangeNotifier
    implements AdminProductsSource, AdminProductsCommands {
  ApiAdminProductsSource(this.api);
  final AdminApi api;
  List<ProductCategory> _categories = const [];
  List<ProductCategory> get categories => _categories;
  int _revision = 0;
  bool _disposed = false;
  bool _writing = false;

  @override
  int get revision => _revision;

  Future<List<ProductCategory>> loadCategories() async {
    final rows = await api.all('categories');
    return _categories = List.unmodifiable([
      for (final row in rows)
        ProductCategory(row['id'] as String, row['name'] as String),
    ]);
  }

  Future<List<AdminProductVariant>> loadVariants(String productId) async {
    final rows = await api.request(
      '/admin/manage/products/${Uri.encodeComponent(productId)}/variants',
    ) as List;
    return [
      for (final row in rows)
        AdminProductVariant(
          id: row['id'] as String,
          name: row['name'] as String? ?? '',
          sku: row['sku'] as String? ?? '',
          price: (row['price'] as num).toInt(),
          stock: (row['stock'] as num).toInt(),
          color: row['color'] as String?,
          size: row['size'] as String?,
        ),
    ];
  }

  Future<void> saveCategory(String name, {ProductCategory? original}) => _write(
    revision,
    () => api.request(
      original == null
          ? '/admin/manage/categories'
          : '/admin/manage/categories/${Uri.encodeComponent(original.id)}',
      method: original == null ? 'POST' : 'PATCH',
      body: {'name': name},
    ),
  );

  Future<void> deleteCategory(
    ProductCategory category, {
    required int expectedRevision,
  }) => _write(
    expectedRevision,
    () => api.request(
      '/admin/manage/categories/${Uri.encodeComponent(category.id)}',
      method: 'DELETE',
    ),
  );

  Future<void> deleteVariant(
    AdminProductVariant variant, {
    required int expectedRevision,
  }) => _write(
    expectedRevision,
    () => api.request(
      '/admin/manage/variants/${Uri.encodeComponent(variant.id)}',
      method: 'DELETE',
    ),
  );

  Future<void> saveVariant(
    String productId, {
    required String name,
    required String sku,
    required int price,
    required int stock,
    String? color,
    String? size,
    AdminProductVariant? original,
  }) {
    final body = {
      if (original == null) ...{
        'product_id': productId,
        'name': name,
        if (sku.trim().isNotEmpty) 'sku': sku.trim(),
      },
      if (original == null || original.price != price) 'price': price,
      if (original == null || original.stock != stock) ...{
        'stock': stock,
        if (original != null) 'expected_stock': original.stock,
      },
      if (original == null || original.color != color) 'color': color,
      if (original == null || original.size != size) 'size': size,
    };
    if (body.isEmpty) return Future.value();
    return _write(
      revision,
      () => api.request(
        original == null
            ? '/admin/manage/variants'
            : '/admin/manage/variants/${Uri.encodeComponent(original.id)}',
        method: original == null ? 'POST' : 'PATCH',
        body: body,
      ),
    );
  }

  @override
  Future<AdminProductsResult> fetch(AdminProductsQuery query) async {
    final rows = await api.all('products');
    await loadCategories();
    return filterAdminProducts(rows.map(_product), query);
  }

  AdminProduct _product(dynamic row) {
    final variants = (row['product_variants'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final standard = variants
        .where((v) => v['name'] == 'Tiêu chuẩn')
        .firstOrNull;
    final sample = standard ?? variants.firstOrNull;
    final stock = variants.length == 1 && standard != null
        ? (standard['stock'] as num).toInt()
        : variants.fold<int>(
            0,
            (sum, item) => sum + (item['stock'] as num).toInt(),
          );
    final categoryId = row['category_id'] as String?;
    final category =
        _categories.where((c) => c.id == categoryId).firstOrNull ??
        ProductCategory(
          categoryId ?? '',
          row['categories']?['name'] as String? ?? 'Chưa có danh mục',
        );
    final images = (row['product_images'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final image =
        images.where((v) => v['is_primary'] == true).firstOrNull ??
        images.firstOrNull;
    return AdminProduct(
      id: row['id'] as String,
      sku: sample?['sku'] as String? ?? '',
      name: row['name'] as String,
      variant: variants.length > 1
          ? '${variants.length} biến thể'
          : sample?['name'] as String? ?? '',
      price: (row['price'] as num).toInt(),
      stock: stock,
      category: category,
      visible: row['status'] == 'active',
      canChangeVisibility:
          row['status'] == 'active' || row['status'] == 'hidden',
      stockTone: stock == 0
          ? ProductStockTone.empty
          : ProductStockTone.available,
      thumbnail: ProductThumbnail.pending,
      imageUrl: image?['url'] as String?,
      canEditStock: variants.length == 1 && standard != null,
    );
  }

  @override
  Future<void> save(
    AdminProduct product, {
    String? originalSku,
    AdminProduct? original,
    required int expectedRevision,
  }) {
    final creating = product.id == null;
    final body = {
      if (creating || original?.name != product.name) 'name': product.name,
      if (creating || original?.category != product.category)
        'category_id': product.category.id,
      if (creating || original?.price != product.price) 'price': product.price,
      if (creating && product.sku.trim().isNotEmpty) 'sku': product.sku.trim(),
      if (product.canEditStock &&
          (creating || original?.stock != product.stock))
        'stock': product.stock,
      if (product.coverChanged) 'cover_url': product.imageUrl,
      if (creating || original?.visible != product.visible)
        'status': product.visible ? 'active' : 'hidden',
    };
    if (body.isEmpty) return Future.value();
    return _write(
      expectedRevision,
      () => api.request(
        creating
            ? '/admin/manage/products'
            : '/admin/manage/products/${product.id}',
        method: creating ? 'POST' : 'PATCH',
        body: body,
      ),
    );
  }

  @override
  Future<void> delete(String id, {required int expectedRevision}) => _write(
    expectedRevision,
    () => api.request('/admin/manage/products/$id', method: 'DELETE'),
  );

  Future<void> setProductsVisibility(
    Set<String> ids, {
    required bool visible,
    required int expectedRevision,
  }) => _write(
    expectedRevision,
    () => api.request(
      visible ? '/admin/manage/products/show' : '/admin/manage/products/hide',
      method: 'POST',
      body: {'ids': ids.toList(growable: false)},
    ),
  );

  Future<void> _write(
    int expectedRevision,
    Future<dynamic> Function() request,
  ) async {
    if (_disposed || _writing || revision != expectedRevision) {
      throw StateError('Dữ liệu sản phẩm đã thay đổi. Vui lòng tải lại.');
    }
    _writing = true;
    try {
      await request();
      if (!_disposed) {
        _revision++;
        notifyListeners();
      }
    } finally {
      _writing = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
