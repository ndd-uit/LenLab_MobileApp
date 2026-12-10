import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../app/customer_scope.dart';
import '../../../app/customer_session_gate.dart';
import '../../../app/navigation.dart';
import '../../../shared/widgets/customer_refresh.dart';
import '../../../shared/widgets/header_widgets.dart';
import '../../catalog/presentation/widgets/catalog_grid.dart';
import '../../catalog/presentation/widgets/catalog_product_card.dart';
import '../data/favorites_source.dart';
import 'favorite_button.dart';

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key, this.source});
  final FavoritesSource? source;
  @override
  Widget build(BuildContext context) => CustomerSessionGate(
    route: '/favorites',
    builder: (_) => _FavoritesContent(source: source),
  );
}

class _FavoritesContent extends StatefulWidget {
  const _FavoritesContent({this.source});
  final FavoritesSource? source;
  @override
  State<_FavoritesContent> createState() => _FavoritesState();
}

class _FavoritesState extends State<_FavoritesContent> {
  Future<List<Product>>? request;
  Future<List<Product>> load() async {
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    await (widget.source ?? FavoritesSource.of(store)).load(refresh: true);
    store.requireSession(actor);
    final products = await store.repository.products();
    store.requireSession(actor);
    return products;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    request ??= load();
  }

  Future<void> refresh() async {
    final next = load();
    setState(() {
      request = next;
    });
    await next;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const HeaderBackButton(),
      title: const Text('Sản phẩm yêu thích'),
    ),
    body: CustomerRefresh(
      onRefresh: refresh,
      child: FutureBuilder<List<Product>>(
        future: request,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(
                semanticsLabel: 'Đang tải yêu thích',
              ),
            );
          }
          if (snapshot.hasError)
            return CustomerRefreshMessage(
              child: EmptyPanel(
                'Không thể tải sản phẩm yêu thích',
                action: P2Button('Thử lại', onPressed: refresh),
              ),
            );
          final ids = CustomerScope.of(context).favorites;
          final products = (snapshot.data ?? <Product>[])
              .where((p) => ids.contains(p.id) && p.published && p.stock > 0)
              .toList();
          if (products.isEmpty)
            return CustomerRefreshMessage(
              child: EmptyPanel(
                ids.isEmpty
                    ? 'Chưa có sản phẩm yêu thích'
                    : 'Sản phẩm yêu thích hiện chưa có hàng',
                action: P2Button(
                  'Khám phá sản phẩm',
                  onPressed: () => go(context, '/products'),
                ),
              ),
            );
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: CatalogGrid(
              children: products
                  .map(
                    (p) => CatalogProductCard(
                      product: p,
                      topRight: FavoriteButton(
                        productId: p.id,
                        source: widget.source,
                      ),
                    ),
                  )
                  .toList(),
            ),
          );
        },
      ),
    ),
  );
}
