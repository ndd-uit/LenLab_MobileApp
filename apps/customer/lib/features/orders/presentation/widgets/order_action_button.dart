import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../order_list_styles.dart';

/// Shared order actions: 36px pill, at least 44px touch target.
class OrderActionButton extends StatelessWidget {
  const OrderActionButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.outline = false,
    this.plain = false,
    this.primary = false,
    this.icon,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool outline, plain, primary;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    child: InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: primary
                  ? P2.brown
                  : outline || plain
                  ? Colors.transparent
                  : P2.cream.withValues(alpha: .45),
              borderRadius: BorderRadius.circular(18),
              border: outline
                  ? Border.all(color: const Color(0xFF374151))
                  : null,
              boxShadow: outline || plain || primary
                  ? null
                  : const [
                      BoxShadow(
                        color: Color(0x1F000000),
                        offset: Offset(0, 1),
                        blurRadius: 2,
                      ),
                    ],
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: outline ? 15 : 16,
                vertical: 8,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(
                      icon,
                      size: 18,
                      color: primary ? Colors.white : P2.ink,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: orderListType(
                        14,
                        color: primary
                            ? Colors.white
                            : outline
                            ? P2.ink
                            : P2.brown,
                        weight: plain ? FontWeight.w700 : FontWeight.w600,
                        height: 20 / 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
