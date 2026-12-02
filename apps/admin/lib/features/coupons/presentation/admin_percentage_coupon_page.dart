import 'package:flutter/material.dart';

import '../data/admin_percentage_coupon_source.dart';
import 'coupon_example_page.dart';
import 'widgets/coupon_sections.dart';
import '../data/admin_voucher_source.dart';
import 'managed_coupon_page.dart';

class AdminPercentageCouponPage extends StatelessWidget {
  const AdminPercentageCouponPage({
    super.key,
    this.source,
    this.onMenu,
    this.memory,
  });
  final MockAdminVoucherSource? memory;
  final AdminPercentageCouponSource? source;
  final VoidCallback? onMenu;
  static final _defaultSource = MockAdminPercentageCouponSource();

  @override
  Widget build(BuildContext context) => memory != null
      ? ManagedCouponPage<AdminPercentageCoupon>(
          source: source ?? _defaultSource,
          memory: memory!,
          onMenu: onMenu,
        )
      : CouponExamplePage<AdminPercentageCoupon>(
          source: source ?? _defaultSource,
          onMenu: onMenu,
          sections: (example) => CouponSections(example: example),
        );
}
