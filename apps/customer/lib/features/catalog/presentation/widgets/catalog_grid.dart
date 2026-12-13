import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'catalog_product_card.dart';

class CatalogGrid extends StatelessWidget {
  const CatalogGrid({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Column(
      children: [
        for (int i = 0; i < children.length; i += 2)
          Padding(
            padding: EdgeInsets.only(bottom: i + 2 < children.length ? 16 : 0),
            child: _row(
              context,
              i,
              ((constraints.maxWidth - 16) / 2).clamp(0.0, double.infinity),
            ),
          ),
      ],
    ),
  );

  Widget _row(BuildContext context, int index, double width) {
    final first = children[index];
    final second = index + 1 < children.length
        ? children[index + 1]
        : const SizedBox();
    if (first is! CatalogProductCard) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          const SizedBox(width: 16),
          Expanded(child: second),
        ],
      );
    }
    final cards = [first, if (second is CatalogProductCard) second];
    double titleHeight = 0;
    for (final card in cards) {
      final painter = TextPainter(
        text: TextSpan(
          text: card.product.name,
          style: CatalogProductCard.titleStyle,
        ),
        maxLines: 2,
        ellipsis: '…',
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: width);
      if (painter.height > titleHeight) titleHeight = painter.height;
      painter.dispose();
    }
    Widget align(CatalogProductCard card) => CatalogProductCard(
      key: card.key,
      product: card.product,
      titleHeight: titleHeight,
      topRight: card.topRight,
      badge: card.badge,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: align(first)),
        const SizedBox(width: 16),
        Expanded(child: second is CatalogProductCard ? align(second) : second),
      ],
    );
  }
}

class CatalogLoading extends StatelessWidget {
  const CatalogLoading({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Đang tải sản phẩm',
    liveRegion: true,
    child: Column(
      children: [
        const LinearProgressIndicator(),
        gap,
        CatalogGrid(
          children: List.generate(
            6,
            (_) => Column(
              children: [
                AspectRatio(
                  aspectRatio: CatalogProductCard.ratio,
                  child: Container(
                    decoration: BoxDecoration(
                      color: P2.rose.withValues(alpha: .4),
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(height: 40, color: P2.rose.withValues(alpha: .25)),
                gap,
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
