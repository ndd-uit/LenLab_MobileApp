import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:lenlab_shared/lenlab_shared.dart';

class ApiCart {
  ApiCart(this.store);
  final LenlabStore store;
  static const base = String.fromEnvironment(
    'LENLAB_API_URL',
    defaultValue: 'http://10.0.2.2:3000/api',
  );
  static final _instances = Expando<ApiCart>();
  static ApiCart of(LenlabStore store) => _instances[store] ??= ApiCart(store);
  Future<void> _pending = Future.value();
  bool _busy = false;

  Future<void> _run(String method, String path, [Map<String, Object>? body]) {
    if (_busy)
      return Future.error(
        const RepositoryException('Giỏ hàng đang cập nhật, vui lòng chờ.'),
      );
    final stamp = store.captureSession();
    final token = store.requireCustomer().accessToken;
    if (token == null || token.isEmpty)
      throw const RepositoryException('Vui lòng đăng nhập lại.');
    _busy = true;
    final result = _pending
        .catchError((_) {})
        .then((_) async {
          store.requireSession(stamp);
          try {
            final request = http.Request(method, Uri.parse('$base$path'));
            request.headers.addAll({
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            });
            if (body != null) request.body = jsonEncode(body);
            final response = await http.Response.fromStream(
              await request.send().timeout(const Duration(seconds: 15)),
            ).timeout(const Duration(seconds: 15));
            store.requireSession(stamp);
            final data = jsonDecode(utf8.decode(response.bodyBytes));
            if (response.statusCode < 200 || response.statusCode >= 300) {
              final message = data is Map && data['message'] is String
                  ? data['message'] as String
                  : 'Không thể cập nhật giỏ hàng.';
              throw RepositoryException(message);
            }
            if (data is! Map || data['lines'] is! List)
              throw const RepositoryException('Dữ liệu giỏ hàng không hợp lệ.');
            final products = await store.repository.products();
            store.requireSession(stamp);
            final byId = {for (final product in products) product.id: product};
            final lines = <CartLine>[];
            final ids = <String, String>{};
            for (final item in data['lines'] as List) {
              if (item is! Map ||
                  item['id'] is! String ||
                  item['productId'] is! String ||
                  item['quantity'] is! num ||
                  item['variant'] is! String) {
                throw const RepositoryException(
                  'Dữ liệu giỏ hàng không hợp lệ.',
                );
              }
              final raw = item['product'];
              final catalog = byId[item['productId']];
              final product =
                  catalog ??
                  Product(
                    id: item['productId'] as String,
                    name: raw is Map && raw['name'] is String
                        ? raw['name']
                        : 'Sản phẩm ngừng bán',
                    price: 0,
                    stock: 0,
                    image: '',
                    category: '',
                  );
              final selected = product.variants
                  .where(
                    (v) => item['variantId'] != null
                        ? v.id == item['variantId']
                        : v.name == item['variant'],
                  )
                  .firstOrNull;
              final copy = Product.snapshot(product, image: selected?.imageUrl)
                ..stock = selected?.stock ?? 0
                ..oldPrice = selected?.oldPrice;
              if (raw is Map && raw['price'] is num)
                copy.price = (raw['price'] as num).round();
              final line = CartLine(
                copy,
                available:
                    catalog != null &&
                    item['available'] != false &&
                    (product.variants.isEmpty ||
                        (selected?.stock ?? 0) >= (item['quantity'] as num)),
                quantity: (item['quantity'] as num).toInt(),
                variant: item['variant'] as String,
              );
              ids[line.key] = item['id'] as String;
              lines.add(line);
            }
            store.cart
              ..clear()
              ..addAll(lines);
            _ids = ids;
            store.changed();
          } on TimeoutException {
            throw const RepositoryException(
              'Kết nối quá thời gian. Hãy tải lại giỏ hàng để kiểm tra.',
            );
          } on http.ClientException {
            throw const RepositoryException('Không kết nối được backend.');
          } on FormatException {
            throw const RepositoryException('Dữ liệu giỏ hàng không hợp lệ.');
          }
        })
        .whenComplete(() => _busy = false);
    _pending = result;
    return result;
  }

  Map<String, String> _ids = {};
  List<Map<String, Object>> selectedItems() => store.checkoutLines.map((line) {
    final id = _ids[line.key];
    if (id == null) throw const RepositoryException('Hãy tải lại giỏ hàng.');
    return <String, Object>{
      'id': id,
      'quantity': line.quantity,
      'unitPrice': line.product.price,
    };
  }).toList();
  Future<void> load() => _run('GET', '/cart');
  Future<void> add(Product product, int quantity, String variant) =>
      _run('POST', '/cart/items', {
        'productId': product.id,
        'quantity': quantity,
        'variant': variant,
        if (product.variants
                .where((v) => v.name == variant && v.id.isNotEmpty)
                .firstOrNull
            case final v?)
          'variantId': v.id,
      });
  Future<void> switchVariant(
    CartLine line,
    ProductVariant target,
    int qty,
  ) async {
    final id = _ids[line.key];
    if (id == null || target.id.isEmpty)
      throw const RepositoryException('Hãy tải lại giỏ hàng.');
    final selected =
        store.isCartLineSelected(line) ||
        store.checkoutLines.any(
          (l) => l.product.id == line.product.id && l.variant == target.name,
        );
    await _run('PATCH', '/cart/items/${Uri.encodeComponent(id)}', {
      'quantity': qty,
      'variantId': target.id,
    });
    final next = store.cart
        .where(
          (l) => l.product.id == line.product.id && l.variant == target.name,
        )
        .firstOrNull;
    if (next != null && store.isCartLineSelected(next) != selected)
      store.toggleCartLine(next);
  }

  Future<void> change(CartLine line, int delta) async {
    final id = _ids[line.key];
    if (id == null) throw const RepositoryException('Hãy tải lại giỏ hàng.');
    await _run('PATCH', '/cart/items/${Uri.encodeComponent(id)}', {
      'quantity': !line.available && delta < 0 && line.product.stock > 0
          ? line.product.stock
          : line.quantity + delta,
    });
  }

  Future<void> remove(CartLine line) async {
    final id = _ids[line.key];
    if (id == null) throw const RepositoryException('Hãy tải lại giỏ hàng.');
    await _run('DELETE', '/cart/items/${Uri.encodeComponent(id)}');
  }
}
