import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../shared/admin_pagination.dart';

class ProductCategory {
  const ProductCategory(this.id, this.label, {this.icon = 'default'});
  static const toys = ProductCategory('toys', 'Thú bông len');
  static const fashion = ProductCategory('fashion', 'Thời trang & Phụ kiện');
  static const values = [toys, fashion];
  final String id, label;
  final String icon;

  @override
  bool operator ==(Object other) => other is ProductCategory && id == other.id;
  @override
  int get hashCode => id.hashCode;
}

enum ProductVisibility { all, visible, hidden }

enum ProductStockTone { available, warning, empty }

ProductStockTone productStockTone(int stock) => stock <= 0
    ? ProductStockTone.empty
    : stock < 5
    ? ProductStockTone.warning
    : ProductStockTone.available;

enum ProductThumbnail { image, camera, pending }

class AdminProduct {
  const AdminProduct({
    required this.sku,
    required this.name,
    required this.variant,
    required this.price,
    required this.stock,
    required this.category,
    required this.visible,
    required this.stockTone,
    required this.thumbnail,
    this.id,
    this.imageUrl,
    this.canEditStock = true,
    this.coverChanged = false,
    this.canChangeVisibility = true,
    this.maximumPrice,
    this.oldPrice,
    this.firstLabel = 'Màu sắc',
    this.secondLabel = 'Kích thước',
    this.availableStock,
    this.variantCount = 1,
    this.variantSkus = const [],
    this.description = '',
    this.detail = '',
  });
  final String sku, name, variant;
  final String description, detail;
  final int price, stock;
  final int? maximumPrice, oldPrice;
  final String firstLabel, secondLabel;
  final int? availableStock;
  final int variantCount;
  final List<String> variantSkus;
  final ProductCategory category;
  final bool visible, canChangeVisibility;
  // Live stock uses the same threshold of five as the dashboard.
  final ProductStockTone stockTone;
  final ProductThumbnail thumbnail;
  final String? id, imageUrl;
  final bool canEditStock, coverChanged;
  String get key => id ?? sku;
}

class AdminProductsQuery {
  const AdminProductsQuery({
    this.search = '',
    this.category,
    this.visibility = ProductVisibility.all,
    this.page = 1,
  });
  static const pageSize = adminPageSize;
  final String search;
  final ProductCategory? category;
  final ProductVisibility visibility;
  final int page;
}

class AdminProductsResult {
  AdminProductsResult({
    required List<AdminProduct> items,
    required this.total,
    required this.page,
  }) : items = List.unmodifiable(items);
  final List<AdminProduct> items;
  final int total, page;
  int get pages => (total / AdminProductsQuery.pageSize).ceil();
  int get start =>
      total == 0 ? 0 : (page - 1) * AdminProductsQuery.pageSize + 1;
  int get end => total == 0 ? 0 : start + items.length - 1;
}

abstract interface class AdminProductsSource {
  Future<AdminProductsResult> fetch(AdminProductsQuery query);
}

abstract interface class AdminProductsCommands {
  int get revision;
  FutureOr<void> save(
    AdminProduct product, {
    String? originalSku,
    AdminProduct? original,
    required int expectedRevision,
  });
  FutureOr<void> delete(String key, {required int expectedRevision});
}

class MockAdminProductsSource extends ChangeNotifier
    implements AdminProductsSource, AdminProductsCommands {
  MockAdminProductsSource({
    this.latency = const Duration(milliseconds: 300),
    List<AdminProduct>? products,
  }) : _seed = List.unmodifiable(products ?? adminProductFixtures),
       _products = List.of(products ?? adminProductFixtures);
  final Duration latency;
  final List<AdminProduct> _seed, _products;
  List<AdminProduct> get products => List.unmodifiable(_products);
  @override
  int get revision => _revision;
  int _revision = 0;
  void reset() {
    _products
      ..clear()
      ..addAll(_seed);
    _revision++;
    notifyListeners();
  }

  void _check(int expected) {
    if (expected != revision) {
      throw StateError('Dữ liệu sản phẩm đã thay đổi. Vui lòng mở lại form.');
    }
    if (failNext) {
      failNext = false;
      throw StateError('Không thể lưu sản phẩm. Vui lòng thử lại.');
    }
  }

  @override
  void save(
    AdminProduct p, {
    String? originalSku,
    AdminProduct? original,
    required int expectedRevision,
  }) {
    _check(expectedRevision);
    if (p.sku != p.sku.trim() ||
        p.name != p.name.trim() ||
        p.sku.trim().isEmpty ||
        p.name.trim().isEmpty ||
        p.price <= 0 ||
        p.stock < 0) {
      throw ArgumentError(
        'SKU/tên bắt buộc; giá phải dương, tồn kho không âm.',
      );
    }
    if (_products.any(
      (v) => v.sku.toUpperCase() == p.sku.toUpperCase() && v.sku != originalSku,
    )) {
      throw ArgumentError('SKU đã tồn tại.');
    }
    if (originalSku == null) {
      _products.insert(0, p);
    } else {
      final index = _products.indexWhere((v) => v.sku == originalSku);
      if (index < 0 || p.sku != originalSku) {
        throw StateError('Không tìm thấy SKU cần sửa.');
      }
      _products[index] = p;
    }
    _revision++;
    notifyListeners();
  }

  @override
  void delete(String sku, {required int expectedRevision}) {
    _check(expectedRevision);
    if (!_products.any((v) => v.sku == sku)) {
      throw StateError('Không tìm thấy sản phẩm.');
    }
    _products.removeWhere((v) => v.sku == sku);
    _revision++;
    notifyListeners();
  }

  bool failNext = false;

  @override
  Future<AdminProductsResult> fetch(AdminProductsQuery query) async {
    await Future<void>.delayed(latency);
    if (failNext) {
      failNext = false;
      throw StateError('Mock products unavailable');
    }
    return filterAdminProducts(products, query);
  }
}

