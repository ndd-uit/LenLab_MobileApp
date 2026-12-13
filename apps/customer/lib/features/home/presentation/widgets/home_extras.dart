import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../../app/customer_scope.dart';
import '../../../../app/navigation.dart';
import '../../../../shared/data/recent_products.dart';
import '../../../../shared/widgets/catalog_products.dart';
import '../../../catalog/presentation/widgets/catalog_strip.dart';
import '../../../vouchers/data/api_voucher_source.dart';
import '../../../vouchers/data/voucher_source.dart';
import '../../../vouchers/presentation/widgets/voucher_card_layout.dart';
import 'home_section_heading.dart';

class HomeOffers extends StatefulWidget {
  const HomeOffers({super.key});

  @override
  HomeOffersState createState() => HomeOffersState();
}

class HomeOffersState extends State<HomeOffers> {
  CustomerSessionStamp? session;
  WalletVoucher? offer;
  int request = 0;
  bool active = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = CustomerScope.of(context);
    final visible = ModalRoute.isCurrentOf(context) ?? true;
    final changed = session == null || !store.isCurrentSession(session!);
    if (changed) {
      session = store.captureSession();
      offer = null;
    }
    if (visible && (changed || !active)) reload();
    active = visible;
  }

  Future<void> reload() async {
    final store = CustomerScope.of(context);
    final stamp = store.captureSession();
    final token = ++request;
    WalletVoucher? next;
    try {
      final offers = await ApiVoucherSource(store).load(offersOnly: true);
      next = offers.firstOrNull;
    } catch (_) {
      // Optional promotion. Leave the catalog usable when the wallet is offline.
    }
    if (mounted && token == request && store.isCurrentSession(stamp)) {
      setState(() => offer = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final voucher = offer;
    if (voucher == null) return const SizedBox.shrink();
    return HomeOfferTicket(voucher: voucher);
  }
}

class HomeOfferTicket extends StatelessWidget {
  const HomeOfferTicket({super.key, required this.voucher});
  final WalletVoucher voucher;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      children: [
        const HomeSectionHeading('Ưu đãi', route: '/vouchers'),
        Material(
          color: P2.rose.withValues(alpha: .32),
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => go(context, '/vouchers'),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Container(
                    width: 92,
                    color: P2.rose,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 14,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.confirmation_number_outlined,
                          color: P2.ink,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          voucher.label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: P2.ink,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            voucher.title,
                            style: const TextStyle(
                              fontSize: 16,
                              color: P2.ink,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            voucher.description,
                            style: const TextStyle(
                              fontSize: 13,
                              color: P2.brown,
                            ),
                          ),
                          Text(
                            voucherExpiryLabel(voucher.expiry),
                            style: const TextStyle(
                              fontSize: 12,
                              color: P2.brown,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class HomeAssistant extends StatelessWidget {
  const HomeAssistant({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Material(
      color: P2.rose.withValues(alpha: .38),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => go(context, '/chat'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const CircleAvatar(
                backgroundColor: P2.cream,
                child: Icon(Icons.chat_bubble_outline, color: P2.ink),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Trợ lý LENLAB',
                      style: P2.serif(
                        18,
                        color: P2.green,
                        weight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Nhắn mình để chọn quà theo sở thích và ngân sách nhé!',
                      style: TextStyle(color: P2.brown, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: P2.brown),
            ],
          ),
        ),
      ),
    ),
  );
}

class HomeRecentProducts extends StatelessWidget {
  const HomeRecentProducts({super.key, required this.products});
  final List<Product> products;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<String>>(
    valueListenable: RecentProducts.of(CustomerScope.of(context)),
    builder: (context, ids, _) {
      final recent = [for (final id in ids) ?purchasableProduct(products, id)];
      if (recent.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sản phẩm vừa xem',
              style: P2
                  .serif(20, color: P2.green, weight: FontWeight.w700)
                  .copyWith(letterSpacing: -.6),
            ),
            const SizedBox(height: 12),
            CatalogStrip(
              key: ValueKey(recent.first.id),
              products: recent,
              prefix: 'recent',
            ),
          ],
        ),
      );
    },
  );
}
