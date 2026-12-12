import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/qr_download.dart';
import '../../../../app/customer_scope.dart';
import '../../../../shared/data/customer_api.dart';

import '../../../../shared/widgets/bank_payment_deadline.dart';

class BankTransferPaymentDialog extends StatefulWidget {
  const BankTransferPaymentDialog({
    super.key,
    required this.qrUrl,
    required this.bank,
    required this.holder,
    required this.account,
    required this.amount,
    required this.reference,
    this.expiresAt,
    this.serverTime,
    this.checkPayment,
    this.orderCode,
  });

  /// Used by checkout and order detail so both render the same backend data.
  static BankTransferPaymentDialog? fromResponse(
    Object? data, {
    Future<bool> Function()? checkPayment,
  }) {
    if (data is! Map) return null;
    final rawUrl = data['qrUrl'];
    final url = rawUrl is String ? Uri.tryParse(rawUrl) : null;
    final bank = data['bank'];
    final holder = data['holder'];
    final account = data['account'];
    final amount = data['amount'];
    final reference = data['reference'];
    if (url == null ||
        url.scheme != 'https' ||
        url.host != 'vietqr.app' ||
        bank is! String ||
        bank.isEmpty ||
        holder is! String ||
        holder.isEmpty ||
        account is! String ||
        account.isEmpty ||
        amount is! num ||
        !amount.isFinite ||
        amount <= 0 ||
        reference is! String ||
        reference.isEmpty) {
      return null;
    }
    return BankTransferPaymentDialog(
      checkPayment: checkPayment,
      orderCode: data['orderCode'] is String
          ? data['orderCode'] as String
          : null,
      qrUrl: url,
      bank: bank,
      holder: holder,
      account: account,
      amount: amount,
      reference: reference,
      expiresAt: DateTime.tryParse(data['expiresAt'] as String? ?? ''),
      serverTime: DateTime.tryParse(data['serverTime'] as String? ?? ''),
    );
  }

  final Uri qrUrl;
  final Future<bool> Function()? checkPayment;
  final String bank;
  final String holder;
  final String account;
  final num amount;
  final DateTime? expiresAt, serverTime;
  final String reference;
  final String? orderCode;

  @override
  State<BankTransferPaymentDialog> createState() =>
      _BankTransferPaymentDialogState();
}

