import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_admin/features/customers/data/admin_customers_source.dart';
import 'package:lenlab_admin/features/customers/data/api_admin_customers_source.dart';
import 'package:lenlab_admin/features/dashboard/data/api_dashboard_source.dart';
import 'package:lenlab_admin/features/dashboard/presentation/dashboard_content.dart';
import 'package:lenlab_admin/features/dashboard/presentation/widgets/dashboard_revenue.dart';
import 'package:lenlab_admin/features/products/data/admin_products_source.dart';
import 'package:lenlab_admin/features/reviews/data/admin_reviews_source.dart';
import 'package:lenlab_admin/features/reviews/data/api_admin_reviews_source.dart';
import 'package:lenlab_admin/data/admin_api.dart';

AdminApi _api(
  Object? Function(String) respond, {
  void Function(Uri)? onRequest,
}) {
  final api = AdminApi(
    baseUrl: 'https://example.test/api',
    client: MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.headers['authorization'], 'Bearer test');
      onRequest?.call(request.url);
      return http.Response.bytes(
        utf8.encode(jsonEncode(respond(request.url.path))),
        200,
      );
    }),
  )..setSession('test', 'staff', 'Admin');
  addTearDown(api.dispose);
  return api;
}

class _Products implements AdminProductsSource {
  bool failNext = false;

  @override
  Future<AdminProductsResult> fetch(AdminProductsQuery query) async {
    expect(query.visibility, ProductVisibility.visible);
    if (failNext) {
      failNext = false;
      throw StateError('Catalog offline');
    }
    return AdminProductsResult(items: const [], total: 0, page: 1);
  }
}

