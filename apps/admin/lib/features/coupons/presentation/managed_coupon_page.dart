import 'package:flutter/material.dart';

import '../../../app/admin_scope.dart';
import '../data/admin_coupon_fields.dart';
import '../data/admin_fixed_coupon_source.dart';
import '../data/admin_percentage_coupon_source.dart';
import '../data/admin_voucher_source.dart';
import 'coupon_example_page.dart';
import 'widgets/coupon_sections.dart';
import 'widgets/coupon_styles.dart';

class ManagedCouponPage<T extends AdminCouponFields> extends StatefulWidget {
  const ManagedCouponPage({
    super.key,
    required this.source,
    required this.memory,
    this.onMenu,
  });
  final AdminCouponSource<T> source;
  final MockAdminVoucherSource memory;
  final VoidCallback? onMenu;
  @override
  State<ManagedCouponPage<T>> createState() => _ManagedCouponPageState<T>();
}

class _ManagedCouponPageState<T extends AdminCouponFields>
    extends State<ManagedCouponPage<T>> {
  final fields = {
    for (final key in [
      'code',
      'value',
      'cap',
      'minimum',
      'quantity',
      'start',
      'end',
    ])
      key: TextEditingController(),
  };
  AdminVoucherRecord? editing;
  bool initialized = false;
  int? generation;
  String? feedback;
  @override
  void initState() {
    super.initState();
    widget.memory.addListener(changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    generation ??= AdminScope.of(context).generation;
  }

  void changed() {
    if (mounted) setState(() {});
  }

  bool get canAct =>
      mounted &&
      ModalRoute.of(context)?.isCurrent == true &&
      AdminScope.of(context).signedIn &&
      !AdminScope.of(context).busy &&
      generation == AdminScope.of(context).generation;
  @override
  void dispose() {
    widget.memory.removeListener(changed);
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  void fill(AdminCouponFields f) {
    fields['code']!.text = f.code ?? '';
    fields['value']!.text =
        (f is AdminFixedCoupon
                ? f.amount
                : (f as AdminPercentageCoupon).percentage)
            ?.toString() ??
        '';
    fields['cap']!.text = f is AdminPercentageCoupon
        ? f.maximumDiscount?.toString() ?? ''
        : '';
    fields['minimum']!.text = f.minimumOrder?.toString() ?? '';
    fields['quantity']!.text = f.quantityLimit?.toString() ?? '';
    fields['start']!.text = f.startDateLabel ?? '';
    fields['end']!.text = f.expiryDateLabel ?? '';
  }

  String? text(String key) =>
      fields[key]!.text.trim().isEmpty ? null : fields[key]!.text.trim();
  int? number(String key) {
    final value = text(key);
    if (value == null) return null;
    if (!RegExp(r'^\d+$').hasMatch(value) || int.tryParse(value) == null) {
      throw ArgumentError('Ô $key cần số nguyên không âm.');
    }
    return int.parse(value);
  }

  void save() {
    if (!canAct) return;
    if (!initialized) {
      setState(() => feedback = 'Chờ dữ liệu form tải xong hoặc thử lại.');
      return;
    }
    try {
      final AdminCouponFields value = T == AdminFixedCoupon
          ? AdminFixedCoupon(
              code: text('code'),
              amount: number('value'),
              minimumOrder: number('minimum'),
              quantityLimit: number('quantity'),
              startDateLabel: text('start'),
              expiryDateLabel: text('end'),
            )
          : AdminPercentageCoupon(
              code: text('code'),
              percentage: number('value'),
              maximumDiscount: number('cap'),
              minimumOrder: number('minimum'),
              quantityLimit: number('quantity'),
              startDateLabel: text('start'),
              expiryDateLabel: text('end'),
            );
      final saved = widget.memory.save(
        value,
        id: editing?.id,
        expectedVersion: editing?.version,
      );
      setState(() {
        editing = saved;
        feedback = 'Đã lưu nháp ${saved.id} trong Admin mock.';
      });
    } catch (e) {
      setState(() => feedback = '$e');
    }
  }

  void publish(AdminVoucherRecord record) {
    if (!canAct) return;
    try {
      final next = record.publication == AdminVoucherPublication.published
          ? AdminVoucherPublication.hidden
          : AdminVoucherPublication.published;
      widget.memory.publication(record.id, record.version, next);
      setState(() {
        if (editing?.id == record.id) editing = null;
        feedback = 'Đã cập nhật trạng thái Admin mock.';
      });
    } catch (e) {
      setState(() => feedback = '$e');
    }
  }

  @override
  Widget build(BuildContext context) => CouponExamplePage<T>(
    source: widget.source,
    onMenu: widget.onMenu,
    onSave: save,
    sections: (example) {
      if (!initialized) {
        fill(example);
        initialized = true;
      }
      return CouponSections(example: example, controllers: fields);
    },
    management: couponCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (feedback != null)
            Semantics(liveRegion: true, child: Text(feedback!)),
          TextButton(
            onPressed: () {
              if (!canAct) return;
              setState(() {
                editing = null;
                for (final c in fields.values) {
                  c.clear();
                }
                feedback = null;
              });
            },
            child: const Text('Tạo bản nháp khác'),
          ),
          const Text(
            'Voucher đã lưu trong phiên Admin',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          if (widget.memory.items.isEmpty) const Text('Chưa có voucher đã lưu'),
          for (final record in widget.memory.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${record.id} • ${record.fields.code ?? 'Không có code'} • ${record.fields is AdminFixedCoupon ? 'Fixed' : 'Percentage'} • ${record.publication.name}',
                  ),
                  TextButton(
                    onPressed:
                        record.publication == AdminVoucherPublication.draft
                        ? () {
                            if (!canAct) return;
                            if ((record.fields is AdminFixedCoupon) !=
                                (T == AdminFixedCoupon)) {
                              setState(
                                () => feedback = 'Mở đúng tab loại voucher để sửa bản nháp này.',
                              );
                              return;
                            }
                            setState(() {
                              editing = record;
                              fill(record.fields);
                              feedback = 'Đang sửa ${record.id}';
                            });
                          }
                        : null,
                    child: const Text('Sửa nháp'),
                  ),
                  OutlinedButton(
                    onPressed: () => publish(record),
                    child: Text(
                      record.publication == AdminVoucherPublication.published
                          ? 'Unpublish'
                          : 'Publish',
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
