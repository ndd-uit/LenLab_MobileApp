import 'package:lenlab_shared/lenlab_shared.dart';

import '../../checkout/data/mock_checkout_quote_source.dart';
import 'voucher_eligibility_source.dart';
import 'voucher_source.dart';

/// One explicitly injected mock environment. No global registration or seeds.
/// Construct the Store with the same voucher clock as this environment.
class CustomerVoucherServices {
  CustomerVoucherServices(
    this.store, {
    required this.campaigns,
    required this.usage,
    required this.shipping,
    required this.clock,
  }) {
    wallet = MockVoucherSource(
      store,
      publicSource: campaigns,
      usageSource: usage,
    );
    eligibility = MockVoucherEligibilitySource(
      store,
      publicSource: campaigns,
      usageSource: usage,
      shippingSource: shipping,
      clock: clock,
    );
    quote = MockCheckoutQuoteSource(
      store,
      campaigns: campaigns,
      usage: usage,
      shippingSource: shipping,
      clock: clock,
    );
  }

  final LenlabStore store;
  final PublicCampaignSource campaigns;
  final CustomerVoucherUsageSource usage;
  final ShippingPreviewSource shipping;
  final DateTime Function() clock;
  late final MockVoucherSource wallet;
  late final MockVoucherEligibilitySource eligibility;
  late final MockCheckoutQuoteSource quote;
}
