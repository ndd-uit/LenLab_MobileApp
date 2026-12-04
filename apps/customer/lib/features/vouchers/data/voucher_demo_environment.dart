import 'package:lenlab_shared/lenlab_shared.dart';

import 'customer_voucher_services.dart';
import 'voucher_source.dart';

/// Approved technical demo clock, not the device clock or a quote TTL.
DateTime voucherDemoClock() => DateTime.utc(2026, 11, 7);

/// R4 demo-only data approved by the project owner. Never replace P2 fixtures
/// or use these values as defaults/fallbacks in a future API adapter.
final List<PublicVoucherCampaign> voucherDemoCampaigns = List.unmodifiable([
  PublicVoucherCampaign(
    id: 'demo-q-fixed',
    version: 1,
    publication: VoucherPublication.published,
    kind: WalletVoucherKind.discount,
    label: 'DEMO 10K',
    title: 'Giảm 10.000đ',
    description: 'Đơn từ 0đ.',
    expiry: '08/11/2026',
    rules: _rule(VoucherRuleType.itemsFixed, fixed: 10000),
  ),
  PublicVoucherCampaign(
    id: 'demo-q-percent',
    version: 1,
    publication: VoucherPublication.published,
    kind: WalletVoucherKind.discount,
    label: 'DEMO %',
    title: 'Giảm 33,33%',
    description: 'Tối đa 5.000đ. Đơn từ 0đ.',
    expiry: '08/11/2026',
    rules: _rule(VoucherRuleType.itemsPercentage, rate: 3333, cap: 5000),
  ),
  PublicVoucherCampaign(
    id: 'demo-q-ship-capped',
    version: 1,
    publication: VoucherPublication.published,
    kind: WalletVoucherKind.shipping,
    label: 'DEMO SHIP',
    title: 'Giảm phí ship',
    description: 'Giảm tối đa 10.000đ. Đơn từ 0đ; phí còn lại vẫn thanh toán.',
    expiry: '08/11/2026',
    rules: _rule(VoucherRuleType.shippingDiscountCapped, shipping: 10000),
  ),
]);

VoucherRules _rule(
  VoucherRuleType type, {
  int? fixed,
  int? rate,
  int? cap,
  int? shipping,
}) => VoucherRules(
  type: type,
  minimumVnd: 0,
  startsAt: voucherDemoClock(),
  endsAt: voucherDemoClock().add(const Duration(days: 1)),
  globalLimit: const VoucherLimit.unlimited(),
  perCustomerLimit: const VoucherLimit.unlimited(),
  fixedAmountVnd: fixed,
  rateBps: rate,
  maxDiscountVnd: cap,
  shippingDiscountVnd: shipping,
);

/// Owns one RAM Store and one shared fee provider. No login, cart insertion,
/// coupon assignment, quota mutation or order creation on startup.
class VoucherDemoEnvironment {
  VoucherDemoEnvironment({
    LenlabRepository? repository,
    CustomerAuthSource? authSource,
  }) {
    store = LenlabStore(
      repository: repository,
      authSource: authSource,
      voucherClock: voucherDemoClock,
    );
    shipping = MockShippingPreviewSource(
      store,
      clock: voucherDemoClock,
      loader: (context) async => ShippingPreview.ready(
        contextKey: context.key,
        session: context.session,
        grossShippingFeeVnd: 17000,
        eligibleShippingFeeVnd: 12000,
        sourceVersion: 1,
      ),
    );
    services = CustomerVoucherServices(
      store,
      campaigns: MockPublicCampaignSource(
        store,
        campaigns: voucherDemoCampaigns,
      ),
      usage: MockCustomerVoucherUsageSource(store, usage: const []),
      shipping: shipping,
      clock: voucherDemoClock,
    );
  }

  late final LenlabStore store;
  late final MockShippingPreviewSource shipping;
  late final CustomerVoucherServices services;
}
