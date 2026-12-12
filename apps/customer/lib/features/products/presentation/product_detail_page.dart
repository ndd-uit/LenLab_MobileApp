import 'package:flutter/material.dart';

import '../../favorites/presentation/favorite_button.dart';

import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/app/navigation.dart';
import 'package:lenlab_customer/shared/widgets/header_widgets.dart';

import 'detail_styles.dart';
import 'widgets/detail_overlay_button.dart';
import 'widgets/detail_action_bar.dart';
import 'widgets/detail_reviews.dart';
import 'widgets/detail_related.dart';
import 'widgets/merino_variant_sheet.dart';
import 'widgets/variant_picker.dart';

import 'package:lenlab_customer/app/auth_return_intent.dart';

import '../../cart/data/api_cart.dart';
import '../../reviews/data/api_review_source.dart';

class ProductDetailPage extends StatefulWidget {
  const ProductDetailPage({super.key, required this.product});
  final Product product;
  @override
  State<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends State<ProductDetailPage> {
  String color = 'Kem', size = '180cm';
  int quantity = 1;
  bool expanded = false;
  bool choosingVariant = false;
  bool reviewsLoaded = false;
  int imageIndex = 0;
  ProductVariant? selectedApiVariant;
  @override
  void didUpdateWidget(covariant ProductDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selected = selectedApiVariant;
    if (selected != null) {
      selectedApiVariant = widget.product.variants
          .where((v) => v.name == selected.name && v.stock > 0)
          .firstOrNull;
      final stock = selectedApiVariant?.stock ?? 1;
      quantity = quantity.clamp(1, stock > 0 ? stock : 1);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = CustomerScope.of(context);
    if (store.repository is! MockLenlabRepository &&
        widget.product.variants.length == 1 &&
        selectedApiVariant == null) {
      selectedApiVariant = widget.product.variants
          .where((v) => v.stock > 0)
          .firstOrNull;
    }
    if (!reviewsLoaded && store.repository is! MockLenlabRepository) {
      reviewsLoaded = true;
      ApiReviewSource(store)
          .load(widget.product.id)
          .then((_) {
            if (mounted) setState(() {});
          })
          .catchError((Object _) {});
    }
  }

  Future<void> pick({bool buy = false}) async {
    if (choosingVariant) return;
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    final choice = await pickVariant(
      context,
      widget.product,
      store,
      initial: selectedApiVariant,
      quantity: quantity,
      buy: buy,
    );
    if (choice == null || !mounted || !store.isCurrentSession(actor)) return;
    setState(() {
      selectedApiVariant = choice.variant;
      quantity = choice.quantity;
    });
    await addApiVariant(buy: buy);
  }

  Future<void> addApiVariant({bool buy = false}) async {
    if (choosingVariant) return;
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    final selected = selectedApiVariant;
    if (selected == null || selected.stock <= 0) {
      toast(context, 'Vui lòng chọn phân loại còn hàng.');
      return;
    }
    if (buy) {
      if (!store.signedIn) {
        go(
          context,
          '/login',
          AuthReturnIntent.forRoute(store, '/product', widget.product.id),
        );
        return;
      }
      final product = Product.snapshot(widget.product, image: selected.imageUrl)
        ..price = selected.price
        ..oldPrice = selected.oldPrice
        ..stock = selected.stock;
      go(
        context,
        '/order-review',
        CartLine(product, quantity: quantity, variant: selected.name),
      );
      quantity = 1;
      return;
    }
    setState(() => choosingVariant = true);
    try {
      if (!store.isCurrentSession(actor)) return;
      final existing = store.cart
          .where(
            (line) =>
                line.product.id == widget.product.id &&
                line.variant == selected.name,
          )
          .fold(0, (sum, line) => sum + line.quantity);
      if (quantity + existing > selected.stock)
        throw const RepositoryException(
          'Số lượng vượt quá số sản phẩm còn lại.',
        );
      final product = Product.snapshot(widget.product, image: selected.imageUrl)
        ..oldPrice = selected.oldPrice
        ..price = selected.price
        ..stock = selected.stock;
      if (store.signedIn) {
        await ApiCart.of(store).add(product, quantity, selected.name);
      } else {
        store.addToCart(product, quantity, selected.name);
      }
      if (!mounted || !store.isCurrentSession(actor)) return;
      toast(context, 'Đã thêm sản phẩm vào giỏ hàng.');
    } catch (e) {
      if (mounted && store.isCurrentSession(actor))
        toast(context, e.toString());
    } finally {
      if (mounted) setState(() => choosingVariant = false);
    }
  }

  Future<void> chooseVariant() async {
    if (choosingVariant) return;
    choosingVariant = true;
    final store = CustomerScope.of(context);
    final product = widget.product;
    try {
      final selected = await showModalBottomSheet<MerinoSelection>(
        context: context,
        isScrollControlled: true,
        backgroundColor: const Color(0xFFF7F2E8),
        barrierColor: const Color(0x59000000),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .94,
        ),
        builder: (_) => MerinoVariantSheet(
          product: product,
          initial: MerinoSelection(color, size, quantity),
          existingQuantity: (variant) => store.cart
              .where(
                (line) =>
                    line.product.id == product.id && line.variant == variant,
              )
              .fold(0, (sum, line) => sum + line.quantity),
          onConfirm: (selection) {
            if (store.isSubmittingCod || !product.published) return false;
            store.addToCart(product, selection.quantity, selection.variant);
            return true;
          },
        ),
      );
      if (!mounted || selected == null) return;
      setState(() {
        color = selected.color;
        size = selected.size;
        quantity = selected.quantity;
      });
      toast(context, 'Đã thêm sản phẩm vào giỏ hàng.');
    } finally {
      choosingVariant = false;
    }
  }

  Future<void> add() async {
    final store = CustomerScope.of(context);
    if (store.repository is! MockLenlabRepository) {
      await addApiVariant();
      return;
    }
    final variant = widget.product.id == 'merino'
        ? '$color · $size'
        : store.repository is MockLenlabRepository
        ? widget.product.detail
        : 'Tiêu chuẩn';
    final existing = store.cart
        .where(
          (line) =>
              line.product.id == widget.product.id && line.variant == variant,
        )
        .fold(0, (n, line) => n + line.quantity);
    if (quantity + existing > widget.product.stock) {
      toast(context, 'Số lượng trong giỏ vượt tồn kho hiện có.');
      return;
    }
    try {
      if (store.repository is MockLenlabRepository || !store.signedIn) {
        store.addToCart(widget.product, quantity, variant);
      } else {
        await ApiCart.of(store).add(widget.product, quantity, variant);
      }
      if (mounted) toast(context, 'Đã thêm sản phẩm vào giỏ hàng.');
    } catch (e) {
      if (mounted)
        toast(
          context,
          e is RepositoryException
              ? e.message
              : 'Không thể thêm sản phẩm vào giỏ hàng.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = CustomerScope.of(context);
    final p = widget.product;
    final apiMode = store.repository is! MockLenlabRepository;
    final stock = apiMode ? selectedApiVariant?.stock ?? 0 : p.stock;
    final reviews = store.reviewsFor(p.id);
    return Scaffold(
      backgroundColor: P2.cream,
      bottomNavigationBar: apiMode
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          fixedSize: const Size.fromHeight(48),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          visualDensity: VisualDensity.standard,
                          shape: const StadiumBorder(),
                          alignment: Alignment.center,
                        ),
                        onPressed: choosingVariant || p.stock <= 0
                            ? null
                            : () => pick(),
                        child: const Text('Thêm vào giỏ'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          fixedSize: const Size.fromHeight(48),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          visualDensity: VisualDensity.standard,
                          shape: const StadiumBorder(),
                          alignment: Alignment.center,
                          backgroundColor: P2.brown,
                        ),
                        onPressed: choosingVariant || p.stock <= 0
                            ? null
                            : () => pick(buy: true),
                        child: Text(p.stock <= 0 ? 'Hết hàng' : 'Mua ngay'),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : DetailActionBar(
              quantity: quantity,
              loading: apiMode && choosingVariant,
              soldOut: stock <= 0,
              onMinus: !choosingVariant && quantity > 1
                  ? () => setState(() => quantity--)
                  : null,
              onPlus: !choosingVariant && quantity < stock
                  ? () => setState(() => quantity++)
                  : null,
              onAdd: !choosingVariant && stock > 0
                  ? (!apiMode && p.id == 'merino' ? chooseVariant : add)
                  : null,
            ),
      body: Stack(
        children: [
          SingleChildScrollView(
            key: const ValueKey('merino-scroll'),
            child: Column(
              children: [
                Stack(
                  children: [
                    AspectRatio(
                      aspectRatio: 390 / 480,
                      child: p.images.isEmpty
                          ? P2Asset(p.image, label: p.name)
                          : PageView(
                              children: [
                                for (final image in p.images)
                                  P2Asset(image, label: p.name),
                              ],
                              onPageChanged: (index) =>
                                  setState(() => imageIndex = index),
                            ),
                    ),
                    if (CustomerScope.of(context).repository
                        is MockLenlabRepository)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 32,
                        child: Center(
                          child: TextButton(
                            onPressed: () =>
                                missingSpec(context, 'Ảnh bổ sung sản phẩm'),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (int i = 0; i < 4; i++)
                                  Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    width: i == 0 ? 24 : 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: i == 0 ? 1 : .5,
                                      ),
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (CustomerScope.of(context).repository
                            is! MockLenlabRepository &&
                        p.images.length > 1)
                      Positioned(
                        right: 16,
                        bottom: 40,
                        child: Chip(
                          label: Text('${imageIndex + 1}/${p.images.length}'),
                        ),
                      ),
                  ],
                ),
                Transform.translate(
                  offset: const Offset(0, -32),
                  child: Container(
                    key: const ValueKey('merino-sheet'),
                    padding: const EdgeInsets.fromLTRB(24, 32, 24, 0),
                    decoration: const BoxDecoration(
                      color: P2.cream,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(32),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 0,
                          child: OverflowBox(
                            maxHeight: 4,
                            child: Transform.translate(
                              offset: const Offset(0, -18),
                              child: Container(
                                width: 48,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: .1),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                p.name,
                                style: detailSerif(
                                  24,
                                  weight: FontWeight.w700,
                                  height: 1.25,
                                ).copyWith(letterSpacing: -.6),
                              ),
                            ),
                            if (reviews.reviews.isNotEmpty)
                              const SizedBox(width: 8),
                            if (reviews.reviews.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: .05),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Row(
                                  children: [
                                    detailAsset(
                                      'imgContainer3',
                                      13.333,
                                      12.667,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      reviews.average.toStringAsFixed(1),
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${apiMode && selectedApiVariant == null && p.variants.where((v) => v.stock > 0).map((v) => v.price).toSet().length > 1 ? 'Từ ' : ''}${money(apiMode ? selectedApiVariant?.price ?? p.price : p.price).replaceAll('đ', '₫')}',
                              style: const TextStyle(
                                fontSize: 24,
                                height: 32 / 24,
                                fontWeight: FontWeight.w700,
                                color: Color(0xCC080808),
                              ),
                            ),
                            if ((apiMode
                                    ? (selectedApiVariant == null
                                          ? p.oldPrice
                                          : selectedApiVariant!.oldPrice)
                                    : p.oldPrice)
                                case final oldPrice?)
                              Text(
                                money(oldPrice).replaceAll('đ', '₫'),
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: detailText,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                            if (p.id == 'merino')
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0x249B4B3E),
                                  border: Border.all(
                                    color: const Color(0x4D9B4B3E),
                                  ),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text('Bền vững', style: detailSerif(12)),
                              ),
                          ],
                        ),
                        if (apiMode)
                          const SizedBox(height: 16)
                        else ...[
                          const SizedBox(height: 24),
                          const Divider(color: Color(0x0DFFFFFF), height: 1),
                          const SizedBox(height: 24),
                        ],
                        if (!apiMode && p.id == 'merino') ...[
                          Text(
                            'Màu sắc',
                            style: detailSerif(14, color: Colors.black),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            children: [
                              for (final choice in [
                                ('Kem', const Color(0xFFD2B48C)),
                                ('Nâu', const Color(0xFF8B4513)),
                                ('Xám', const Color(0xFFA9A9A9)),
                              ])
                                Semantics(
                                  selected: color == choice.$1,
                                  button: true,
                                  child: Tooltip(
                                    message: choice.$1,
                                    child: InkWell(
                                      onTap: () =>
                                          setState(() => color = choice.$1),
                                      borderRadius: BorderRadius.circular(99),
                                      child: SizedBox(
                                        width: 44,
                                        height: 44,
                                        child: Center(
                                          child: Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              color: choice.$2,
                                              shape: BoxShape.circle,
                                              border: color == choice.$1
                                                  ? Border.all(
                                                      color: Colors.white,
                                                      width: 2,
                                                    )
                                                  : null,
                                              boxShadow: color == choice.$1
                                                  ? const [
                                                      BoxShadow(
                                                        color: Color(
                                                          0xFF181411,
                                                        ),
                                                        spreadRadius: 2,
                                                      ),
                                                      BoxShadow(
                                                        color: detailOrange,
                                                        spreadRadius: 4,
                                                      ),
                                                    ]
                                                  : null,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Kích thước',
                                  style: detailSerif(14, color: Colors.black),
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    Navigator.pushNamed(context, '/size-guide'),
                                child: const Text(
                                  'Hướng dẫn đo',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: detailText,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              for (final value in ['180cm', '200cm'])
                                Semantics(
                                  selected: value == size,
                                  child: OutlinedButton(
                                    onPressed: () =>
                                        setState(() => size = value),
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: value == size
                                          ? detailOrange
                                          : Colors.transparent,
                                      foregroundColor: detailText,
                                      side: BorderSide(
                                        color: value == size
                                            ? Colors.transparent
                                            : Colors.white,
                                      ),
                                      minimumSize: const Size(92, 44),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 24,
                                      ),
                                    ),
                                    child: Text(value),
                                  ),
                                ),
                            ],
                          ),
                        ],
                        if (apiMode &&
                            (p.variants.length > 1 ||
                                p.variants.firstOrNull?.label != 'Tiêu chuẩn'))
                          Material(
                            color: const Color(0x0A704937),
                            borderRadius: BorderRadius.circular(14),
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              title: Text(
                                selectedApiVariant?.label ?? 'Chọn phân loại',
                              ),
                              subtitle: Text(
                                selectedApiVariant == null
                                    ? '${p.variants.length} lựa chọn'
                                    : 'Số lượng $quantity · Còn ${selectedApiVariant!.stock} sản phẩm',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: choosingVariant ? null : () => pick(),
                            ),
                          ),
                        if (!apiMode && p.id != 'merino' && p.detail.isNotEmpty)
                          Text(p.detail, style: detailSerif(14)),
                        SizedBox(height: apiMode ? 20 : 32),
                        const Text(
                          'Mô tả sản phẩm',
                          style: TextStyle(
                            fontSize: 18,
                            height: 28 / 18,
                            color: Colors.black,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          p.description.isEmpty
                              ? 'Sản phẩm len thủ công từ LENLAB.'
                              : p.description,
                          textAlign: TextAlign.justify,
                          maxLines: expanded ? null : 7,
                          overflow: expanded
                              ? TextOverflow.visible
                              : TextOverflow.ellipsis,
                          style: detailSerif(
                            16,
                            weight: FontWeight.w400,
                            height: 26 / 16,
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() => expanded = !expanded),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            alignment: Alignment.centerLeft,
                          ),
                          child: Text(
                            expanded ? 'Thu gọn' : 'Xem thêm...',
                            style: const TextStyle(
                              color: detailText,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        const Divider(color: Color(0x0DFFFFFF), height: 1),
                        const SizedBox(height: 24),
                        DetailReviews(product: p),
                        const SizedBox(height: 32),
                        DetailRelated(productId: p.id),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
              child: Row(
                children: [
                  const HeaderBackButton(round: true),
                  const Spacer(),
                  FavoriteButton(productId: p.id),
                  const SizedBox(width: 8),
                  DetailOverlayButton(
                    label: 'Giỏ hàng',
                    asset: 'cart',
                    width: 16,
                    height: 20,
                    badge: store.cartCount > 0,
                    onPressed: () => go(context, '/cart'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
