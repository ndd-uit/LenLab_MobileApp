import 'package:flutter/material.dart';
import 'package:lenlab_customer/shared/widgets/original_price.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

typedef VariantChoice = ({ProductVariant variant, int quantity});

Future<VariantChoice?> pickVariant(
  BuildContext context,
  Product product,
  LenlabStore store, {
  ProductVariant? initial,
  int quantity = 1,
  CartLine? editing,
  bool buy = false,
}) {
  final variants = product.variants;
  final grouped =
      variants.isNotEmpty &&
      variants.every(
        (v) =>
            (v.color != null || v.size != null) &&
            (v.color == null) == (variants.first.color == null) &&
            (v.size == null) == (variants.first.size == null),
      ) &&
      variants.map((v) => (v.color, v.size)).toSet().length == variants.length;
  final colors = variants.map((v) => v.color).whereType<String>().toSet();
  final sizes = variants.map((v) => v.size).whereType<String>().toSet();
  String? color = initial?.color, size = initial?.size;
  ProductVariant? selected = initial;
  int inCart(ProductVariant v) => store.cart
      .where(
        (l) =>
            l != editing && l.product.id == product.id && l.variant == v.name,
      )
      .fold<int>(0, (n, l) => n + l.quantity);
  int remaining(ProductVariant v) => buy ? v.stock : v.stock - inCart(v);
  bool fits(ProductVariant v) => remaining(v) > 0;
  if (grouped && colors.length == 1 && variants.every((v) => v.color != null))
    color = colors.first;
  if (grouped && sizes.length == 1 && variants.every((v) => v.size != null))
    size = sizes.first;
  if (variants.length == 1) selected = variants.first;
  return showModalBottomSheet<VariantChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: P2.cream,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        if (grouped)
          selected = variants
              .where((v) => v.color == color && v.size == size)
              .firstOrNull;
        final v = selected;
        final max = v == null ? 0 : remaining(v);
        final candidates =
            variants
                .where(
                  (item) =>
                      fits(item) &&
                      (!grouped ||
                          ((color == null || item.color == color) &&
                              (size == null || item.size == size))),
                )
                .toList()
              ..sort((a, b) => a.price.compareTo(b.price));
        final price =
            v?.price ?? candidates.firstOrNull?.price ?? product.price;
        final from = v == null && candidates.any((item) => item.price != price);
        final oldPrice = v != null
            ? v.oldPrice
            : candidates
                  .where((item) => item.price == price)
                  .map((item) => item.oldPrice)
                  .toSet()
                  .singleOrNull;
        if (max > 0) quantity = quantity.clamp(1, max);
        final preview =
            v?.imageUrl ??
            variants
                .where(
                  (e) =>
                      color != null && e.color == color && e.imageUrl != null,
                )
                .firstOrNull
                ?.imageUrl ??
            product.image;
        Widget group(
          String title,
          Iterable<String> values,
          String? current,
          bool Function(String) enabled,
          ValueChanged<String> choose,
        ) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 14),
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final value in values)
                  ChoiceChip(
                    label: Text(value),
                    selected: current == value,
                    selectedColor: P2.brown,
                    checkmarkColor: Colors.white,
                    labelStyle: TextStyle(
                      color: !enabled(value)
                          ? Colors.grey
                          : current == value
                          ? Colors.white
                          : P2.brown,
                    ),
                    onSelected: !enabled(value)
                        ? null
                        : (_) => update(() => choose(value)),
                  ),
              ],
            ),
          ],
        );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    SizedBox.square(
                      dimension: 82,
                      child: P2Asset(preview, radius: 12, label: product.name),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${from ? 'Từ ' : ''}${money(price)}',
                            style: const TextStyle(
                              color: P2.brown,
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (oldPrice case final old?)
                            OriginalPrice(money(old)),
                          Text(
                            v == null
                                ? 'Chọn phân loại'
                                : max <= 0
                                ? 'Đã hết hoặc đã có đủ trong giỏ'
                                : 'Còn ${v.stock} sản phẩm${inCart(v) > 0 ? ' · Trong giỏ ${inCart(v)}' : ''}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (grouped) ...[
                          if (colors.isNotEmpty)
                            group(
                              product.firstLabel,
                              colors,
                              color,
                              (x) =>
                                  variants.any((e) => e.color == x && fits(e)),
                              (x) {
                                color = x;
                                if (!variants.any(
                                  (e) =>
                                      e.color == x && e.size == size && fits(e),
                                ))
                                  size = null;
                              },
                            ),
                          if (sizes.isNotEmpty)
                            group(
                              product.secondLabel,
                              sizes,
                              size,
                              (x) => variants.any(
                                (e) =>
                                    e.size == x &&
                                    (color == null || e.color == color) &&
                                    fits(e),
                              ),
                              (x) => size = x,
                            ),
                        ] else if (variants.length > 1 ||
                            variants.firstOrNull?.name != 'Tiêu chuẩn')
                          group(
                            'Phân loại',
                            variants.map(
                              (e) => e.name == e.label
                                  ? e.name
                                  : '${e.name} · ${e.label}',
                            ),
                            v == null
                                ? null
                                : v.name == v.label
                                ? v.name
                                : '${v.name} · ${v.label}',
                            (x) => variants.any(
                              (e) =>
                                  (e.name == e.label
                                          ? e.name
                                          : '${e.name} · ${e.label}') ==
                                      x &&
                                  fits(e),
                            ),
                            (x) => selected = variants.firstWhere(
                              (e) =>
                                  (e.name == e.label
                                      ? e.name
                                      : '${e.name} · ${e.label}') ==
                                  x,
                            ),
                          ),
                        const Divider(height: 24),
                        Row(
                          children: [
                            const Expanded(child: Text('Số lượng')),
                            IconButton(
                              tooltip: 'Giảm số lượng',
                              onPressed: quantity <= 1
                                  ? null
                                  : () => update(() => quantity--),
                              icon: const Icon(Icons.remove),
                            ),
                            Text('$quantity'),
                            IconButton(
                              tooltip: 'Tăng số lượng',
                              onPressed: quantity >= max
                                  ? null
                                  : () => update(() => quantity++),
                              icon: const Icon(Icons.add),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: P2.brown,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: v == null || max <= 0
                      ? null
                      : () => Navigator.pop(context, (
                          variant: v,
                          quantity: quantity,
                        )),
                  child: Text(
                    editing != null
                        ? 'Cập nhật giỏ hàng'
                        : buy
                        ? 'Mua ngay'
                        : 'Thêm vào giỏ',
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
