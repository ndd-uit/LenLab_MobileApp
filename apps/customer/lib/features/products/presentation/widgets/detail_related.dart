import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/customer_scope.dart';

import '../../../../shared/widgets/catalog_products.dart';
import '../../../catalog/presentation/widgets/catalog_product_card.dart';

const relatedProductIds = [
  'related-356e2.png',
  'related-dc895.png',
  'related-eb513.png',
];

class DetailRelated extends StatefulWidget {
  const DetailRelated({super.key, required this.productId});
  final String productId;
  @override
  State<DetailRelated> createState() => _DetailRelatedState();
}

class _DetailRelatedState extends State<DetailRelated> {
  final scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    scroll.addListener(updatePosition);
  }

  void updatePosition() => setState(() {});

  void move(double direction) {
    if (!scroll.hasClients) return;
    final position = scroll.position;
    scroll.animateTo(
      (position.pixels + direction * position.viewportDimension).clamp(
        0.0,
        position.maxScrollExtent,
      ),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CatalogProducts(
    builder: (context, products) {
      final ids = CustomerScope.of(context).repository is MockLenlabRepository
          ? relatedProductIds
          : products.map((product) => product.id);
      final available = [
        for (final id in ids)
          if (id != widget.productId)
            if (purchasableProduct(products, id) case final product?) product,
      ].take(4).toList(growable: false);
      if (available.isEmpty) return const SizedBox.shrink();
      return LayoutBuilder(
        builder: (context, constraints) {
          final maxOffset = (available.length * 176 - constraints.maxWidth)
              .clamp(0.0, double.infinity);
          final offset = scroll.hasClients ? scroll.offset : 0.0;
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
              Stack(
                children: [
                  SingleChildScrollView(
                    controller: scroll,
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final product in available)
                          Padding(
                            padding: const EdgeInsets.only(right: 16),
                            child: SizedBox(
                              width: 160,
                              child: CatalogProductCard.featured(
                                key: ValueKey('related-product-${product.id}'),
                                product: product,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (maxOffset > 0) ...[
                    Positioned(
                      left: 0,
                      top: 160 / (3 / 4) / 2 - 22,
                      child: scrollButton(
                        'Sản phẩm trước',
                        Icons.chevron_left,
                        offset > 1 ? () => move(-1) : null,
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: 160 / (3 / 4) / 2 - 22,
                      child: scrollButton(
                        'Sản phẩm sau',
                        Icons.chevron_right,
                        offset < maxOffset - 1 ? () => move(1) : null,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          );
        },
      );
    },
  );

  Widget scrollButton(String label, IconData icon, VoidCallback? onPressed) =>
      SizedBox(
        width: 44,
        height: 44,
        child: IconButton(
          tooltip: label,
          onPressed: onPressed,
          style: IconButton.styleFrom(
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white.withValues(alpha: .35),
          ),
          icon: Icon(icon),
        ),
      );
}
