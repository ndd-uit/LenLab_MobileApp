import 'package:flutter/material.dart';

import '../../../shared/widgets/customer_refresh.dart';

import '../../../shared/widgets/catalog_products.dart';
import '../../../app/customer_scope.dart';
import '../../../shared/data/recent_products.dart';
import 'product_detail_page.dart';
import 'product_unavailable_page.dart';

/// Route payloads carry identity, never authoritative pricing/availability.
class ProductDetailRoute extends StatefulWidget {
  const ProductDetailRoute({super.key, required this.productId});
  final String productId;
  @override
  State<ProductDetailRoute> createState() => _ProductDetailRouteState();
}

class _ProductDetailRouteState extends State<ProductDetailRoute> {
  String? recordedId;
  final catalogKey = GlobalKey<CatalogProductsState>();

  @override
  Widget build(BuildContext context) => CustomerRefresh(
    onRefresh: () async {
      await catalogKey.currentState?.reload();
    },
    child: CatalogProducts(
      key: catalogKey,
      fullPage: true,
      builder: (context, products) {
        final product = purchasableProduct(products, widget.productId);
        if (product != null && recordedId != product.id) {
          final store = CustomerScope.of(context);
          final session = store.captureSession();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted ||
                widget.productId != product.id ||
                !store.isCurrentSession(session) ||
                ModalRoute.of(context)?.isCurrent != true) {
              return;
            }
            recordedId = product.id;
            RecentProducts.of(store).record(product.id);
          });
        }
        return product == null
            ? const ProductUnavailablePage()
            : ProductDetailPage(product: product);
      },
    ),
  );
}
