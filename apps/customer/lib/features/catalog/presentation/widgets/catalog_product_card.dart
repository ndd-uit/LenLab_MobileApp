import 'package:flutter/material.dart';
import 'package:lenlab_customer/shared/widgets/original_price.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/navigation.dart';
import 'package:lenlab_customer/app/customer_scope.dart';

class CatalogProductCard extends StatelessWidget {
  const CatalogProductCard({
    super.key,
    required this.product,
    this.titleHeight,
    this.badge,
    this.topRight,
  });

  final Product product;
  final double? titleHeight;
  final Widget? badge;
  final Widget? topRight;
  static const ratio = 4 / 5;
  static const titleStyle = TextStyle(
    fontSize: 15,
    height: 1.3,
    fontWeight: FontWeight.w600,
    color: Color(0xFF492E24),
  );

  String get displayPrice {
    final prices = product.variants
        .where((v) => v.stock > 0)
        .map((v) => v.price)
        .toSet();
    return '${prices.length > 1 ? 'Từ ' : ''}${money(product.price)}';
  }

  @override
  Widget build(BuildContext context) {
    final store = context
        .dependOnInheritedWidgetOfExactType<CustomerScope>()
        ?.notifier;
    final reviews = store?.reviewsFor(product.id);
    final score = reviews != null && reviews.reviews.isNotEmpty
        ? reviews.average
        : product.catalogRating;
    final old = product.oldPrice;
    final sale = old != null && old > product.price && product.price >= 0;
    final percent = sale ? ((old - product.price) * 100 / old).floor() : 0;
    return InkWell(
      onTap: () => go(context, '/product', product),
      borderRadius: BorderRadius.circular(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: ratio,
            child: Stack(
              fit: StackFit.expand,
              children: [
                P2Asset(
                  product.image,
                  radius: 16,
                  label: product.name,
                  thumbnail: true,
                ),
                if (badge != null && percent == 0)
                  Positioned(left: 8, top: 8, child: badge!),
                if (percent > 0)
                  Positioned(
                    right: topRight == null ? 8 : null,
                    left: topRight == null ? null : 8,
                    top: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFFAB4025),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        child: Text(
                          '-$percent%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            height: 1.15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (score != null && score > 0)
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xCC30241E),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 16,
                              color: Color(0xFFFFCD56),
                              semanticLabel: 'Điểm đánh giá',
                            ),
                            const SizedBox(width: 2),
                            Text(
                              score.toStringAsFixed(1),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                height: 1.15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (topRight != null)
                  Positioned(right: 4, top: 4, child: topRight!),
              ],
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight:
                  titleHeight ??
                  MediaQuery.textScalerOf(context).scale(15) * 2.6,
            ),
            child: Text(
              product.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: titleStyle,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 2,
            children: [
              Text(
                displayPrice,
                style: const TextStyle(
                  color: Color(0xFF993B12),
                  fontSize: 16,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (sale)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: OriginalPrice(money(old), fontSize: 12),
                ),
            ],
          ),
          if (product.soldCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                'Đã bán ${product.soldCount}',
                style: const TextStyle(
                  color: Color(0xFF625448),
                  fontSize: 12,
                  height: 1.3,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
