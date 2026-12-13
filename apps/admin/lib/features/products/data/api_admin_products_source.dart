import 'package:flutter/foundation.dart';

import '../../../data/admin_api.dart';
import 'admin_products_source.dart';

class AdminProductImage {
  const AdminProductImage({
    required this.id,
    required this.url,
    required this.primary,
    required this.order,
  });
  final String id, url;
  final bool primary;
  final int order;
}

class AdminProductVariant {
  const AdminProductVariant({
    required this.id,
    required this.name,
    required this.sku,
    required this.price,
    required this.stock,
    this.sellable = true,
    this.imageId,
    this.color,
    this.size,
    this.oldPrice,
  });

  final String id, name, sku;
  final int price, stock;
  final int? oldPrice;
  final bool sellable;
  final String? color, size, imageId;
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
  List<AdminProduct>? _snapshot;
  String? _snapshotToken;
  int _snapshotRevision = -1;

  @override
  int get revision => _revision;

  Future<List<AdminProductImage>> loadImages(String productId) async {
    final rows = await api.request(
      '/admin/manage/products/${Uri.encodeComponent(productId)}/images',
    ) as List;
    return [
      for (final row in rows)
        AdminProductImage(
          id: row['id'] as String,
          url: row['url'] as String,
          primary: row['is_primary'] == true,
          order: (row['sort_order'] as num?)?.toInt() ?? 0,
        ),
    ];
  }

  Future<void> addImage(
    String productId,
    String url, {
    required bool primary,
    required int order,
  }) => _write(
    revision,
    () => api.request(
      '/admin/manage/images',
      method: 'POST',
      body: {
        'product_id': productId,
        'url': url,
        'is_primary': primary,
        'sort_order': order,
      },
    ),
  );

  Future<void> setPrimaryImage(AdminProductImage image) => _write(
    revision,
    () => api.request(
      '/admin/manage/images/${Uri.encodeComponent(image.id)}',
      method: 'PATCH',
      body: {'is_primary': true},
    ),
  );

  Future<void> deleteImage(AdminProductImage image) => _write(
    revision,
    () => api.request(
      '/admin/manage/images/${Uri.encodeComponent(image.id)}',
      method: 'DELETE',
    ),
  );

  Future<List<ProductCategory>> loadCategories() async {
    final rows = await api.all('categories');
    return _categories = List.unmodifiable([
      for (final row in rows)
        ProductCategory(
          row['id'] as String,
          row['name'] as String,
          icon: row['icon'] as String? ?? 'default',
        ),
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
          oldPrice: (row['old_price'] as num?)?.toInt(),
          sellable: row['is_sellable'] != false,
          imageId: row['image_id'] as String?,
          color: row['color'] as String?,
          size: row['size'] as String?,
        ),
    ];
  }