void main() {
  testWidgets('30-day revenue fits its final date and revenue bar on screen', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _api(
      (path) => [
        for (var index = 0; index < 30; index++)
          {
            'date': DateTime.utc(
              2026,
              11,
              4 + index,
            ).toIso8601String().split('T').first,
            'revenue': index == 29 ? 350000 : 0,
          },
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardRevenue(source: ApiDashboardSource(api, _Products())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('30 ngày'));
    await tester.pumpAndSettle();
    final firstLabel = find.text('04/11');
    final lastLabel = find.text('03/12');
    final lastBar = find.byTooltip(RegExp(r'^03/12/2026 · '));
    expect(firstLabel, findsOneWidget);
    expect(tester.getRect(lastLabel).right, lessThanOrEqualTo(390));
    expect(tester.getRect(lastBar).right, lessThanOrEqualTo(390));
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('low stock card opens the inventory list and can retry', (
    tester,
  ) async {
    var reads = 0;
    final api = _api((path) {
      if (path == '/api/admin/dashboard/low-stock') {
        if (++reads == 1) throw StateError('offline');
        return [
          {
            'name': 'Size M',
            'sku': 'LEN-M',
            'stock': 4,
            'products': {'name': 'Áo len'},
          },
          {
            'name': 'Size L',
            'stock': 0,
            'products': {'name': 'Mũ len'},
          },
        ];
      }
      if (path.endsWith('/revenue') || path.endsWith('/orders/recent'))
        return [];
      return {
        'totalRevenue': 0,
        'activeOrders': 0,
        'totalCustomers': 0,
        'lowStock': 2,
      };
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DashboardContent(
              source: ApiDashboardSource(api, _Products()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(reads, 0);
    final label = find.text('Biến thể tồn dưới 5');
    await tester.ensureVisible(label);
    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(find.text('Không tải được danh sách tồn kho thấp.'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Áo len'), findsOneWidget);
    expect(find.text('Size M · SKU LEN-M'), findsOneWidget);
    expect(find.text('Còn 4'), findsOneWidget);
    expect(find.text('Hết hàng'), findsOneWidget);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(reads, 2);
  });
  testWidgets('recent order opens its existing detail route by order code', (
    tester,
  ) async {
    final api = _api((path) {
      if (path.endsWith('/orders/recent')) {
        return [
          {
            'order_code': 'WOOL-NEW',
            'recipient_name': 'Khách mẫu',
            'total_amount': 125000,
            'payment_method': 'cod',
            'payment_status': 'pending',
            'status': 'pending',
          },
        ];
      }
      if (path.endsWith('/revenue')) return [];
      return {
        'totalRevenue': 0,
        'activeOrders': 1,
        'totalCustomers': 1,
        'lowStock': 0,
      };
    });
    String? route;
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (settings) {
          route = settings.name;
          return MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Chi tiết đơn hàng')),
          );
        },
        home: Scaffold(
          body: SingleChildScrollView(
            child: DashboardContent(
              source: ApiDashboardSource(api, _Products()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final order = find.text('#WOOL-NEW · Khách mẫu');
    await tester.ensureVisible(order);
    await tester.tap(order);
    await tester.pumpAndSettle();
    expect(route, '/orders/detail?id=WOOL-NEW');
    expect(find.text('Chi tiết đơn hàng'), findsOneWidget);
  });
  testWidgets(
    'catalog failure preserves overview metrics and retries only products',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var statsReads = 0;
      final api = _api((path) {
        if (path.endsWith('/orders/recent')) return [];
        if (path.endsWith('/revenue')) {
          return [
            {'date': '2026-12-03', 'revenue': 0},
          ];
        }
        expect(path, '/api/admin/dashboard');
        statsReads++;
        return {
          'totalRevenue': 120000,
          'activeOrders': 3,
          'totalCustomers': 2,
          'lowStock': 1,
        };
      });
      final products = _Products()..failNext = true;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DashboardContent(
                source: ApiDashboardSource(api, products),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tổng doanh thu'), findsOneWidget);
      expect(find.text('Đơn đang chờ hoặc đang thực hiện'), findsOneWidget);
      expect(find.text('Tổng khách hàng'), findsOneWidget);
      expect(find.text('Biến thể tồn dưới 5'), findsOneWidget);
      expect(find.text('Doanh thu trong kỳ'), findsOneWidget);
      expect(find.text('Không tải được sản phẩm đang bán.'), findsOneWidget);
      final retry = find.text('Thử lại sản phẩm');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(statsReads, 1);
      expect(find.text('Chưa có dữ liệu sản phẩm đang bán'), findsOneWidget);
    },
  );
  testWidgets('refresh reloads revenue for the currently selected period', (
    tester,
  ) async {
    final revenueRequests = <Uri>[];
    final api = _api(
      (path) => path.endsWith('/orders/recent')
          ? []
          : path.endsWith('/revenue')
          ? [
              {'date': '2026-12-03', 'revenue': 0},
            ]
          : {
              'totalRevenue': 0,
              'activeOrders': 0,
              'totalCustomers': 0,
              'lowStock': 0,
            },
      onRequest: (uri) {
        if (uri.path.endsWith('/revenue')) revenueRequests.add(uri);
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DashboardContent(
              source: ApiDashboardSource(api, _Products()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('30 ngày'));
    await tester.tap(find.text('30 ngày'));
    await tester.pumpAndSettle();
    final selected = revenueRequests.last;
    expect(selected, isNot(revenueRequests.first));
    await tester.ensureVisible(find.text('Tải lại'));
    await tester.tap(find.text('Tải lại'));
    await tester.pumpAndSettle();
    expect(revenueRequests, hasLength(3));
    expect(revenueRequests.last, selected);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '30 ngày'))
          .selected,
      isTrue,
    );
  });
  testWidgets(
    'dashboard opens a bounded date dialog and dismisses without filtering',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var requests = 0;
      final api = _api((path) {
        expect(path, '/api/admin/dashboard/revenue');
        requests++;
        return [
          {'date': '2026-12-03', 'revenue': 0},
        ];
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DashboardRevenue(
              source: ApiDashboardSource(api, _Products()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chọn thời gian'));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      final surface = find
          .descendant(of: dialog, matching: find.byType(Material))
          .first;
      expect(tester.getSize(surface).width, lessThan(600));
      await tester.tap(find.text('Theo tháng'));
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate((widget) => widget is FormField<int>),
        findsNWidgets(2),
      );
      await tester.tapAt(const Offset(30, 30));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(requests, 1);
      await tester.tap(find.text('Chọn thời gian'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Theo năm'));
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate((widget) => widget is FormField<int>),
        findsOneWidget,
      );
      await tester.tap(find.text('Áp dụng'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(requests, 2);
    },
  );
  test('customer adapter filters backend users and loads the selected order history', () async {
    final customer = {
      'id': 'c1',
      'full_name': 'Customer One',
      'role': 'customer',
      'status': 'inactive',
      'email': 'customer@example.test',
      'order_count': 1,
    };
    final api = _api(
      (path) => switch (path) {
        '/api/admin/users' => {
          'page': 1,
          'total': 1,
          'data': [customer],
        },
        '/api/admin/users/c1' => customer,
        '/api/admin/users/missing' => null,
        '/api/admin/users/c1/orders' => [
          {
            'order_code': 'WOOL-test',
            'status': 'delivered',
            'payment_method': 'cod',
            'total_amount': 210000,
          },
          {
            'order_code': 'WOOL-paid',
            'status': 'processing',
            'payment_method': 'bank_transfer',
            'payment_status': 'confirmed',
            'total_amount': 40000,
          },
          {
            'order_code': 'WOOL-unpaid',
            'status': 'pending',
            'total_amount': 50000,
          },
          {
            'order_code': 'WOOL-cancelled',
            'status': 'cancelled',
            'payment_status': 'confirmed',
            'total_amount': 100000,
          },
        ],
        '/api/admin/erp/customers/c1' => {
          'id': 'c1',
          'addresses': [
            {'address_detail': 'Địa chỉ phụ', 'is_default': false},
            {
              'address_detail': '12 Đường Mẫu',
              'ward': 'Phường Mẫu',
              'district': '',
              'province': 'Tỉnh Mẫu',
              'is_default': true,
            },
          ],
        },
        _ => throw StateError(path),
      },
      onRequest: (uri) {
        if (uri.path == '/api/admin/users') {
          expect(uri.queryParameters, {
            'page': '1',
            'q': 'customer',
            'role': 'customer',
            'status': 'inactive',
          });
        }
      },
    );
    final source = ApiAdminCustomersSource(api);
    final list = await source.fetch(
      const AdminCustomersQuery(
        search: 'customer',
        role: AdminCustomerRole.customer,
        status: AdminCustomerStatus.blocked,
      ),
    );
    expect(list.items.single.orderCount, 1);
    expect(list.items.single.initials, 'CO');
    final detail = (await source.detail('c1'))!;
    expect(detail.orders!.first.code, 'WOOL-test');
    expect(detail.orders!.first.total, 210000);
    expect(detail.totalSpent, 250000);
    expect(detail.defaultAddress, '12 Đường Mẫu, Phường Mẫu, Tỉnh Mẫu');
    expect(await source.detail('missing'), isNull);
  });

  test('reviews preserve visibility, safe URLs and image filtering', () async {
    final api = _api((path) {
      expect(path, '/api/admin/manage/reviews');
      return {
        'total': 2,
        'data': [
          {'id': 'r1', 'rating': 5, 'is_visible': false, 'comment': 'Hidden'},
          {
            'id': 'r2',
            'rating': 4,
            'is_visible': true,
            'comment': 'Real',
            'users': {'full_name': 'Customer One'},
            'products': {'name': 'Test product'},
            'photos': ['https://example.test/photo.jpg'],
            'images': ['https://example.test/photo.jpg', 'file:///private.png'],
          },
        ],
      };
    });
    final source = ApiAdminReviewsSource(api);
    final hidden = await source.fetch(
      const AdminReviewsQuery(filter: AdminReviewFilter.hidden),
    );
    expect(hidden.items.single.status, AdminReviewStatus.hidden);
    expect(hidden.pendingCount, 0);
    final pictures = await source.fetch(
      const AdminReviewsQuery(filter: AdminReviewFilter.withImages),
    );
    expect(pictures.items.single.customerName, 'Customer One');
    expect(pictures.items.single.productName, 'Test product');
    expect(pictures.items.single.photos, ['https://example.test/photo.jpg']);
  });

  test('dashboard keeps backend zero values and generates no trend', () async {
    final api = _api((path) {
      expect(path, '/api/admin/dashboard');
      return {
        'totalRevenue': 0,
        'activeOrders': 3,
        'totalCustomers': 2,
        'lowStock': 1,
      };
    });
    final dashboard = await ApiDashboardSource(api, _Products()).load();
    expect(dashboard.salesLabel, contains('0'));
    expect(dashboard.newOrders, 3);
    expect(dashboard.newCustomers, 2);
    expect(dashboard.lowStock, 1);
    expect(dashboard.salesChange, isNull);
    expect(dashboard.products, isEmpty);
  });
}
