import 'package:flutter/material.dart';

import '../../../../app/admin_destination.dart';
import 'coupon_styles.dart';
import '../../../../shared/widgets/admin_list_styles.dart';

void backToCouponParent(BuildContext context) {
  final navigator = Navigator.of(context);
  final parent = AdminDestination.dashboard.path;
  var foundParent = false;
  // Reuse the existing overview without leaving voucher routes underneath it.
  navigator.popUntil((route) {
    foundParent = route.settings.name == parent;
    return foundParent || route.isFirst;
  });
  // A direct entry may have no parent in its navigation stack.
  if (!foundParent) navigator.pushReplacementNamed(parent);
}

class CouponHeader extends StatelessWidget {
  const CouponHeader({super.key, this.onMenu});
  final VoidCallback? onMenu;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 64),
    padding: adminHeaderPadding,
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: couponBorder)),
    ),
    child: Row(
      children: [
        if (onMenu != null)
          IconButton(
            tooltip: 'Mở menu quản trị',
            onPressed: onMenu,
            icon: const Icon(Icons.menu, color: couponInk),
          ),
        const Expanded(
          child: Text('Quản lý mã giảm giá', style: adminPageTitleStyle),
        ),
      ],
    ),
  );
}

class CouponFooter extends StatelessWidget {
  const CouponFooter({
    super.key,
    this.onSave,
    this.onCancel,
    this.live = false,
    this.busy = false,
  });
  final VoidCallback? onSave;
  final VoidCallback? onCancel;
  final bool live;
  final bool busy;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border.fromBorderSide(BorderSide(color: couponBorder)),
      borderRadius: BorderRadius.all(Radius.circular(16)),
    ),
    child: Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 896),
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 12,
            runSpacing: 12,
            children: [
              OutlinedButton(
                key: const ValueKey('coupon-cancel'),
                onPressed: busy
                    ? null
                    : onCancel ?? () => backToCouponParent(context),
                style: OutlinedButton.styleFrom(
                  foregroundColor: couponLabelInk,
                  minimumSize: const Size(0, adminControlSize),
                  side: const BorderSide(color: Color(0xFFCBD5E1)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Hủy bỏ',
                  style: TextStyle(fontSize: 14, height: 20 / 14),
                ),
              ),
              Tooltip(
                message: live
                    ? 'Lưu bản nháp; công bố riêng để khách sử dụng'
                    : onSave == null
                    ? 'Lưu nháp chưa triển khai trong bản chỉ đọc'
                    : 'Lưu voucher nháp trong Admin mock',
                child: FilledButton.icon(
                  key: const ValueKey('coupon-draft'),
                  onPressed: busy ? null : onSave,
                  style: couponButtonStyle(create: true),
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined, size: 18),
                  label: Text(
                    busy ? 'Đang xử lý…' : 'Lưu nháp',
                    style: const TextStyle(fontSize: 14, height: 20 / 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
