import '../../../shared/widgets/customer_refresh.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/customer_scope.dart';
import 'package:lenlab_customer/shared/widgets/header_widgets.dart';

import '../data/voucher_source.dart';
import '../data/api_voucher_source.dart';
import '../data/api_voucher_eligibility_source.dart';
import '../data/voucher_eligibility_source.dart';
import 'widgets/voucher_card.dart';
import 'widgets/voucher_button.dart';
import 'widgets/voucher_card_layout.dart';

class VoucherPage extends StatelessWidget {
  const VoucherPage({
    super.key,
    this.source,
    this.copyCode,
    this.eligibilitySource,
    this.direct,
  });
  final CartLine? direct;
  final VoucherSource? source;
  final Future<void> Function(String)? copyCode;
  final VoucherEligibilitySource? eligibilitySource;
  @override
  Widget build(BuildContext context) {
    final store = CustomerScope.of(context);
    return KeyedSubtree(
      key: ValueKey((store.userId, store.sessionGeneration)),
      child: _VoucherPageContent(
        direct: direct,
        source: source,
        copyCode: copyCode,
        eligibilitySource: eligibilitySource,
      ),
    );
  }
}

class _VoucherPageContent extends StatefulWidget {
  const _VoucherPageContent({
    this.source,
    this.copyCode,
    this.eligibilitySource,
    this.direct,
  });
  final CartLine? direct;
  final VoucherSource? source;
  final Future<void> Function(String)? copyCode;
  final VoucherEligibilitySource? eligibilitySource;
  @override
  State<_VoucherPageContent> createState() => _VoucherPageState();
}

