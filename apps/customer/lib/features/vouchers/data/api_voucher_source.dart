import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:lenlab_shared/lenlab_shared.dart';
import 'voucher_source.dart';

class ApiVoucherSource implements VoucherSource {
  ApiVoucherSource(this.store);
  final LenlabStore store;
  static const base = String.fromEnvironment('LENLAB_API_URL', defaultValue: 'http://10.0.2.2:3000/api');
  @override
  Future<List<WalletVoucher>> load() async {
    final stamp = store.captureSession();
    try {
      final response = await http.get(Uri.parse('$base/vouchers/available')).timeout(const Duration(seconds: 15));
      if (!store.isCurrentSession(stamp)) throw const RepositoryException('Phiên đọc voucher đã thay đổi.');
      if (response.statusCode != 200) throw const RepositoryException('Không thể tải voucher.');
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! List) throw const RepositoryException('Dữ liệu voucher không hợp lệ.');
      return data.map((entry) {
        if (entry is! Map || entry['id'] is! String || entry['code'] is! String) throw const RepositoryException('Dữ liệu voucher không hợp lệ.');
        final code = entry['code'] as String;
        final type = entry['discount_type'] as String? ?? '';
        final value = (entry['discount_value'] as num?) ?? 0;
        final minimum = (entry['min_order_amount'] as num?) ?? 0;
        final end = DateTime.tryParse(entry['end_date'] as String? ?? '');
        return WalletVoucher(id: entry['id'] as String, code: code, kind: WalletVoucherKind.discount, label: code,
          title: type == 'percent' ? 'Giảm ${value.toStringAsFixed(0)}%' : 'Giảm ${money(value)}',
          description: 'Đơn tối thiểu ${money(minimum)}',
          expiry: end == null ? '' : 'HSD: ${end.day}/${end.month}/${end.year}',
          status: end != null && end.isBefore(DateTime.now()) ? WalletVoucherStatus.expired : WalletVoucherStatus.available);
      }).toList();
    } on TimeoutException {
      throw const RepositoryException('Kết nối quá thời gian.');
    } on http.ClientException {
      throw const RepositoryException('Không kết nối được backend.');
    } on FormatException {
      throw const RepositoryException('Dữ liệu voucher không hợp lệ.');
    }
  }
}
