import '../data/api_order_source.dart';
import 'api_order_actions.dart';
import '../../../app/customer_session_gate.dart';
import '../../../shared/data/customer_api.dart';
import '../../checkout/presentation/widgets/bank_transfer_payment_dialog.dart';

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/app/navigation.dart';

import 'widgets/order_detail_header.dart';
import 'widgets/order_detail_status.dart';
import 'widgets/order_detail_products.dart';
import 'widgets/order_detail_information.dart';
import 'widgets/order_detail_actions.dart';

class OrderDetailPage extends StatelessWidget {
  const OrderDetailPage({
    super.key,
    this.orderId,
    this.source,
    this.paymentApi,
  });
  final String? orderId;
  final OrderDetailSource? source;
  final CustomerApi? paymentApi;
  @override
  Widget build(BuildContext context) => CustomerSessionGate(
    route: '/order-detail',
    arguments: orderId,
    builder: (_) => _OrderDetailPageContent(
      orderId: orderId,
      source: source,
      paymentApi: paymentApi,
    ),
  );
}

class _OrderDetailPageContent extends StatefulWidget {
  const _OrderDetailPageContent({this.orderId, this.source, this.paymentApi});
  final String? orderId;
  final OrderDetailSource? source;
  final CustomerApi? paymentApi;
  @override
  State<_OrderDetailPageContent> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<_OrderDetailPageContent> {
  OrderDetailSource? source;
  Future<Order?>? request;
  String? loadedId;
  bool loadingQr = false;

  void reload() {
    setState(() {
      request = loadOwned(widget.orderId!);
    });
  }

  Future<void> openQr(Order order) async {
    if (loadingQr || !mounted || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    final id = order.id;
    final code = order.orderCode;
    if (code == null || code.isEmpty) return;
    bool canShow() =>
        mounted &&
        widget.orderId == id &&
        store.isCurrentSession(actor) &&
        ModalRoute.of(context)?.isCurrent == true;

    setState(() => loadingQr = true);
    try {
      final result = await (widget.paymentApi ?? CustomerApi(store)).request(
        '/payments/bank-transfer/${Uri.encodeComponent(code)}',
      );
      if (!canShow()) return;
      final dialog = BankTransferPaymentDialog.fromResponse(result);
      if (dialog == null || dialog.amount != order.total) {
        throw const RepositoryException(
          'Thông tin chuyển khoản không khớp đơn hàng.',
        );
      }
      await showDialog<void>(
        context: context,
        builder: (context) => ListenableBuilder(
          listenable: store,
          builder: (context, _) => store.isCurrentSession(actor)
              ? dialog
              : AlertDialog(
                  content: const Text('Phiên đăng nhập đã thay đổi.'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Đóng'),
                    ),
                  ],
                ),
        ),
      );
    } catch (error) {
      if (canShow()) {
        toast(
          context,
          error is RepositoryException
              ? error.message
              : 'Không thể tải mã QR. Vui lòng thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => loadingQr = false);
      if (canShow()) reload();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = CustomerScope.of(context);
    source ??=
        widget.source ??
        (store.repository is MockLenlabRepository
            ? MockOrderDetailSource(
                store.repository,
                store.orders,
                session: store,
              )
            : ApiOrderDetailSource(ApiOrders(store)));
    if (widget.orderId != null && widget.orderId != loadedId) {
      loadedId = widget.orderId;
      request = loadOwned(widget.orderId!);
    }
  }

  Future<Order?> loadOwned(String id) {
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    return source!.load(id).then((order) {
      store.requireSession(actor);
      if (order != null &&
          ((order.id != id && order.displayOrderCode != id.toUpperCase()) ||
              order.ownerId != actor.userId)) {
        throw const RepositoryException(
          'Dữ liệu đơn hàng không khớp tài khoản hoặc mã đơn.',
        );
      }
      return order;
    });
  }

  @override
  void didUpdateWidget(covariant _OrderDetailPageContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source ||
        oldWidget.orderId != widget.orderId) {
      final store = CustomerScope.of(context);
      source =
          widget.source ??
          (store.repository is MockLenlabRepository
              ? MockOrderDetailSource(
                  store.repository,
                  store.orders,
                  session: store,
                )
              : ApiOrderDetailSource(ApiOrders(store)));
      loadedId = widget.orderId;
      request = loadedId == null || loadedId!.trim().isEmpty
          ? null
          : loadOwned(loadedId!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    return Scaffold(
      appBar: OrderDetailHeader(
        height: MediaQuery.textScalerOf(context).scale(18) > 18 ? 88 : 64,
      ),
      body: SafeArea(
        top: false,
        child: widget.orderId == null || widget.orderId!.trim().isEmpty
            ? _missing(context)
            : FutureBuilder<Order?>(
                future: request,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return Center(
                      child: Semantics(
                        label: 'Đang tải chi tiết đơn hàng',
                        liveRegion: true,
                        child: const CircularProgressIndicator(),
                      ),
                    );
                  }
                  if (snapshot.hasError) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: EmptyPanel(
                        'Không thể tải chi tiết đơn hàng',
                        description: 'Vui lòng thử lại.',
                        action: P2Button('Thử lại', onPressed: reload),
                      ),
                    );
                  }
                  final order = snapshot.data;
                  if (order == null) return _missing(context);
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        OrderDetailStatus(order: order),
                        const SizedBox(height: 20),
                        OrderDetailProducts(lines: order.lines),
                        const SizedBox(height: 20),
                        OrderDetailInformation(order: order),
                      ],
                    ),
                  );
                },
              ),
      ),
      bottomNavigationBar: request == null
          ? null
          : FutureBuilder<Order?>(
              future: request,
              builder: (context, snapshot) =>
                  snapshot.connectionState == ConnectionState.done &&
                      !snapshot.hasError &&
                      snapshot.data != null
                  ? store.repository is! MockLenlabRepository
                        ? apiActions(snapshot.data!)
                        : OrderDetailActions(
                            order: snapshot.data!,
                            canAct: () =>
                                mounted &&
                                store.isCurrentSession(actor) &&
                                ModalRoute.of(context)?.isCurrent == true,
                          )
                  : const SizedBox.shrink(),
            ),
    );
  }

  Widget apiActions(Order order) {
    final pendingTransfer =
        order.paymentMethod == CheckoutPaymentMethod.bankTransfer &&
        order.payment == PaymentState.pending &&
        order.state == OrderState.pending;
    return ApiOrderActions(
      order: order,
      canReview: CustomerScope.of(context).canReviewOrder(order),
      loadingQr: loadingQr,
      onRefreshPayment: pendingTransfer ? reload : null,
      onOpenQr: pendingTransfer && (order.orderCode?.isNotEmpty ?? false)
          ? () => openQr(order)
          : null,
    );
  }

  Widget _missing(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: EmptyPanel(
        'Không tìm thấy đơn hàng',
        description: 'Vui lòng kiểm tra lại mã đơn.',
        action: P2Button('Về trang chủ', onPressed: () => home(context)),
      ),
    ),
  );
}
