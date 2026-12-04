import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../data/admin_api.dart';
import '../../products/data/admin_products_source.dart';
import 'dashboard_source.dart';

typedef LowStockVariant = ({
  String product,
  String variant,
  String? sku,
  int stock,
});

class ApiDashboardSource implements DashboardSource {
  ApiDashboardSource(this.api, this.products);
  final AdminApi api;
  final AdminProductsSource products;

  Future<List<LowStockVariant>> loadLowStock() async {
    final rows = await api.request('/admin/dashboard/low-stock') as List;
    return [
      for (final row in rows)
        (
          product:
              row['products']?['name'] as String? ?? 'Sản phẩm không xác định',
          variant: row['name'] as String? ?? 'Tiêu chuẩn',
          sku: row['sku'] as String?,
          stock: (row['stock'] as num).toInt(),
        ),
    ];
  }

  Future<List<({String date, num revenue})>> loadRevenue(
    DateTime from,
    DateTime to,
  ) async {
    String day(DateTime date) => date.toIso8601String().split('T').first;
    final rows = await api.request(
      '/admin/dashboard/revenue?from=${day(from)}&to=${day(to)}',
    ) as List<dynamic>;
    return [
      for (final row in rows)
        (date: row['date'] as String, revenue: row['revenue'] as num),
    ];
  }

  @override
  Future<DashboardSnapshot> load() async {
    final stats = await api.request('/admin/dashboard');
    return DashboardSnapshot(
      salesLabel: money(stats['totalRevenue'] as num),
      newOrders: (stats['activeOrders'] as num).toInt(),
      newCustomers: (stats['totalCustomers'] as num).toInt(),
      lowStock: (stats['lowStock'] as num).toInt(),
    );
  }

  Future<List<DashboardProductPreview>> loadProducts() async {
    final catalog = await products.fetch(
      const AdminProductsQuery(visibility: ProductVisibility.visible),
    );
    return [
      for (final product in catalog.items.take(4))
        DashboardProductPreview(
          product.name,
          money(product.price),
          product.stock,
          product.stock > 0 ? 'Còn hàng' : 'Hết hàng',
          null,
          imageUrl: product.imageUrl,
        ),
    ];
  }
}