class _BankTransferPaymentDialogState extends State<BankTransferPaymentDialog>
    with WidgetsBindingObserver {
  Timer? timer;
  bool checking = false;
  bool confirmed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    schedule();
  }

  void schedule() {
    timer?.cancel();
    if (mounted &&
        !confirmed &&
        widget.checkPayment != null &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      timer = Timer(const Duration(seconds: 5), check);
    }
  }

  Future<void> check() async {
    if (!mounted || checking || confirmed || widget.checkPayment == null)
      return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        ModalRoute.of(context)?.isCurrent != true) {
      schedule();
      return;
    }
    checking = true;
    try {
      final paid = await widget.checkPayment!();
      if (mounted && paid) setState(() => confirmed = true);
    } catch (_) {
      // A network failure never confirms payment; retry the server later.
    } finally {
      checking = false;
      if (mounted) schedule();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(check());
    } else {
      timer?.cancel();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  String? feedback;
  bool downloading = false;

  Future<void> downloadQr() async {
    if (downloading) return;
    setState(() {
      downloading = true;
      feedback = null;
    });
    try {
      final code = widget.orderCode;
      if (kIsWeb && code == null) {
        throw const RepositoryException('Vui lòng mở lại mã QR để tải ảnh.');
      }
      final api = code == null ? null : CustomerApi(CustomerScope.of(context));
      final saved = await downloadPaymentQr(
        widget.qrUrl,
        widget.reference,
        loadImage: api == null
            ? null
            : () => api.request(
                '/payments/bank-transfer/${Uri.encodeComponent(code!)}/qr-image',
              ),
      );
      if (mounted && saved)
        setState(
          () => feedback =
              !kIsWeb && defaultTargetPlatform == TargetPlatform.android
              ? 'Đã lưu ảnh QR. Mở thư viện ảnh để chọn mã.'
              : 'Đã tải ảnh QR.',
        );
    } catch (_) {
      if (mounted)
        setState(
          () =>
              feedback = 'Không tải được ảnh QR. Kiểm tra kết nối và thử lại.',
        );
    } finally {
      if (mounted) setState(() => downloading = false);
    }
  }

  Future<void> openBankApp() async {
    final app = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Chọn app ngân hàng của bạn',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            for (final bank in const [
              ('mb', 'MB Bank'),
              ('bidv', 'BIDV SmartBanking'),
              ('icb', 'VietinBank iPay'),
              ('acb', 'ACB ONE'),
              ('ocb', 'OCB OMNI'),
            ])
              ListTile(
                leading: const Icon(Icons.account_balance_outlined),
                title: Text(bank.$2),
                onTap: () => Navigator.pop(context, bank.$1),
              ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(
                'Nếu không mở được app, hãy tải QR rồi chọn ảnh trong app ngân hàng.',
              ),
            ),
          ],
        ),
      ),
    );
    if (app == null || !mounted) return;
    final receiver = switch (widget.bank.toUpperCase()) {
      'MB' || 'MBBANK' => 'mb',
      'VCB' || 'VIETCOMBANK' => 'vcb',
      'BIDV' => 'bidv',
      'ICB' || 'VIETINBANK' => 'icb',
      'ACB' => 'acb',
      'OCB' => 'ocb',
      _ => null,
    };
    if (receiver == null) {
      setState(
        () =>
            feedback = 'Ngân hàng nhận chưa hỗ trợ mở app. Bạn hãy tải ảnh QR.',
      );
      return;
    }
    final uri = Uri.https('dl.vietqr.io', '/pay', {
      'app': app,
      'ba': '${widget.account}@$receiver',
      'am': widget.amount.round().toString(),
      'tn': widget.reference,
      'bn': widget.holder,
      'url': 'https://www.vietqr.io/deeplink',
    });
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (mounted && !opened)
        setState(
          () => feedback = 'Không mở được app ngân hàng. Bạn hãy tải ảnh QR.',
        );
    } catch (_) {
      if (mounted)
        setState(
          () => feedback = 'Không mở được app ngân hàng. Bạn hãy tải ảnh QR.',
        );
    }
    // Opening another app never confirms payment. Poll the backend on resume.
  }

  Future<void> copy(String label, String value) async {
    String message;
    try {
      await Clipboard.setData(ClipboardData(text: value));
      message = 'Đã sao chép ${label.toLowerCase()}.';
    } catch (_) {
      message = 'Không thể sao chép. Bạn có thể chọn và sao chép văn bản.';
    }
    if (mounted) setState(() => feedback = message);
  }

  @override
  Widget build(BuildContext context) {
    if (confirmed) return BankPaymentSuccessDialog(amount: widget.amount);
    final expiry = widget.expiresAt;
    if (expiry != null) {
      return BankPaymentDeadline(
        expiresAt: expiry,
        serverTime: widget.serverTime,
        builder: (context, remaining) => remaining <= Duration.zero
            ? AlertDialog(
                title: const Text('Đã hết thời gian thanh toán'),
                content: const Text(
                  'Vui lòng quay về đơn hàng để xem trạng thái. Nếu đã chuyển tiền, hãy liên hệ Hỗ trợ.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Về đơn hàng'),
                  ),
                ],
              )
            : content(context, remaining),
      );
    }
    return content(context, null);
  }

  Widget content(BuildContext context, Duration? remaining) {
    final theme = Theme.of(context);
    final divider = P2.brown.withValues(alpha: .16);
    return Dialog(
      backgroundColor: P2.cream,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      constraints: const BoxConstraints(maxWidth: 416),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Chuyển khoản ngân hàng',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: P2.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Đơn đang chờ xác nhận thanh toán.',
                    style: TextStyle(color: P2.brown),
                  ),
                  if (remaining != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      bankPaymentRemainingLabel(remaining),
                      style: const TextStyle(
                        color: P2.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: divider),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          'Số tiền chuyển khoản',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: P2.brown),
                        ),
                        Text(
                          money(widget.amount),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: P2.ink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final size = constraints.constrainWidth(288);
                            return Center(
                              child: Image.network(
                                widget.qrUrl.toString(),
                                width: size,
                                height: size,
                                fit: BoxFit.contain,
                                semanticLabel: 'Mã VietQR chuyển khoản',
                                webHtmlElementStrategy:
                                    WebHtmlElementStrategy.prefer,
                                loadingBuilder: (context, child, progress) =>
                                    progress == null
                                    ? child
                                    : SizedBox(
                                        height: size,
                                        child: const Center(
                                          child: CircularProgressIndicator(
                                            semanticsLabel:
                                                'Đang tải mã VietQR',
                                          ),
                                        ),
                                      ),
                                errorBuilder: (_, _, _) => const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 12),
                                  child: Text(
                                    'Không tải được mã QR. Bạn có thể dùng thông tin bên dưới.',
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 2,
                    runSpacing: 8,
                    children: [
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: P2.brown,
                          iconSize: 16,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: downloading ? null : downloadQr,
                        icon: downloading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.download_outlined),
                        label: Text(downloading ? 'Đang tải…' : 'Lưu QR'),
                      ),
                      if (defaultTargetPlatform == TargetPlatform.android)
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: P2.brown,
                            iconSize: 16,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            textStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: openBankApp,
                          icon: const Icon(Icons.account_balance_outlined),
                          label: const Text('Mở ngân hàng'),
                        ),
                    ],
                  ),
                  if (feedback != null) ...[
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(feedback!, textAlign: TextAlign.center),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    widget.bank,
                    style: const TextStyle(
                      color: P2.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SelectableText(widget.holder),
                  const SizedBox(height: 4),
                  copyRow('Số tài khoản', widget.account),
                  Divider(height: 1, color: divider),
                  copyRow('Nội dung chuyển khoản', widget.reference),
                  const SizedBox(height: 6),
                  const Text(
                    'Chuyển đúng số tiền và nội dung để đơn được đối soát.',
                    style: TextStyle(color: P2.brown, height: 1.4),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: divider),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: P2.checkoutButton,
                foregroundColor: P2.ink,
                minimumSize: const Size(0, 48),
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Về đơn hàng'),
            ),
          ),
        ],
      ),
    );
  }

  Widget copyRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: P2.brown)),
              const SizedBox(height: 3),
              SelectableText(
                value,
                style: const TextStyle(
                  color: P2.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'Sao chép ${label.toLowerCase()}',
          onPressed: () => copy(label, value),
          icon: const Icon(Icons.content_copy_outlined, size: 18),
          color: P2.ink,
        ),
      ],
    ),
  );
}

/// Shown only after an authenticated backend response confirms the payment.
class BankPaymentSuccessDialog extends StatelessWidget {
  const BankPaymentSuccessDialog({super.key, required this.amount});
  final num amount;

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: P2.cream,
    scrollable: true,
    icon: const Icon(
      Icons.check_circle_rounded,
      color: Color(0xFF3F7045),
      size: 64,
    ),
    title: Semantics(
      liveRegion: true,
      child: const Text('Thanh toán thành công!', textAlign: TextAlign.center),
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(money(amount), style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        const Text(
          'LENLAB đã nhận được xác nhận thanh toán. Bạn có thể theo dõi đơn hàng trong chi tiết đơn.',
          textAlign: TextAlign.center,
        ),
      ],
    ),
    actionsAlignment: MainAxisAlignment.center,
    actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
    actions: [
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: P2.checkoutButton,
          foregroundColor: P2.ink,
          minimumSize: const Size(160, 48),
        ),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Xem đơn hàng'),
      ),
    ],
  );
}
