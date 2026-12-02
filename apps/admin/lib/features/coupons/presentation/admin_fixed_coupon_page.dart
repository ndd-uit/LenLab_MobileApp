import 'package:flutter/material.dart';

import '../data/admin_fixed_coupon_source.dart';
import 'coupon_example_page.dart';
import 'widgets/coupon_sections.dart';
import '../data/admin_voucher_source.dart';
import 'managed_coupon_page.dart';

class AdminFixedCouponPage extends StatelessWidget {
  const AdminFixedCouponPage({
    super.key,
    this.source,
    this.onMenu,
    this.memory,
  });
  final MockAdminVoucherSource? memory;
  final AdminFixedCouponSource? source;
  final VoidCallback? onMenu;
  static final _defaultSource = MockAdminFixedCouponSource();

  @override
  Widget build(BuildContext context) => memory != null
      ? ManagedCouponPage<AdminFixedCoupon>(
          source: source ?? _defaultSource,
          memory: memory!,
          onMenu: onMenu,
        )
      : CouponExamplePage<AdminFixedCoupon>(
          source: source ?? _defaultSource,
          onMenu: onMenu,
          sections: (example) => CouponSections(example: example),
        );
}
