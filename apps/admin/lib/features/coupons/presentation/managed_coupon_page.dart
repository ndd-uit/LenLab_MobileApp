import 'package:flutter/material.dart';

import '../../../app/admin_scope.dart';
import '../../../shared/widgets/admin_filtered_list.dart';
import '../../../shared/widgets/admin_form_error.dart';
import '../data/admin_coupon_fields.dart';
import '../data/admin_fixed_coupon_source.dart';
import '../data/admin_percentage_coupon_source.dart';
import '../data/admin_voucher_source.dart';
import '../data/api_admin_voucher_source.dart';
import 'coupon_example_page.dart';
import 'widgets/coupon_sections.dart';
import 'widgets/coupon_styles.dart';
import '../../../shared/widgets/admin_list_pagination.dart';
import '../../../shared/widgets/admin_list_styles.dart';
import 'widgets/coupon_readonly_field.dart';

part 'voucher_management_view.dart';
part 'voucher_management_components.dart';

class ManagedCouponPage<T extends AdminCouponFields> extends StatefulWidget {
  const ManagedCouponPage({
    super.key,
    required this.source,
    required this.memory,
    this.onMenu,
    this.editorOnly = false,
    this.initialRecord,
  });
  final AdminCouponSource<T> source;
  final AdminVoucherSource memory;
  final VoidCallback? onMenu;
  final bool editorOnly;
  final AdminVoucherRecord? initialRecord;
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
  bool busy = false;
  String query = '', statusFilter = 'all';
  int page = 1;
  Map<String, String> cleanFields = {};
  Map<String, String> fieldSnapshot() => {
    for (final entry in fields.entries) entry.key: entry.value.text,
  };
  bool get hasUnsavedChanges => fields.entries.any(
    (entry) => entry.value.text != (cleanFields[entry.key] ?? ''),
  );

