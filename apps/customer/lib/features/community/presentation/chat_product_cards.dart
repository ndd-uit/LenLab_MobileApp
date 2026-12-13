import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../catalog/presentation/widgets/catalog_product_card.dart';

/// Public snapshots returned by the server, never product fields invented by AI.
class ChatProductCards extends StatelessWidget {
  const ChatProductCards({super.key, required this.rows});
  final List<dynamic> rows;

  @override
  Widget build(BuildContext context) {
    final products = <Product>[];
    for (final row in rows.take(3)) {
      if (row is! Map ||
          row['id'] is! String ||
          row['name'] is! String ||
          row['price'] is! num ||
          row['variants'] is! List) {
        continue;
      }
      final variants = <ProductVariant>[
        for (final v in row['variants'] as List)
          if (v is Map &&
              v['name'] is String &&
              v['price'] is num &&
              v['stock'] is num &&
              (v['stock'] as num) > 0)
            ProductVariant(
              name: v['name'] as String,
              price: (v['price'] as num).round(),
              oldPrice: (v['oldPrice'] as num?)?.round(),
              stock: (v['stock'] as num).toInt(),
            ),
      ];
      if (variants.isEmpty) continue;
      products.add(
        Product(
          id: row['id'] as String,
          name: row['name'] as String,
          price: (row['price'] as num).round(),
          oldPrice: variants
              .where((v) => v.price == row['price'])
              .map((v) => v.oldPrice)
              .toSet()
              .singleOrNull,
          catalogRating: (row['avgRating'] as num?)?.toDouble(),
          soldCount: (row['deliveredCount'] as num?)?.toInt() ?? 0,
          image: row['image'] as String? ?? '',
          category: row['category'] as String? ?? '',
          variants: variants,
          stock: variants.fold(0, (total, v) => total + v.stock),
        ),
      );
    }
    if (products.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Sản phẩm gợi ý',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'Chạm vào sản phẩm để xem chi tiết.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) => Wrap(
              spacing: 12,
              runSpacing: 16,
              children: [
                for (final product in products)
                  SizedBox(
                    width: constraints.maxWidth < 300
                        ? constraints.maxWidth.clamp(0, 180).toDouble()
                        : (constraints.maxWidth - 12) / 2,
                    child: CatalogProductCard(
                      key: ValueKey('chat-product-${product.id}'),
                      product: product,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
