import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class BankTransferPaymentDialog extends StatefulWidget {
  const BankTransferPaymentDialog({
    super.key,
    required this.qrUrl,
    required this.bank,
    required this.holder,
    required this.account,
    required this.amount,
    required this.reference,
  });

  /// Used by checkout and order detail so both render the same backend data.
  static BankTransferPaymentDialog? fromResponse(Object? data) {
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
      qrUrl: url,
      bank: bank,
      holder: holder,
      account: account,
      amount: amount,
      reference: reference,
    );
  }

  final Uri qrUrl;
  final String bank;
  final String holder;
  final String account;
  final num amount;
  final String reference;

  @override
  State<BankTransferPaymentDialog> createState() =>
      _BankTransferPaymentDialogState();
}

class _BankTransferPaymentDialogState extends State<BankTransferPaymentDialog> {
  String? feedback;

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
                  const SizedBox(height: 14),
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
                  if (feedback != null) ...[
                    const SizedBox(height: 8),
                    Semantics(liveRegion: true, child: Text(feedback!)),
                  ],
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