AdminProductsResult filterAdminProducts(
  Iterable<AdminProduct> products,
  AdminProductsQuery query,
) {
  final search = query.search.trim().toLowerCase();
  final matching = products
      .where(
        (p) =>
            (search.isEmpty ||
                p.name.toLowerCase().contains(search) ||
                p.sku.toLowerCase().contains(search) ||
                p.variantSkus.any(
                  (sku) => sku.toLowerCase().contains(search),
                )) &&
            (query.category == null || p.category == query.category) &&
            (query.visibility == ProductVisibility.all ||
                p.visible == (query.visibility == ProductVisibility.visible)),
      )
      .toList();
  final pages = (matching.length / AdminProductsQuery.pageSize).ceil();
  final page = pages == 0 ? 1 : query.page.clamp(1, pages);
  return AdminProductsResult(
    items: matching
        .skip((page - 1) * AdminProductsQuery.pageSize)
        .take(AdminProductsQuery.pageSize)
        .toList(),
    total: matching.length,
    page: page,
  );
}

final adminProductFixtures = List<AdminProduct>.unmodifiable([
  const AdminProduct(
    sku: 'MK-MEO-001',
    name: 'Móc khóa mèo đội mũ cá',
    variant: 'Màu: Xám • Size: M',
    price: 40000,
    stock: 45,
    category: ProductCategory.toys,
    visible: true,
    stockTone: ProductStockTone.available,
    thumbnail: ProductThumbnail.image,
  ),
  const AdminProduct(
    sku: 'TB-THO-002',
    name: 'Thỏ đội mũ',
    variant: 'Màu: Trắng • Size: L',
    price: 90000,
    stock: 5,
    category: ProductCategory.toys,
    visible: true,
    stockTone: ProductStockTone.warning,
    thumbnail: ProductThumbnail.pending,
  ),
  const AdminProduct(
    sku: 'MK-GAU-003',
    name: 'Móc khóa gấu',
    variant: 'Màu: Nâu • Size: M',
    price: 40000,
    stock: 0,
    category: ProductCategory.toys,
    visible: false,
    stockTone: ProductStockTone.empty,
    thumbnail: ProductThumbnail.camera,
  ),
  const AdminProduct(
    sku: 'MK-TDN-004',
    name: 'Móc khóa thỏ đội nón',
    variant: 'Màu: Hồng • Size: L',
    price: 45000,
    stock: 120,
    category: ProductCategory.toys,
    visible: true,
    stockTone: ProductStockTone.available,
    thumbnail: ProductThumbnail.pending,
  ),
  const AdminProduct(
    sku: 'TT-HOA-005',
    name: 'Túi thắt nơ',
    variant: 'Size: M',
    price: 120000,
    stock: 15,
    category: ProductCategory.fashion,
    visible: true,
    stockTone: ProductStockTone.available,
    thumbnail: ProductThumbnail.camera,
  ),
  // Additional fixtures exist only to exercise pagination; no real catalog is implied.
  for (var i = 6; i <= 12; i++)
    AdminProduct(
      sku: 'DEMO-${i.toString().padLeft(3, '0')}',
      name: 'Sản phẩm minh họa ${i.toString().padLeft(2, '0')}',
      variant: 'Dữ liệu mock',
      price: 50000 + i * 1000,
      stock: i,
      category: i.isEven ? ProductCategory.toys : ProductCategory.fashion,
      visible: i.isEven,
      stockTone: ProductStockTone.available,
      thumbnail: ProductThumbnail.pending,
    ),
]);
