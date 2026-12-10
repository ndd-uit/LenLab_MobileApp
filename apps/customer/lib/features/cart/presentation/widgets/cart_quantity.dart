import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/customer_scope.dart';

import '../cart_styles.dart';
import '../../data/api_cart.dart';

class CartQuantity extends StatelessWidget {
  const CartQuantity({super.key, required this.line});
  final CartLine line;
  Future<void> change(BuildContext context, int delta) async {
    final store = CustomerScope.of(context);
    try {
      if (store.repository is MockLenlabRepository || !store.signedIn) {
        store.changeQuantity(line, delta);
      } else {
        await ApiCart.of(store).change(line, delta);
      }
    } catch (e) {
      if (context.mounted)
        toast(
          context,
          e is RepositoryException ? e.message : 'Không thể cập nhật giỏ hàng.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final textStyle = DefaultTextStyle.of(context).style.copyWith(
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w500,
      color: Colors.white,
    );
    final scaler = MediaQuery.textScalerOf(context);
    final painter = TextPainter(
      text: TextSpan(text: '${line.quantity}', style: textStyle),
      textScaler: scaler,
      textDirection: Directionality.of(context),
    )..layout();
    final countWidth = math.max(28.0, painter.width + 8);
    final pillHeight = math.max(36.0, painter.height + 12);
    painter.dispose();
    return SizedBox(
      width: countWidth + 68,
      height: math.max(44, pillHeight),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            key: ValueKey('cart-quantity-pill-${line.key}'),
            width: countWidth + 60,
            height: pillHeight,
            decoration: BoxDecoration(
              color: cartDark,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: Colors.white.withValues(alpha: .05)),
            ),
          ),
          SizedBox(
            width: countWidth,
            child: Text(
              '${line.quantity}',
              textAlign: TextAlign.center,
              style: textStyle,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: 'Giảm ${line.product.name}',
              onPressed: line.quantity > 1 ? () => change(context, -1) : null,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
              icon: cartAsset(
                line.product.id == 'gloves' ? 'imgContainer5' : 'imgContainer3',
                9.333,
                1.333,
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              tooltip: 'Tăng ${line.product.name}',
              onPressed: line.quantity < line.product.stock
                  ? () => change(context, 1)
                  : null,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
              icon: Container(
                width: 24,
                height: 24,
                decoration: const BoxDecoration(
                  color: P2.checkoutButton,
                  shape: BoxShape.circle,
                ),
                child: Center(child: cartAsset('imgContainer4', 9.333, 9.333)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
