import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/customer_scope.dart';

import '../../../../shared/widgets/catalog_products.dart';
import '../../../catalog/presentation/widgets/catalog_strip.dart';

const relatedProductIds = [
  'related-356e2.png',
  'related-dc895.png',
  'related-eb513.png',
];

class DetailRelated extends StatelessWidget {
  const DetailRelated({super.key, required this.productId});
  final String productId;
  @override
  Widget build(BuildContext context) => CatalogProducts(
    builder: (context, products) {
      final ids = CustomerScope.of(context).repository is MockLenlabRepository
          ? relatedProductIds
          : products.map((product) => product.id);
      final available = [
        for (final id in ids)
          if (id != productId)
            if (purchasableProduct(products, id) case final product?) product,
      ].take(4).toList(growable: false);
      if (available.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Có thể bạn cũng thích',
            style: TextStyle(
              fontSize: 18,
              height: 28 / 18,
              color: Colors.black,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          CatalogStrip(products: available, prefix: 'related', cardWidth: 160),
        ],
      );
    },
  );
}