class _VoucherPageState extends State<_VoucherPageContent> {
  final code = TextEditingController();
  VoucherSource? source;
  Future<List<WalletVoucher>>? request;
  String? inputError;
  bool checkingDirect = false;
  CustomerSessionStamp? session;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = CustomerScope.of(context);
    session ??= store.captureSession();
    source ??=
        widget.source ??
        (store.repository is MockLenlabRepository
            ? MockVoucherSource(store)
            : ApiVoucherSource(store));
    request ??= source!.load();
  }

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  void retry() {
    if (!canAct) return;
    setState(() {
      request = source!.load();
    });
  }

  Future<void> apply() async {
    if (!canAct) return;
    setState(() {
      inputError = code.text.trim().isEmpty
          ? 'Vui lòng nhập mã voucher.'
          : null;
    });
    if (inputError == null) {
      FocusScope.of(context).unfocus();
      await evaluate(code: code.text);
    }
  }

  bool get canAct =>
      mounted &&
      ModalRoute.of(context)?.isCurrent == true &&
      session != null &&
      CustomerScope.of(context).isCurrentSession(session!);

  Future<void> choose(WalletVoucher voucher) async {
    if (!canAct || voucher.status != WalletVoucherStatus.available) return;
    final store = CustomerScope.of(context);
    if (store.repository is MockLenlabRepository &&
        widget.eligibilitySource == null) {
      // Design fixtures select intent only; live vouchers use the API below.
      store.selectVoucherCandidate(voucher.id, session: session!);
      backToCart();
      return;
    }
    if (widget.direct != null) {
      await evaluate(code: voucher.code);
    } else {
      await evaluate(campaignId: voucher.id, returnToCart: true);
    }
  }

  Future<void> evaluate({
    String? campaignId,
    String? code,
    bool returnToCart = false,
  }) async {
    if (!canAct) return;
    final store = CustomerScope.of(context);
    try {
      final apiSource =
          store.repository is! MockLenlabRepository &&
              widget.eligibilitySource == null
          ? ApiVoucherEligibilitySource(store)
          : null;
      final line = widget.direct;
      if (line != null) {
        if (checkingDirect || apiSource == null) return;
        checkingDirect = true;
        try {
          final result = await apiSource.evaluate(
            VoucherEvaluationContext(
              session: session!,
              key: 'direct',
              legacyCoupon: '',
              hasAddress: store.deliveryAddress != null,
              lines: [
                VoucherEvaluationLine(
                  productId: line.product.id,
                  variant: line.variant,
                  quantity: line.quantity,
                  unitPriceVnd: line.product.price,
                ),
              ],
            ),
            code: code,
          );
          if (!canAct) return;
          final valid = apiSource.validatedCode;
          if (valid == null) {
            toast(context, evaluationMessage(result));
          } else {
            Navigator.pop(context, (valid, result.itemsDiscountVnd));
          }
        } finally {
          checkingDirect = false;
        }
        return;
      }
      final result = await store.evaluateVoucher(
        widget.eligibilitySource ??
            apiSource ??
            MockVoucherEligibilitySource(store),
        campaignId: campaignId,
        code: code,
        canApply: () => canAct,
      );
      if (!mounted || !canAct || result == null) return;
      if (apiSource?.validatedCode != null &&
          result.reason == 'CHECKOUT_NOT_CONNECTED') {
        store.applyApiVoucher(
          apiSource!.validatedCode!,
          result.itemsDiscountVnd,
        );
        toast(
          context,
          'Đã giảm ${money(result.itemsDiscountVnd)}. Tiền hàng còn ${money(store.checkoutSubtotal - store.checkoutDiscount)} (chưa gồm phí vận chuyển).',
        );
        if (returnToCart) backToCart();
        return;
      }
      toast(context, evaluationMessage(result));
      if (returnToCart && apiSource == null) {
        backToCart();
      }
    } catch (_) {
      if (mounted && canAct) {
        toast(context, 'Không thể kiểm tra voucher. Vui lòng thử lại.');
      }
    }
  }

  String evaluationMessage(VoucherEvaluation result) {
    if (result.reason == 'CHECKOUT_NOT_CONNECTED') {
      return 'Mã hợp lệ, dự kiến giảm ${money(result.itemsDiscountVnd)}. Chưa thể áp dụng vào đơn hàng vì checkout chưa kết nối.';
    }
    if (result.status == VoucherEligibilityStatus.eligible ||
        result.reason == 'AUTH_REQUIRED') {
      final preview =
          'Ưu đãi ước tính: giảm tiền hàng ${money(result.itemsDiscountVnd)}, '
          'giảm phí ship ${money(result.shippingDiscountVnd)}.';
      final remaining = result.remainingShippingVnd == null
          ? ''
          : ' Phí ship còn trả ${money(result.remainingShippingVnd!)}.';
      return '$preview$remaining ${result.reason == 'AUTH_REQUIRED' ? 'Đăng nhập để kiểm tra điều kiện cá nhân.' : 'Chưa hỗ trợ đặt đơn với voucher mới.'}';
    }
    return switch (result.reason) {
      'EMPTY_SELECTION' => 'Chọn sản phẩm trong giỏ để kiểm tra voucher.',
      'CONFIG_INCOMPLETE' => 'Voucher chưa có đủ cấu hình để áp dụng.',
      'TYPE_UNSUPPORTED' => 'Ưu đãi này chưa có quy tắc áp dụng.',
      'MINIMUM_NOT_MET' => 'Các dòng được chọn chưa đạt giá trị tối thiểu.',
      'SHIPPING_CONTEXT_REQUIRED' =>
        'Cần địa chỉ và phí vận chuyển để kiểm tra ưu đãi.',
      'LEGACY_COUPON_CONFLICT' =>
        'Giỏ đang có coupon khác. Không cộng dồn hoặc tự thay mã.',
      'CUSTOMER_LIMIT_REACHED' => 'Bạn đã hết lượt sử dụng voucher này.',
      'GLOBAL_QUOTA_EXHAUSTED' => 'Voucher đã hết lượt sử dụng.',
      'CUSTOMER_QUOTA_EXHAUSTED' => 'Đã hết lượt của bạn.',
      'NOT_STARTED' => 'Voucher chưa đến thời gian sử dụng.',
      'EXPIRED' => 'Voucher đã hết hạn.',
      'PRICE_CHANGED' => 'Giá đã thay đổi. Vui lòng kiểm tra lại giỏ.',
      'PRODUCT_UNAVAILABLE' => 'Sản phẩm không còn khả dụng.',
      'QUANTITY_INVALID' => 'Số lượng mua hoặc tồn kho không hợp lệ.',
      _ => 'Voucher không khả dụng hoặc mã không đúng.',
    };
  }

  void backToCart() {
    // Reuse the Cart already in the stack. Profile/direct entry uses the
    // existing named Cart route instead; no CartLine or callback is retained.
    final navigator = Navigator.of(context);
    var foundCart = false;
    navigator.popUntil((route) {
      foundCart = route.settings.name == '/cart';
      return foundCart || route.isFirst;
    });
    if (!foundCart) navigator.pushNamed('/cart');
  }

  Future<void> copy(WalletVoucher voucher) async {
    if (!canAct) return;
    if (voucher.code == null || voucher.code!.trim().isEmpty) {
      toast(context, 'Voucher mẫu này chưa có mã để sao chép.');
      return;
    }
    try {
      await (widget.copyCode?.call(voucher.code!) ??
          Clipboard.setData(ClipboardData(text: voucher.code!)));
      if (mounted && canAct) toast(context, 'Đã sao chép mã voucher.');
    } catch (_) {
      if (mounted && canAct) {
        toast(context, 'Không thể sao chép. Vui lòng thử lại.');
      }
    }
  }

  void exitVoucher(VoucherExitIntent intent) {
    if (!canAct) return;
    final store = CustomerScope.of(context);
    try {
      final changed = store.exitVoucher(intent);
      FocusScope.of(context).unfocus();
      if (changed) toast(context, 'Đã bỏ lựa chọn voucher.');
      backToCart();
    } on RepositoryException catch (error) {
      // A stale rendered target must never clear a newer selection/coupon.
      if (canAct) toast(context, error.message);
    }
  }

  Widget exitAction(LenlabStore store) {
    // Capture exactly the target displayed by this build, never at tap time.
    final intent = VoucherExitIntent(
      session: session!,
      expectedSelectionRevision: store.voucherSelectionRevision,
      expectedCampaignId: store.voucherExitCampaignId,
      expectedLegacyCouponCode: store.coupon.isEmpty ? null : store.coupon,
    );
    final legacy = intent.expectedLegacyCouponCode;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        width: double.infinity,
        child: TextButton(
          key: const ValueKey('voucher-exit'),
          onPressed: store.signedIn && !store.isSubmittingCod
              ? () => exitVoucher(intent)
              : null,
          style: TextButton.styleFrom(
            foregroundColor: P2.brown,
            backgroundColor: P2.cream,
            minimumSize: const Size(0, 56),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            textStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
              fontSize: 14,
              height: 20 / 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Không dùng voucher', textAlign: TextAlign.center),
              if (legacy != null)
                Text(
                  'Bỏ mã $legacy đang áp dụng',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                  ),
                )
              else if (intent.expectedCampaignId != null)
                const Text(
                  'Bỏ lựa chọn voucher hiện tại',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> refreshData() async {
    if (!canAct) return;
    final next = customerReload(context, () => source!.load());
    setState(() {
      request = next;
    });
    await next;
  }

  @override
  Widget build(BuildContext context) {
    final store = CustomerScope.of(context);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        toolbarHeight: 65,
        automaticallyImplyLeading: false,
        leadingWidth: 72,
        leading: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: HeaderBackButton(),
        ),
        title: const Text('Voucher của tôi'),
        actions: const [SizedBox(width: 72)],
      ),
      body: CustomerRefresh(
        onRefresh: refreshData,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (store.isEvaluatingVoucher)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Đang kiểm tra voucher',
                      ),
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: P2.rose,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        children: [
                          P2Asset.node(
                            '2026:4081',
                            'imgContainer1',
                            width: 31.975,
                            height: 26,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: code,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => apply(),
                              style: const TextStyle(
                                fontSize: 14,
                                color: Color(0xFF523A30),
                              ),
                              decoration: const InputDecoration(
                                hintText: 'Nhập mã voucher',
                                filled: false,
                                hintStyle: TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF523A30),
                                ),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          VoucherButton(
                            'Áp dụng',
                            apply: true,
                            onPressed: apply,
                          ),
                        ],
                      ),
                    ),
                    if (inputError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          inputError!,
                          style: const TextStyle(color: Color(0xFF7A2929)),
                        ),
                      ),
                    if (widget.direct == null)
                      exitAction(CustomerScope.of(context))
                    else
                      TextButton(
                        onPressed: () => Navigator.pop(context, ('', 0)),
                        child: const Text('Không dùng voucher'),
                      ),
                    if (widget.direct == null &&
                        CustomerScope.of(context).coupon.isNotEmpty &&
                        CustomerScope.of(context).checkoutLines.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Semantics(
                          liveRegion: true,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                CustomerScope.of(context).apiVoucherStale
                                    ? 'Giỏ hàng đã đổi. Vui lòng áp dụng lại mã để tính tiền.'
                                    : 'Tiền hàng sau giảm: ${money(CustomerScope.of(context).checkoutSubtotal - CustomerScope.of(context).checkoutDiscount)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: P2.ink,
                                ),
                              ),
                              const Text(
                                'Chưa gồm phí vận chuyển.',
                                style: TextStyle(fontSize: 12, color: P2.brown),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: FutureBuilder<List<WalletVoucher>>(
                  future: request,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(
                        child: CircularProgressIndicator(
                          semanticsLabel: 'Đang tải voucher',
                        ),
                      );
                    }
                    if (snapshot.hasError) {
                      return _message(
                        'Không thể tải voucher',
                        P2Button('Thử lại', onPressed: retry),
                      );
                    }
                    final vouchers = snapshot.data ?? [];
                    if (vouchers.isEmpty) {
                      return _message(
                        'Bạn chưa có voucher nào',
                        P2Button('Tải lại', onPressed: retry),
                      );
                    }
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 48),
                          itemCount: vouchers.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 16),
                          itemBuilder: (_, index) => VoucherCard(
                            voucher: vouchers[index],
                            layout: VoucherCardLayout.measure(
                              vouchers[index],
                              constraints.maxWidth - 32,
                              MediaQuery.textScalerOf(context),
                              Directionality.of(context),
                            ),
                            onUse: () => choose(vouchers[index]),
                            onCopy: () => copy(vouchers[index]),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _message(String title, Widget action) =>
      CustomerRefreshMessage(child: EmptyPanel(title, action: action));
}
