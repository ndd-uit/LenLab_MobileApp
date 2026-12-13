import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../../shared/widgets/customer_filter_colors.dart';
import '../../../catalog/presentation/widgets/catalog_grid.dart';
import '../../../catalog/presentation/widgets/catalog_product_card.dart';
import '../../../catalog/presentation/widgets/catalog_strip.dart';
import 'home_section_heading.dart';

enum GiftBudget {
  low('Dưới 50k'),
  mid('50–150k'),
  high('Trên 150k');

  const GiftBudget(this.label);
  final String label;
  bool includes(int price) => switch (this) {
    low => price < 50000,
    mid => price >= 50000 && price <= 150000,
    high => price > 150000,
  };
}

class HomeCollections extends StatefulWidget {
  const HomeCollections({super.key, required this.products});
  final List<Product> products;
  @override
  State<HomeCollections> createState() => _HomeCollectionsState();
}

class _HomeCollectionsState extends State<HomeCollections> {
  GiftBudget? selected;

  @override
  Widget build(BuildContext context) {
    // API order is newest first. Exclude ambiguous IDs like purchasableProduct.
    final seen = <String>{}, duplicates = <String>{};
    for (final p in widget.products) {
      if (!seen.add(p.id)) duplicates.add(p.id);
    }
    final available = widget.products
        .where((p) => p.published && p.stock > 0 && !duplicates.contains(p.id))
        .toList();
    if (available.isEmpty) return const SizedBox.shrink();
    final ranked = available.indexed.toList()
      ..sort((a, b) {
        final sales = b.$2.soldCount.compareTo(a.$2.soldCount);
        return sales == 0 ? a.$1.compareTo(b.$1) : sales;
      });
    final featured = ranked.take(4).map((e) => e.$2).toList();
    final newest = available
        .where((p) => !featured.contains(p))
        .take(6)
        .toList();
    // Group by the starting price on the card. Prefer finished gifts not shown elsewhere.
    final groups = <GiftBudget, List<Product>>{};
    for (final budget in GiftBudget.values) {
      final matches = available
          .where(
            (p) => p.category != 'Nguyên vật liệu' && budget.includes(p.price),
          )
          .toList();
      if (matches.isEmpty) continue;
      final fresh = matches
          .where((p) => !featured.contains(p) && !newest.contains(p))
          .toList();
      groups[budget] = fresh.length >= 2
          ? fresh.take(6).toList()
          : matches.take(6).toList();
    }
    final current = groups.containsKey(selected)
        ? selected
        : groups.keys.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CatalogGrid(
          children: [
            for (final p in featured)
              CatalogProductCard(
                key: ValueKey('home-product-${p.id}'),
                product: p,
              ),
          ],
        ),
        if (current != null) ...[
          const SizedBox(height: 24),
          Text(
            'Quà tặng theo ngân sách',
            style: P2
                .serif(20, color: P2.green, weight: FontWeight.w700)
                .copyWith(letterSpacing: -.6),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final budget in groups.keys)
                Semantics(
                  selected: budget == current,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: CustomerFilterColors.background(
                        current == budget,
                      ),
                      foregroundColor: CustomerFilterColors.foreground(
                        current == budget,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 34),
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: () => setState(() => selected = budget),
                    child: Text(budget.label),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          CatalogStrip(
            key: ValueKey(current),
            products: groups[current]!,
            prefix: 'gift',
          ),
        ],
        if (newest.isNotEmpty) ...[
          const SizedBox(height: 24),
          const HomeSectionHeading('Sản phẩm mới', route: '/products'),
          const SizedBox(height: 4),
          CatalogStrip(products: newest, prefix: 'new'),
        ],
      ],
    );
  }
}
