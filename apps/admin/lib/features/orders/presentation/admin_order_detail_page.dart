import '../../../shared/widgets/admin_breadcrumb.dart';
import '../../../app/admin_destination.dart';

import 'package:flutter/material.dart';

import '../../../app/admin_order_navigation.dart';
import '../../../app/admin_scope.dart';
import '../../../shared/layout/admin_styles.dart';
import '../data/admin_orders_source.dart';
import '../data/api_admin_orders_source.dart';
import '../data/admin_order_detail.dart';
import 'widgets/order_styles.dart';
import 'widgets/order_detail_cards.dart';
import 'widgets/order_recipient_dialog.dart';
import 'widgets/order_detail_products.dart';
import 'widgets/order_status_badge.dart';
import '../../../widgets/admin_notes_button.dart';

class AdminOrderDetailPage extends StatefulWidget {
  const AdminOrderDetailPage({
    super.key,
    required this.id,
    this.source,
    this.onMenu,
  });
  final String? id;
  final AdminOrdersSource? source;
  final VoidCallback? onMenu;
  @override
  State<AdminOrderDetailPage> createState() => _AdminOrderDetailPageState();
}

class _AdminOrderDetailPageState extends State<AdminOrderDetailPage> {
  late AdminOrdersSource _source;
  late Future<AdminOrderDetail?> _request;
  bool _changing = false;
  String get _id => widget.id?.trim() ?? '';
  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(covariant AdminOrderDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id || oldWidget.source != widget.source) {
      _reset();
    }
  }

  void _reset() {
    _source = widget.source ?? MockAdminOrdersSource();
    _request = _id.isEmpty ? Future.value(null) : _source.detail(_id);
  }

  Future<void> _editRecipient(
    ApiAdminOrdersSource source,
    AdminOrderDetail detail,
  ) async {
    final session = AdminScope.maybeOf(context);
    if (_changing || session?.signedIn != true || !detail.canEditRecipient) {
      return;
    }
    final generation = session!.generation;
    final orderId = _id;
    bool isCurrent() =>
        mounted &&
        session.signedIn &&
        session.generation == generation &&
        identical(source, _source) &&
        orderId == _id;
    setState(() => _changing = true);
    try {
      final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => OrderRecipientDialog(
          name: detail.summary.customerName,
          phone: detail.summary.phone,
          onSave: (name, phone) {
            if (!isCurrent()) {
              throw StateError('Phiên hoặc đơn hàng đã thay đổi.');
            }
            return source.updateRecipient(detail, name: name, phone: phone);
          },
        ),
      );
      if (mounted && saved == true && isCurrent()) {
        final request = source.detail(orderId);
        setState(() {
          _request = request;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã lưu thông tin người nhận.')),
        );
      }
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  Future<void> transition(
    AdminOrderDetail detail,
    AdminOrderStatus next,
  ) async {
    if (!mounted || _changing || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final session = AdminScope.maybeOf(context);
    if (session == null ||
        !session.signedIn ||
        session.busy ||
        _source is! AdminOrderCommands) {
      return;
    }
    final generation = session.generation;
    final source = _source;
    final orderId = _id;
    if (next == AdminOrderStatus.cancelled) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          titlePadding: adminDialogTitlePadding,
          contentPadding: adminDialogContentPadding,
          actionsPadding: adminDialogActionsPadding,
          title: const Text('Hủy đơn hàng?'),
          content: Text(
            'Hủy #${detail.summary.displayCode}. Không thay thanh toán hoặc hoàn tiền.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Quay lại'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Xác nhận hủy'),
            ),
          ],
        ),
      );
      if (yes != true) return;
    }
    bool isCurrent() =>
        mounted &&
        session.signedIn &&
        !session.busy &&
        session.generation == generation &&
        identical(source, _source) &&
        orderId == _id &&
        ModalRoute.of(context)?.isCurrent == true;
    if (_changing || !isCurrent()) return;
    setState(() => _changing = true);
    try {
      await (source as AdminOrderCommands).transition(
        detail.summary.id,
        detail.summary.status,
        next,
      );
      if (isCurrent()) {
        final request = source.detail(orderId);
        setState(() {
          _request = request;
        });
      }
    } catch (e) {
      if (isCurrent()) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<AdminOrderDetail?>(
    future: _request,
    builder: (context, result) {
      final waiting = result.connectionState != ConnectionState.done;
      final record = waiting || result.hasError ? null : result.data;
      final mismatched =
          record != null &&
          record.summary.id != _id &&
          record.summary.displayCode != _id.toUpperCase();
      final detail = mismatched ? null : record;
      return Column(
        children: [
          _header(detail),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: waiting
                  ? const SizedBox(
                      height: 480,
                      child: Center(
                        child: CircularProgressIndicator(
                          semanticsLabel: 'Đang tải chi tiết đơn hàng',
                        ),
                      ),
                    )
                  : result.hasError
                  ? _message(
                      'Không thể tải chi tiết đơn hàng',
                      'Vui lòng thử lại.',
                      retry: true,
                    )
                  : _id.isEmpty
                  ? _message(
                      'Thiếu mã đơn hàng',
                      'Chọn một đơn từ danh sách để xem chi tiết.',
                    )
                  : mismatched
                  ? _message(
                      'Dữ liệu đơn hàng không khớp mã',
                      'Không thể hiển thị thông tin của đơn khác.',
                    )
                  : detail == null
                  ? _message(
                      'Không tìm thấy đơn hàng',
                      'Mã đơn không tồn tại trong dữ liệu hiện tại.',
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final left = Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            OrderCustomerCard(
                              detail: detail,
                              onEditRecipient: switch (_source) {
                                final ApiAdminOrdersSource source
                                    when detail.apiId != null &&
                                        detail.canEditRecipient &&
                                        !_changing &&
                                        AdminScope.maybeOf(context)?.signedIn ==
                                            true =>
                                  () => _editRecipient(source, detail),
                                _ => null,
                              },
                            ),
                            const SizedBox(height: 24),
                            OrderPaymentCard(detail: detail),
                          ],
                        );
                        final right = Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            OrderDetailProducts(detail: detail),
                            const SizedBox(height: 24),
                            if (_source case final ApiAdminOrdersSource source)
                              OrderHistoryCard(
                                key: ValueKey((source, detail.summary.id)),
                                load: () =>
                                    source.loadHistory(detail.summary.id),
                              )
                            else
                              const OrderHistoryCard(),
                          ],
                        );
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (constraints.maxWidth >= 900 &&
                                MediaQuery.textScalerOf(context).scale(14) <=
                                    16)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: (constraints.maxWidth - 24) / 3,
                                    child: left,
                                  ),
                                  const SizedBox(width: 24),
                                  Expanded(child: right),
                                ],
                              )
                            else ...[
                              left,
                              const SizedBox(height: 24),
                              right,
                            ],
                            const SizedBox(height: 16),
                            if (detail.apiId case final apiId?)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: AdminNotesButton(
                                  target: AdminNoteTarget.order,
                                  id: apiId,
                                ),
                              ),
                            Text(
                              _source is ApiAdminOrdersSource
                                  ? 'Dữ liệu đơn hàng từ backend'
                                  : _source is AdminOrderCommands &&
                                        AdminScope.maybeOf(context)?.signedIn ==
                                            true
                                  ? 'Dữ liệu mock trong RAM • Chưa kết nối backend'
                                  : 'Dữ liệu mock • Chỉ đọc • Chưa kết nối backend',
                              style: const TextStyle(
                                fontSize: 12,
                                color: adminListMuted,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ),
        ],
      );
    },
  );

  Widget _header(AdminOrderDetail? detail) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: adminListBorder)),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final title = Row(
          children: [
            if (widget.onMenu != null)
              IconButton(
                tooltip: 'Mở menu quản trị',
                onPressed: widget.onMenu,
                icon: const Icon(Icons.menu),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AdminBreadcrumb(
                    parent: AdminDestination.orders.title,
                    current: detail?.summary.displayCode ?? '...',
                    parentKey: const ValueKey('orders-parent-breadcrumb'),
                    onParent: () => backToAdminOrders(context),
                  ),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        detail == null
                            ? 'Chi tiết đơn hàng'
                            : '#${detail.summary.displayCode}',
                        style: const TextStyle(
                          fontSize: 24,
                          height: 32 / 24,
                          fontWeight: FontWeight.bold,
                          color: adminListInk,
                        ),
                      ),
                      if (detail != null)
                        OrderStatusBadge(status: detail.summary.status),
                    ],
                  ),
                  if (detail != null)
                    Text(
                      'Ngày đặt: ${orderDate(detail.summary.placedAt)}',
                      style: const TextStyle(
                        fontSize: 14,
                        color: adminListMuted,
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
        final canCommand =
            _source is AdminOrderCommands &&
            AdminScope.maybeOf(context)?.signedIn == true;
        final next = canCommand ? detail?.nextStatus : null;
        final canAct = canCommand && !_changing;
        final live = _source is ApiAdminOrdersSource;
        final actions = Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!live)
              adminUnavailableIcon(
                'Đổi giao diện',
                detailAsset('imgContainer9', 17.96, 17.955),
              ),
            if (!live || detail?.canCancel == true)
              _action(
                'Hủy đơn',
                'imgContainer10',
                const Color(0xFFFEF2F2),
                const Color(0xFF991B1B),
                onPressed: canAct && detail?.canCancel == true
                    ? () => transition(detail!, AdminOrderStatus.cancelled)
                    : null,
              ),
            if (!live || next != null)
              _action(
                switch (next) {
                  AdminOrderStatus.shipping
                      when _source is ApiAdminOrdersSource =>
                    'Bắt đầu giao hàng',
                  AdminOrderStatus.delivered => 'Xác nhận đã giao',
                  _ => 'Duyệt đơn',
                },
                'imgContainer11',
                adminAccent,
                const Color(0xFF523A30),
                onPressed: canAct && detail != null && next != null
                    ? () => transition(detail, next)
                    : null,
              ),
          ],
        );
        return constraints.maxWidth >= 850
            ? Row(
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 16),
                  actions,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [title, const SizedBox(height: 12), actions],
              );
      },
    ),
  );
  Widget _action(
    String label,
    String asset,
    Color background,
    Color foreground, {
    VoidCallback? onPressed,
  }) => Tooltip(
    message: onPressed == null ? '$label chưa khả dụng' : label,
    child: FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        disabledBackgroundColor: adminDisabledBackground,
        backgroundColor: background,
        foregroundColor: foreground,
        disabledForegroundColor: adminDisabledForeground,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: detailAsset(asset, 11.648, 11.648),
      label: Text(label),
    ),
  );

  Widget _message(String title, String description, {bool retry = false}) =>
      Container(
        decoration: adminListSurface(),
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: adminListInk,
              ),
            ),
            const SizedBox(height: 12),
            Text(description, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            if (retry)
              OutlinedButton(
                onPressed: () => setState(() {
                  _request = _source.detail(_id);
                }),
                child: const Text('Thử lại'),
              ),
            TextButton(
              onPressed: () => backToAdminOrders(context),
              child: const Text('Danh sách đơn hàng'),
            ),
          ],
        ),
      );
}