  Future<bool> canLeave() async {
    if (!canAct || busy) return false;
    if (!hasUnsavedChanges) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        titlePadding: adminDialogTitlePadding,
        contentPadding: adminDialogContentPadding,
        actionsPadding: adminDialogActionsPadding,
        title: const Text('Bỏ thay đổi chưa lưu?'),
        content: const Text('Nội dung voucher đang nhập chưa được lưu nháp.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Tiếp tục chỉnh sửa'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Bỏ thay đổi'),
          ),
        ],
      ),
    );
    return discard == true && canAct && !busy;
  }

  final scrollController = ScrollController();
  void showForm() {
    if (scrollController.hasClients) {
      scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  bool get live => widget.memory is ApiAdminVoucherSource;
  @override
  void initState() {
    super.initState();
    widget.memory.addListener(changed);
    if (widget.editorOnly) {
      initialized = true;
      editing = widget.initialRecord;
      if (editing != null) fill(editing!.fields);
      for (final controller in fields.values) {
        controller.addListener(changed);
      }
    } else if (live) {
      WidgetsBinding.instance.addPostFrameCallback((_) => refresh());
    }
  }

  Future<void> refresh() async {
    if (!canAct || busy) return;
    setState(() => busy = true);
    try {
      await widget.memory.load();
    } catch (error) {
      if (canAct) setState(() => feedback = adminFormError(error));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    generation ??= AdminScope.of(context).generation;
  }

  void changed() {
    if (mounted) setState(() {});
  }

  void updateView(VoidCallback change) {
    if (mounted) setState(change);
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
    scrollController.dispose();
    for (final c in fields.values) {
      c.removeListener(changed);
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
    cleanFields = fieldSnapshot();
  }

  String? text(String key) =>
      fields[key]!.text.trim().isEmpty ? null : fields[key]!.text.trim();

  Future<void> pickDate(String key) async {
    if (!canAct || busy) return;
    final parsed = MockAdminVoucherSource.date(text(key));
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    final initial = parsed ?? now;
    final picked = await showDatePicker(
      context: context,
      locale: const Locale('vi'),
      initialDate: DateTime(
        initial.year.clamp(1900, 2200),
        initial.month,
        initial.day,
      ),
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
      helpText: key == 'start' ? 'Chọn ngày bắt đầu' : 'Chọn ngày hết hạn',
      cancelText: 'Hủy',
      confirmText: 'Chọn',
      fieldLabelText: 'Ngày áp dụng',
      fieldHintText: 'dd/mm/yyyy',
      errorFormatText: 'Vui lòng nhập ngày hợp lệ.',
      errorInvalidText: 'Ngày nằm ngoài khoảng cho phép.',
    );
    if (picked == null || !canAct || busy) return;
    setState(() {
      fields[key]!.text =
          '${picked.day.toString().padLeft(2, '0')}/${picked.month.toString().padLeft(2, '0')}/${picked.year}';
      feedback = null;
    });
  }

  int? number(String key) {
    final value = text(key);
    if (value == null) return null;
    if (!RegExp(r'^\d+$').hasMatch(value) || int.tryParse(value) == null) {
      throw ArgumentError('Ô $key cần số nguyên không âm.');
    }
    return int.parse(value);
  }

  Future<void> save() async {
    if (!canAct || busy) return;
    if (!initialized) {
      setState(() => feedback = 'Chờ dữ liệu form tải xong hoặc thử lại.');
      return;
    }
    var savedSuccessfully = false;
    setState(() => busy = true);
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
      final submittedFields = fieldSnapshot();
      final saved = await widget.memory.save(
        value,
        id: editing?.id,
        expectedVersion: editing?.version,
      );
      if (!canAct) return;
      setState(() {
        editing = saved;
        cleanFields = submittedFields;
        feedback = live
            ? 'Đã lưu bản nháp ${saved.fields.code}.'
            : 'Đã lưu nháp ${saved.id} trong Admin mock.';
      });
      savedSuccessfully = true;
    } catch (e) {
      if (canAct) setState(() => feedback = adminFormError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (savedSuccessfully && mounted && widget.editorOnly) {
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  Future<void> publish(AdminVoucherRecord record) async {
    if (!canAct || busy) return;
    setState(() => busy = true);
    try {
      final next = record.publication == AdminVoucherPublication.published
          ? AdminVoucherPublication.hidden
          : AdminVoucherPublication.published;
      await widget.memory.publication(record.id, record.version, next);
      if (!canAct) return;
      setState(() {
        if (editing?.id == record.id) editing = null;
        feedback = live
            ? (next == AdminVoucherPublication.published
                  ? 'Đã công bố voucher.'
                  : 'Đã ẩn voucher.')
            : 'Đã cập nhật trạng thái Admin mock.';
      });
    } catch (e) {
      if (canAct) setState(() => feedback = adminFormError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> delete(AdminVoucherRecord record) async {
    final source = widget.memory;
    if (!canAct || busy || source is! ApiAdminVoucherSource) return;
    final label = record.fields.code ?? record.id;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        titlePadding: adminDialogTitlePadding,
        contentPadding: adminDialogContentPadding,
        actionsPadding: adminDialogActionsPadding,
        title: const Text('Xóa voucher?'),
        content: Text(
          'Voucher $label sẽ bị xóa khỏi hệ thống. Chỉ xóa được voucher chưa từng dùng.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            child: const Text('Xác nhận xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true ||
        !canAct ||
        busy ||
        !identical(source, widget.memory)) {
      return;
    }
    setState(() {
      busy = true;
      feedback = null;
    });
    try {
      await source.delete(record.id, record.version);
      if (!canAct) return;
      setState(() {
        if (editing?.id == record.id) {
          editing = null;
          for (final field in fields.values) {
            field.clear();
          }
        }
        feedback = 'Đã xóa voucher $label.';
      });
    } catch (error) {
      if (canAct) {
        setState(() => feedback = adminFormError(error));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _newDraftButton() => TextButton(
    onPressed: busy
        ? null
        : () {
            if (!canAct) return;
            setState(() {
              editing = null;
              for (final c in fields.values) {
                c.clear();
              }
              cleanFields = fieldSnapshot();
              feedback = null;
            });
            showForm();
          },
    child: const Text('Tạo bản nháp khác'),
  );

  @override
  Widget build(BuildContext context) => widget.editorOnly
      ? voucherEditor()
      : live
      ? voucherManagement()
      : CouponExamplePage<T>(
          canLeave: canLeave,
          source: widget.source,
          onMenu: widget.onMenu,
          onSave: save,
          live: live,
          busy: busy,
          scrollController: scrollController,
          sections: (example) {
            if (!initialized) {
              if (!live) fill(example);
              initialized = true;
            }
            return CouponSections(
              example: example,
              controllers: fields,
              onPickDate: pickDate,
            );
          },
          management: couponCard(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (feedback != null)
                  Semantics(liveRegion: true, child: Text(feedback!)),
                if (live)
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      Text(
                        'Voucher đã lưu',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _newDraftButton(),
                          IconButton(
                            tooltip: 'Tải lại voucher',
                            onPressed: busy ? null : refresh,
                            icon: const Icon(Icons.refresh),
                          ),
                        ],
                      ),
                    ],
                  )
                else ...[
                  _newDraftButton(),
                  const Text(
                    'Voucher đã lưu trong phiên Admin',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
                if (live && busy) const LinearProgressIndicator(),
                if (!busy && widget.memory.items.isEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: live ? 12 : 0),
                    child: const Text('Chưa có voucher đã lưu'),
                  ),
                for (final record in widget.memory.items) ...[
                  const Divider(height: 16, color: couponBorder),
                  _SavedVoucherTile(
                    key: ValueKey('saved-voucher-${record.id}'),
                    record: record,
                    showUsage: live,
                    actions: Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton(
                          onPressed:
                              !busy &&
                                  record.publication ==
                                      AdminVoucherPublication.draft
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
                                    feedback =
                                        'Đang sửa ${record.fields.code ?? 'voucher không có mã'}.';
                                  });
                                  showForm();
                                }
                              : null,
                          child: const Text('Sửa nháp'),
                        ),
                        OutlinedButton(
                          onPressed: busy ? null : () => publish(record),
                          child: Text(
                            record.publication ==
                                    AdminVoucherPublication.published
                                ? 'Ngừng công bố'
                                : 'Công bố',
                          ),
                        ),
                        if (live)
                          IconButton(
                            key: ValueKey('delete-voucher-${record.id}'),
                            tooltip: 'Xóa voucher',
                            onPressed: busy ? null : () => delete(record),
                            color: Theme.of(context).colorScheme.error,
                            icon: const Icon(Icons.delete_outline),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
}

class _SavedVoucherTile extends StatelessWidget {
  const _SavedVoucherTile({
    super.key,
    required this.record,
    required this.showUsage,
    required this.actions,
  });

  final AdminVoucherRecord record;
  final bool showUsage;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final fields = record.fields;
    final discount = switch (fields) {
      AdminFixedCoupon(:final amount?) => 'Giảm ${couponNumber(amount)}đ',
      AdminPercentageCoupon(:final percentage?) => 'Giảm $percentage%',
      AdminFixedCoupon() => 'Giảm tiền cố định',
      _ => 'Giảm theo phần trăm',
    };
    final status = switch (record.publication) {
      AdminVoucherPublication.draft => 'Bản nháp',
      AdminVoucherPublication.published => 'Đã công bố',
      AdminVoucherPublication.hidden => 'Ngừng công bố',
    };
    final count = record.usedCount;
    final limit = fields.quantityLimit;
    final usage = count == null
        ? 'Chưa có số liệu lượt dùng'
        : limit == null
        ? 'Đã dùng ${couponNumber(count)} lượt'
        : 'Đã dùng ${couponNumber(count)}/${couponNumber(limit)} lượt';
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              fields.code ?? 'Voucher không có mã',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: couponInk,
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: record.publication == AdminVoucherPublication.published
                    ? const Color(0xFFE8F3EB)
                    : couponCanvas,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Text(
                  status,
                  style: const TextStyle(color: couponLabelInk, fontSize: 12),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(discount, style: const TextStyle(color: couponBrown)),
        const SizedBox(height: 4),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(switch ((fields.startDateLabel, fields.expiryDateLabel)) {
              (final start?, final end?) => 'Hiệu lực $start – $end',
              (null, final end?) => 'Hạn dùng $end',
              (final start?, null) => 'Bắt đầu $start',
              (null, null) => 'Chưa có thời hạn',
            }),
            if (showUsage) Text(usage),
          ],
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth >= 580 &&
                MediaQuery.textScalerOf(context).scale(14) <= 17
            ? Row(
                children: [
                  Expanded(child: details),
                  const SizedBox(width: 16),
                  actions,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [details, const SizedBox(height: 8), actions],
              ),
      ),
    );
  }
}
