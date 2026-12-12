import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/navigation.dart';
import 'package:lenlab_customer/app/customer_scope.dart';

import '../catalog_styles.dart';

class CatalogProductCard extends StatelessWidget {
  const CatalogProductCard({
    super.key,
    required this.product,
    this.titleHeight,
    this.reserveOldPrice = false,
    this.topRight,
  }) : featured = false,
       badge = null;

  const CatalogProductCard.featured({
    super.key,
    required this.product,
    this.badge,
    this.titleHeight,
    this.topRight,
  }) : featured = true,
       reserveOldPrice = false;

  final Product product;
  final bool featured;
  final double? titleHeight;
  final bool reserveOldPrice;
  final Widget? badge;
  final Widget? topRight;
  String get displayPrice {
    final prices = product.variants
        .where((v) => v.stock > 0)
        .map((v) => v.price)
        .toSet();
    final amount = featured
        ? money(product.price).replaceAll('đ', '₫')
        : money(product.price);
    return prices.length > 1 ? 'Từ $amount' : amount;
  }

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => go(context, '/product', product),
    borderRadius: BorderRadius.circular(featured ? 16 : 32),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: featured ? 3 / 4 : 4 / 5,
          child: Stack(
            fit: StackFit.expand,
            children: [
              P2Asset(
                product.image,
                radius: featured ? 16 : 32,
                label: product.name,
                thumbnail: true,
              ),
              if (badge case final badge?)
                Positioned(left: 12, top: 12, child: badge),
              if (topRight case final action?)
                Positioned(right: 4, top: 4, child: action),
              if (!featured &&
                  CustomerScope.of(context)
                      .reviewsFor(product.id)
                      .reviews
                      .isNotEmpty)
                Positioned(
                  left: 8,
                  bottom: 8,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        color: Colors.black.withValues(alpha: .4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            P2Asset.node(
                              catalogNode,
                              'imgContainer6',
                              width: 11.667,
                              height: 11.083,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              CustomerScope.of(context)
                                  .reviewsFor(product.id)
                                  .average
                                  .toStringAsFixed(1),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                height: 16 / 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight:
                titleHeight ??
                (featured ? 0 : MediaQuery.textScalerOf(context).scale(40)),
          ),
          child: Text(
            product.name,
            style: P2
                .serif(
                  16,
                  color: featured ? P2.brown : const Color(0xFF9B4B3E),
                  weight: FontWeight.w600,
                )
                .copyWith(height: featured ? 1.5 : 1.25, letterSpacing: 0),
          ),
        ),
        const SizedBox(height: 4),
        if ((product.oldPrice != null && product.oldPrice! > product.price) || reserveOldPrice)
          Text(
            product.oldPrice == null ? ' ' : money(product.oldPrice!),
            style: const TextStyle(
              fontSize: 10,
              height: 1.6,
              decoration: TextDecoration.lineThrough,
            ),
          ),
        Text(
          displayPrice,
          style: TextStyle(
            color: P2.ink,
            fontSize: featured ? 14 : 16,
            height: featured ? 20 / 14 : 1.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
        ),
      ],
    ),
  );
}