  Future<void> saveCategory(
    String name, {
    ProductCategory? original,
    String? icon,
  }) => _write(
    revision,
    () => api.request(
      original == null
          ? '/admin/manage/categories'
          : '/admin/manage/categories/${Uri.encodeComponent(original.id)}',
      method: original == null ? 'POST' : 'PATCH',
      body: {'name': name, 'icon': ?icon},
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

  Future<void> createVariants(String id, List<Map<String, dynamic>> rows) =>
      _write(
        revision,
        () => api.request(
          '/admin/manage/products/$id/variants',
          method: 'POST',
          body: {'rows': rows},
        ),
      );

  Future<void> saveLabels(String id, String first, String second) => _write(
    revision,
    () => api.request(
      '/admin/manage/products/$id/labels',
      method: 'PATCH',
      body: {'option_label_1': first, 'option_label_2': second},
    ),
  );

  Future<void> saveVariant(
    String productId, {
    required String name,
    required String sku,
    required int price,
    required int stock,
    int? oldPrice,
    String? color,
    String? size,
    String? imageId,
    bool sellable = true,
    AdminProductVariant? original,
  }) {
    final body = {
      if (original == null) ...{
        'product_id': productId,
        'name': name,
        if (sku.trim().isNotEmpty) 'sku': sku.trim(),
      },
      if (original == null || original.price != price) 'price': price,
      if (original?.oldPrice != oldPrice) 'old_price': oldPrice,
      if (original == null || original.stock != stock) ...{
        'stock': stock,
        if (original != null) 'expected_stock': original.stock,
      },
      if (original?.imageId != imageId) 'image_id': imageId,
      if ((original?.sellable ?? true) != sellable) 'is_sellable': sellable,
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
    final token = api.token;
    final loadedRevision = revision;
    final rows = await api.all('products');
    await loadCategories();
    final products = List<AdminProduct>.unmodifiable(rows.map(_product));
    if (!_disposed && token == api.token && loadedRevision == revision) {
      _snapshot = products;
      _snapshotToken = token;
      _snapshotRevision = loadedRevision;
    }
    return filterAdminProducts(products, query);
  }

  /// The API already loads the complete catalog. A page change can reuse that
  /// snapshot without downloading it again; normal fetches still refresh it.
  AdminProductsResult? pageFromSnapshot(AdminProductsQuery query) {
    final products = _snapshot;
    if (_disposed ||
        _writing ||
        products == null ||
        _snapshotToken != api.token ||
        _snapshotRevision != revision) {
      return null;
    }
    return filterAdminProducts(products, query);
  }

  AdminProduct _product(dynamic row) {
    final variants = (row['product_variants'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final standard = variants
        .where((v) => v['name'] == 'Tiêu chuẩn')
        .firstOrNull;
    final sample = standard ?? variants.firstOrNull;
    final availableStock = variants
        .where((v) => v['is_sellable'] != false && (v['stock'] as num) > 0)
        .fold<int>(0, (sum, v) => sum + (v['stock'] as num).toInt());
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
    final images =
        (row['product_images'] as List? ?? const [])
            .cast<Map<String, dynamic>>()
            .toList()
          ..sort((a, b) {
            final order = ((a['sort_order'] as num?) ?? 0).compareTo(
              (b['sort_order'] as num?) ?? 0,
            );
            return order != 0
                ? order
                : '${a['id'] ?? ''}'.compareTo('${b['id'] ?? ''}');
          });
    final prices =
        variants
            .where((v) => v['is_sellable'] != false && (v['stock'] as num) > 0)
            .map((v) => (v['price'] as num?)?.toInt())
            .whereType<int>()
            .toList()
          ..sort();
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
      price: prices.isEmpty ? (row['price'] as num).toInt() : prices.first,
      maximumPrice: prices.isEmpty ? null : prices.last,
      oldPrice: variants
          .where(
            (v) =>
                v['is_sellable'] != false &&
                (v['stock'] as num) > 0 &&
                v['price'] == prices.firstOrNull,
          )
          .map((v) => (v['old_price'] as num?)?.toInt())
          .toSet()
          .singleOrNull,
      firstLabel: row['option_label_1'] as String? ?? 'Màu sắc',
      secondLabel: row['option_label_2'] as String? ?? 'Kích thước',
      availableStock: availableStock,
      variantCount: variants.length,
      variantSkus: List.unmodifiable(
        variants.map((v) => v['sku'] as String? ?? ''),
      ),
      stock: stock,
      category: category,
      visible: row['status'] == 'active',
      canChangeVisibility:
          row['status'] == 'active' || row['status'] == 'hidden',
      stockTone: productStockTone(availableStock),
      description: row['description'] as String? ?? '',
      detail: row['detail'] as String? ?? '',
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
      if (creating || original?.description != product.description)
        'description': product.description,
      if (creating || original?.detail != product.detail)
        'detail': product.detail,
      if (creating || original?.category != product.category)
        'category_id': product.category.id,
      if (creating || original?.price != product.price) 'price': product.price,
      if (original?.oldPrice != product.oldPrice) 'old_price': product.oldPrice,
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

  Future<void> importWorkbook(
    Map<String, dynamic> data,
    int expectedRevision,
  ) => _write(
    expectedRevision,
    () => api.request('/admin/manage/excel/import', method: 'POST', body: data),
  );

  Future<void> _write(
    int expectedRevision,
    Future<dynamic> Function() request,
  ) async {
    if (_disposed || _writing || revision != expectedRevision) {
      throw StateError('Dữ liệu sản phẩm đã thay đổi. Vui lòng tải lại.');
    }
    _writing = true;
    _snapshot = null;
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
    _snapshot = null;
    super.dispose();
  }
}
