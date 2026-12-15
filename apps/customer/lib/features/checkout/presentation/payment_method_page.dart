import '../../../app/customer_session_gate.dart';

import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/app/navigation.dart';

import '../data/api_checkout.dart';
import '../../vouchers/presentation/voucher_page.dart';
import '../../orders/data/api_order_source.dart';
import '../../cart/data/api_cart.dart';
import '../../address_book/data/api_address_source.dart';
import '../../address_book/presentation/address_book_page.dart';
import 'widgets/order_review_address.dart';
import 'widgets/order_review_products.dart';
import 'widgets/order_review_notes.dart';
import 'widgets/order_review_section.dart';

import 'widgets/checkout_header.dart';
import 'widgets/checkout_quote_builder.dart';
import 'widgets/order_review_totals.dart';
import 'widgets/bank_transfer_payment_dialog.dart';
import 'widgets/payment_method_footer.dart';
import 'widgets/payment_method_notice.dart';
import 'widgets/payment_method_option.dart';

class PaymentMethodPage extends StatelessWidget {
  const PaymentMethodPage({
    super.key,
    this.source,
    this.codSource,
    this.addressSource,
    this.overview = false,
    this.direct,
  });
  final bool overview;
  final CartLine? direct;
  final OrderReviewSource? source;
  final CodOrderSource? codSource;
  final CheckoutAddressSource? addressSource;
  @override
  Widget build(BuildContext context) => CustomerSessionGate(
    route: overview ? '/order-review' : '/payment-method',
    builder: (_) => _PaymentMethodPageContent(
      source: source,
      codSource: codSource,
      addressSource: addressSource,
      overview: overview,
      direct: direct,
    ),
  );
}

class _PaymentMethodPageContent extends StatefulWidget {
  const _PaymentMethodPageContent({
    this.source,
    this.codSource,
    this.addressSource,
    this.overview = false,
    this.direct,
  });
  final bool overview;
  final CartLine? direct;
  final OrderReviewSource? source;
  final CodOrderSource? codSource;
  final CheckoutAddressSource? addressSource;
  @override
  State<_PaymentMethodPageContent> createState() => _PaymentMethodPageState();
}

class _PaymentMethodPageState extends State<_PaymentMethodPageContent> {
  OrderReviewSource? source;
  Future<OrderReviewTotals>? request;
  String? requestKey;
  List<CartLine> lines(LenlabStore store) =>
      widget.direct == null ? store.checkoutLines : [widget.direct!];
  bool submitting = false;
  String? submissionError;
  bool requiresReview = false;
  bool usesBankTransfer = false;
  String? apiRequestId;
  String? apiRequestMethod;
  String? directCode;
  int directDiscount = 0;

  Future<void> chooseVoucher() async {
    if (apiRequestId != null || submitting) return;
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    final choice = await Navigator.push<(String, int)>(
      context,
      MaterialPageRoute(builder: (_) => VoucherPage(direct: widget.direct)),
    );
    if (!mounted || !store.isCurrentSession(actor) || choice == null) return;
    setState(() {
      directCode = choice.$1.isEmpty ? null : choice.$1;
      directDiscount = choice.$2;
      submissionError = null;
      load();
    });
  }

  final note = TextEditingController();
  bool initialized = false, loadingAddress = false;
  String? addressError;

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> loadDefaultAddress(LenlabStore store) async {
    final actor = store.captureSession();
    loadingAddress = true;
    // A new checkout must re-read the saved default, never submit an old draft
    // while the address request is still in flight.
    store.deliveryAddress = null;
    try {
      final addresses = widget.addressSource == null
          ? await ApiAddressSource(store).load()
          : (await widget.addressSource!.load()).saved;
      if (!mounted || !store.isCurrentSession(actor)) return;
      store.deliveryAddress =
          addresses.where((a) => a.isDefault).firstOrNull ??
          addresses.firstOrNull;
      setState(() {
        loadingAddress = false;
        addressError = null;
        requestKey = null;
        if (store.deliveryAddress != null) load();
      });
      store.changed();
    } catch (_) {
      if (!mounted || !store.isCurrentSession(actor)) return;
      setState(() {
        loadingAddress = false;
        addressError = 'Không thể tải địa chỉ mặc định. Vui lòng thử lại.';
      });
    }
  }

