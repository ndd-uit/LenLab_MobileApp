import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import 'catalog_product_card.dart';

class CatalogStrip extends StatefulWidget {
  const CatalogStrip({
    super.key,
    required this.products,
    required this.prefix,
    this.cardWidth,
  });
  final List<Product> products;
  final String prefix;
  final double? cardWidth;
  @override
  State<CatalogStrip> createState() => _CatalogStripState();
}

class _CatalogStripState extends State<CatalogStrip> {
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
    final target =
        (position.pixels + direction * (position.viewportDimension + 16)).clamp(
          0.0,
          position.maxScrollExtent,
        );
    if (MediaQuery.disableAnimationsOf(context)) {
      scroll.jumpTo(target);
      return;
    }
    scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final available = widget.products;
      final width =
          widget.cardWidth ??
          ((constraints.maxWidth - 16) / 2).clamp(0.0, 204.0);
      final maxOffset =
          (available.length * (width + 16) - 16 - constraints.maxWidth).clamp(
            0.0,
            double.infinity,
          );
      final offset = scroll.hasClients ? scroll.offset : 0.0;
      return Stack(
        children: [
          SingleChildScrollView(
            controller: scroll,
            primary: false,
            physics: widget.cardWidth == null ? _CardPhysics(width + 16) : null,
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final product in available)
                  Padding(
                    padding: EdgeInsets.only(
                      right: product == available.last ? 0 : 16,
                    ),
                    child: SizedBox(
                      width: width,
                      child: CatalogProductCard(
                        key: ValueKey('${widget.prefix}-product-${product.id}'),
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
              top: width / CatalogProductCard.ratio / 2 - 22,
              child: scrollButton(
                'Sản phẩm trước',
                Icons.chevron_left,
                offset > 1 ? () => move(-1) : null,
              ),
            ),
            Positioned(
              right: 0,
              top: width / CatalogProductCard.ratio / 2 - 22,
              child: scrollButton(
                'Sản phẩm sau',
                Icons.chevron_right,
                offset < maxOffset - 1 ? () => move(1) : null,
              ),
            ),
          ],
        ],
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

class _CardPhysics extends ScrollPhysics {
  const _CardPhysics(this.stride, {super.parent});
  final double stride;

  @override
  _CardPhysics applyTo(ScrollPhysics? ancestor) =>
      _CardPhysics(stride, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (position.outOfRange ||
        (position.atEdge &&
            (position.pixels == position.minScrollExtent
                ? velocity <= 0
                : velocity >= 0))) {
      return super.createBallisticSimulation(position, velocity);
    }
    final tolerance = toleranceFor(position);
    final bias = velocity.abs() > tolerance.velocity ? velocity.sign * .5 : 0.0;
    final target = (((position.pixels / stride) + bias).round() * stride).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: tolerance,
    );
  }
}