  Future<void> chooseAddress() async {
    if (submitting || apiRequestId != null) return;
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    final selected = await Navigator.push<Address>(
      context,
      MaterialPageRoute(
        builder: (_) => AddressBookPage(
          selecting: true,
          selectedId: store.deliveryAddress?.id,
        ),
      ),
    );
    if (!mounted || !store.isCurrentSession(actor) || selected == null) return;
    store.deliveryAddress = selected;
    setState(() {
      addressError = null;
      requestKey = null;
      load();
    });
    store.changed();
  }

  Widget overviewSections(LenlabStore store) => Column(
    children: [
      if (store.deliveryAddress case final address?)
        OrderReviewAddress(address: address, onEdit: chooseAddress)
      else
        OrderReviewSection(
          child: Column(
            children: [
              Text(addressError ?? 'Chọn địa chỉ nhận hàng để tiếp tục.'),
              if (loadingAddress)
                const LinearProgressIndicator()
              else
                TextButton(
                  onPressed: chooseAddress,
                  child: const Text('Chọn địa chỉ'),
                ),
              if (addressError != null)
                TextButton(
                  onPressed: () {
                    setState(() => loadingAddress = true);
                    loadDefaultAddress(store);
                  },
                  child: const Text('Thử lại'),
                ),
            ],
          ),
        ),
      const SizedBox(height: 16),
      OrderReviewProducts(lines: lines(store)),
      if (widget.direct != null && store.repository is! MockLenlabRepository)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.confirmation_number_outlined),
          title: Text(directCode ?? 'Chọn mã giảm giá'),
          subtitle: directCode == null
              ? null
              : Text('Giảm ${money(directDiscount)}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: apiRequestId == null ? chooseVoucher : null,
        ),
      const SizedBox(height: 16),
      OrderReviewNotes(controller: note),
      const SizedBox(height: 16),
    ],
  );

  Future<void> submitApi(
    OrderReviewTotals totals,
    String expectedContext,
  ) async {
    if (submitting || !mounted || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final store = CustomerScope.of(context);
    try {
      if (widget.direct == null) {
        store.validateReviewTotals(totals);
      } else {
        validateReviewAmounts(
          totals,
          subtotal: widget.direct!.total,
          discount: directDiscount,
        );
      }
      if (expectedContext != store.voucherContextKey) {
        throw const RepositoryException(
          'Thông tin checkout đã thay đổi. Vui lòng xem lại tổng tiền.',
        );
      }
    } on RepositoryException catch (error) {
      setState(() => submissionError = error.message);
      return;
    }
    final actor = store.captureSession();
    final method = usesBankTransfer ? 'bankTransfer' : 'cod';
    if (apiRequestMethod != null && apiRequestMethod != method) {
      setState(
        () => submissionError =
            'Đang chờ xác nhận đơn trước đó; hãy thử lại cùng phương thức.',
      );
      return;
    }
    apiRequestId ??= ApiCheckout.requestId();
    apiRequestMethod = method;
    setState(() {
      submitting = true;
      submissionError = null;
    });
    try {
      final result = await ApiCheckout(store).submit(
        apiRequestId!,
        method,
        direct: widget.direct,
        orderNote: note.text,
        directCode: directCode,
        directDiscount: directDiscount,
      );
      if (!mounted || !store.isCurrentSession(actor)) return;
      final order = result['order'] as Map;
      final orderId = order['id'];
      if (method == 'bankTransfer') {
        final paymentOrders = ApiOrderDetailSource(ApiOrders(store));
        final dialog = BankTransferPaymentDialog.fromResponse(
          result['paymentData'],
          checkPayment: () async {
            if (!mounted ||
                !store.isCurrentSession(actor) ||
                orderId is! String) {
              return false;
            }
            final current = await paymentOrders.load(orderId);
            return mounted &&
                store.isCurrentSession(actor) &&
                current?.id == orderId &&
                current?.ownerId == store.currentUser?.id &&
                current?.paymentMethod == CheckoutPaymentMethod.bankTransfer &&
                current?.payment == PaymentState.confirmed &&
                current?.state != OrderState.cancelled &&
                current?.paymentReviewRequired == false &&
                current?.total == totals.total;
          },
        );
        if (dialog == null || dialog.amount != totals.total) {
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Đơn đã tạo, chưa tải được mã QR'),
              content: const Text(
                'Chọn “Mở mã QR” trong chi tiết đơn để thử lại. Bạn không cần đặt lại đơn.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Xem đơn hàng'),
                ),
              ],
            ),
          );
        } else {
          await showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => dialog,
          );
        }
      }
      if (!mounted || !store.isCurrentSession(actor)) return;
      try {
        await ApiCart.of(store).load();
      } catch (_) {
        /* The order is already committed. */
      }
      if (!mounted || !store.isCurrentSession(actor)) return;
      if (widget.direct == null) store.coupon = '';
      store.changed();
      final bankTransfer = method == 'bankTransfer';
      toast(
        context,
        bankTransfer
            ? 'Đã tạo đơn. Xem thanh toán trong chi tiết đơn.'
            : 'Đặt đơn thành công.',
      );
      final hasOrderDetail =
          bankTransfer && orderId is String && orderId.isNotEmpty;
      Navigator.pushNamedAndRemoveUntil(
        context,
        hasOrderDetail ? '/order-detail' : '/orders',
        (route) => route.settings.name == '/',
        arguments: hasOrderDetail ? orderId : null,
      );
    } catch (error) {
      if (!mounted || !store.isCurrentSession(actor)) return;
      setState(() {
        submitting = false;
        // Ambiguous failures must retry with the same request ID.
        if (error is CheckoutRejected) {
          apiRequestId = null;
          apiRequestMethod = null;
        }
        submissionError = error is RepositoryException
            ? error.message
            : 'Không thể đặt đơn. Hãy thử lại.';
      });
      toast(context, submissionError!);
    }
  }

  Future<void> submitCod(
    OrderReviewTotals totals,
    String expectedContext,
  ) async {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (submitting || requiresReview) return;
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    setState(() {
      submitting = true;
      submissionError = null;
    });
    try {
      if (widget.overview) store.checkoutNote = note.text;
      final order = await store.submitCodOrder(
        totals: totals,
        source: widget.codSource,
        expectedCheckoutContext: expectedContext,
      );
      if (!mounted || !store.isCurrentSession(actor)) return;
      Navigator.pushNamedAndRemoveUntil(
        context,
        '/cod-confirmation',
        (route) => route.settings.name == '/',
        arguments: order,
      );
    } catch (error) {
      if (!mounted || !store.isCurrentSession(actor)) return;
      setState(() {
        submitting = false;
        submissionError = error is RepositoryException
            ? error.message
            : 'Không thể đặt đơn. Vui lòng thử lại.';
        requiresReview =
            error is CodValidationException && error.requiresReview;
      });
    }
  }

  Future<void> reviewUpdatedInformation() async {
    if (submitting) return;
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    setState(() => submitting = true);
    try {
      await store.refreshCodCheckout();
      if (!mounted || !store.isCurrentSession(actor)) return;
      final navigator = Navigator.of(context);
      var foundReview = false;
      navigator.popUntil((route) {
        foundReview = route.settings.name == '/order-review';
        return foundReview || route.isFirst;
      });
      if (!foundReview) navigator.pushNamed('/order-review');
    } catch (error) {
      if (!mounted || !store.isCurrentSession(actor)) return;
      setState(() {
        submitting = false;
        submissionError = error is RepositoryException
            ? error.message
            : 'Không thể cập nhật thông tin. Vui lòng thử lại.';
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = CustomerScope.of(context);
    source ??= widget.source ?? MockOrderReviewSource(store.repository);
    if (!initialized) {
      initialized = true;
      if (!widget.overview) note.text = store.checkoutNote;
      if (widget.overview &&
          lines(store).isNotEmpty &&
          (widget.addressSource != null ||
              store.repository is! MockLenlabRepository)) {
        loadDefaultAddress(store);
      }
    }
    if ((widget.direct == null && store.hasUnquotedVoucherSelection)) {
      request = null;
      requestKey = null;
      return;
    }
    final address = store.deliveryAddress;
    if (address == null || lines(store).isEmpty) return;
    final key = store.voucherContextKey;
    if (key != requestKey) {
      requestKey = key;
      load();
    }
  }

  void load() {
    final store = CustomerScope.of(context);
    final actor = store.captureSession();
    final key = requestKey = store.voucherContextKey;
    request = source!
        .preview(
          subtotal: widget.direct?.total ?? store.checkoutSubtotal,
          discount: widget.direct == null
              ? store.checkoutDiscount
              : directDiscount,
          address: store.deliveryAddress!,
        )
        .then((totals) {
          store.requireSession(actor);
          if ((widget.direct == null && store.hasUnquotedVoucherSelection) ||
              key != store.voucherContextKey) {
            throw const RepositoryException(
              'Thông tin checkout đã thay đổi. Vui lòng tải lại.',
            );
          }
          return totals;
        });
  }

  void chooseBank(String expectedContext) {
    final store = CustomerScope.of(context);
    if (expectedContext != store.voucherContextKey ||
        (widget.direct == null && store.hasUnquotedVoucherSelection)) {
      return;
    }
    final actor = store.captureSession();
    // P2 makes the bank option a link into its separate transfer screen.
    store.checkoutPaymentMethod = CheckoutPaymentMethod.bankTransfer;
    Navigator.pushNamed<void>(context, '/bank-transfer').then((_) {
      if (!mounted || !store.isCurrentSession(actor)) return;
      setState(() {
        store.checkoutPaymentMethod = CheckoutPaymentMethod.cod;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = CustomerScope.of(context);
    final ready = lines(store).isNotEmpty && store.deliveryAddress != null;
    final renderedContext = store.voucherContextKey;
    if (ready && (widget.direct == null && store.hasUnquotedVoucherSelection)) {
      return Scaffold(
        appBar: const CheckoutHeader(
          title: 'Phương thức thanh toán',
          activeStep: 2,
        ),
        body: CheckoutQuoteBuilder(
          builder: (context, quote) => SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                if (quote?.grandTotalVnd != null)
                  OrderReviewPaymentDetails(
                    totals: quote!.reviewTotals,
                    quote: quote,
                  )
                else
                  CheckoutQuoteStatusPanel(quote: quote),
                const SizedBox(height: 16),
                EmptyPanel(
                  'Chưa hỗ trợ đặt đơn với voucher mới',
                  description: 'Bạn có thể xem báo giá hoặc bỏ voucher để đặt COD theo luồng hiện có.',
                  action: P2Button(
                    'Chọn hoặc bỏ voucher',
                    onPressed: () => go(context, '/vouchers'),
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: CheckoutQuoteBuilder(
          builder: (context, quote) => PaymentMethodFooter(
            total: quote?.grandTotalVnd,
            onContinue: null,
          ),
        ),
      );
    }
    return PopScope(
      canPop: !submitting,
      child: IgnorePointer(
        ignoring: submitting,
        child: Scaffold(
          appBar: CheckoutHeader(
            title: widget.overview
                ? 'Tổng quan đơn hàng'
                : 'Phương thức thanh toán',
            activeStep: 2,
            showProgress: !widget.overview,
            overlayProgress: !widget.overview,
            overlayHeight: MediaQuery.textScalerOf(context).scale(18) > 18
                ? 87 + MediaQuery.textScalerOf(context).scale(28)
                : 87,
          ),
          body: SafeArea(
            top: false,
            child: !ready
                ? widget.overview && lines(store).isNotEmpty
                      ? SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: overviewSections(store),
                        )
                      : Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(24),
                            child: EmptyPanel(
                              lines(store).isEmpty
                                  ? store.cart.isEmpty
                                        ? 'Giỏ hàng đang trống'
                                        : 'Chưa chọn sản phẩm thanh toán'
                                  : 'Chưa có địa chỉ nhận hàng',
                              action: P2Button(
                                lines(store).isEmpty
                                    ? store.cart.isEmpty
                                          ? 'Tiếp tục mua sắm'
                                          : 'Chọn sản phẩm'
                                    : 'Chọn địa chỉ',
                                onPressed: () => go(
                                  context,
                                  lines(store).isEmpty
                                      ? (store.cart.isEmpty
                                            ? '/products'
                                            : '/cart')
                                      : '/checkout',
                                ),
                              ),
                            ),
                          ),
                        )
                : FutureBuilder<OrderReviewTotals>(
                    future: request,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return Center(
                          child: Semantics(
                            label: 'Đang tải phương thức thanh toán',
                            liveRegion: true,
                            child: const CircularProgressIndicator(),
                          ),
                        );
                      }
                      if (snapshot.hasError) {
                        return Padding(
                          padding: const EdgeInsets.all(24),
                          child: EmptyPanel(
                            'Không thể tải thông tin thanh toán',
                            description: 'Vui lòng thử lại.',
                            action: P2Button(
                              'Thử lại',
                              onPressed: () {
                                setState(load);
                              },
                            ),
                          ),
                        );
                      }
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 15, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.overview) ...[
                              overviewSections(store),
                              OrderReviewPaymentDetails(totals: snapshot.data!),
                              const SizedBox(height: 20),
                            ],
                            Text(
                              'CHỌN PHƯƠNG THỨC',
                              style: P2
                                  .serif(14, weight: FontWeight.w500)
                                  .copyWith(height: 20 / 14, letterSpacing: .7),
                            ),
                            const SizedBox(height: 16),
                            PaymentMethodOption(
                              title: 'Thanh toán khi nhận hàng',
                              subtitle: 'Thanh toán tiền mặt (COD)',
                              asset: 'imgContainer1',
                              selected: !usesBankTransfer,
                              onSelected: () {
                                if (apiRequestMethod != null) return;
                                setState(() => usesBankTransfer = false);
                                store.checkoutPaymentMethod =
                                    CheckoutPaymentMethod.cod;
                              },
                            ),
                            if (store.repository is! MockLenlabRepository) ...[
                              const SizedBox(height: 12),
                              PaymentMethodOption(
                                title: 'Chuyển khoản QR',
                                subtitle: 'Quét mã ngân hàng để thanh toán',
                                asset: 'imgContainer3',
                                selected: usesBankTransfer,
                                onSelected: () {
                                  if (apiRequestMethod == null) {
                                    setState(() => usesBankTransfer = true);
                                  }
                                },
                              ),
                            ],
                            const SizedBox(height: 12),
                            if (store.repository is MockLenlabRepository)
                              PaymentMethodOption(
                                title: 'Chuyển khoản ngân hàng',
                                subtitle: 'Hỗ trợ quét mã QR VietQR',
                                asset: 'imgContainer3',
                                selected: false,
                                onSelected: () => chooseBank(renderedContext),
                              ),
                            const SizedBox(height: 24),
                            const PaymentMethodNotice(),
                            if (submissionError != null) ...[
                              const SizedBox(height: 16),
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  submissionError!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Color(0xFF7A2929),
                                  ),
                                ),
                              ),
                              TextButton(
                                key: ValueKey(
                                  requiresReview
                                      ? 'cod-review-updated'
                                      : 'cod-retry',
                                ),
                                onPressed:
                                    store.repository is! MockLenlabRepository
                                    ? () => submitApi(
                                        snapshot.data!,
                                        renderedContext,
                                      )
                                    : requiresReview
                                    ? reviewUpdatedInformation
                                    : () => submitCod(
                                        snapshot.data!,
                                        renderedContext,
                                      ),
                                child: Text(
                                  requiresReview
                                      ? 'Cập nhật thông tin và xem lại tổng tiền'
                                      : 'Thử đặt lại',
                                ),
                              ),
                              TextButton(
                                key: const ValueKey('cod-edit-cart'),
                                onPressed: widget.direct == null
                                    ? () => go(context, '/cart')
                                    : () => Navigator.pop(context),
                                child: Text(
                                  widget.direct == null
                                      ? 'Xem lại giỏ hàng'
                                      : 'Xem lại sản phẩm',
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
          bottomNavigationBar: !ready
              ? null
              : FutureBuilder<OrderReviewTotals>(
                  future: request,
                  builder: (context, snapshot) => PaymentMethodFooter(
                    busy: submitting,
                    actionLabel: widget.overview
                        ? 'Thanh toán'
                        : usesBankTransfer
                        ? 'Tạo đơn và hiện mã QR'
                        : 'Đặt hàng COD',
                    total:
                        snapshot.hasError ||
                            snapshot.connectionState != ConnectionState.done
                        ? null
                        : snapshot.data?.total,
                    onContinue:
                        !submitting &&
                            !requiresReview &&
                            snapshot.hasData &&
                            !snapshot.hasError &&
                            snapshot.connectionState == ConnectionState.done
                        ? () => store.repository is MockLenlabRepository
                              ? submitCod(snapshot.data!, renderedContext)
                              : submitApi(snapshot.data!, renderedContext)
                        : null,
                  ),
                ),
        ),
      ),
    );
  }
}
