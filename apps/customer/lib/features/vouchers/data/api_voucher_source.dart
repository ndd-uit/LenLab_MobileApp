import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../shared/data/customer_api.dart';
import 'voucher_source.dart';

class ApiVoucherSource implements VoucherSource {
  ApiVoucherSource(this.store);
  final LenlabStore store;
  @override
  Future<List<WalletVoucher>> load() async {
    final authenticated = store.currentUser != null;
    final data = await CustomerApi(store).request(
      authenticated ? '/vouchers/mine' : '/vouchers/available',
      authenticated: authenticated,
    );
    if (data is! List)
      throw const RepositoryException('Dữ liệu voucher không hợp lệ.');
    return data.map((entry) {
      if (entry is! Map || entry['id'] is! String || entry['code'] is! String)
        throw const RepositoryException('Dữ liệu voucher không hợp lệ.');
      final code = entry['code'] as String;
      final type = entry['discount_type'] as String? ?? '';
      final value = (entry['discount_value'] as num?) ?? 0;
      final minimum = (entry['min_order_amount'] as num?) ?? 0;
      final end = DateTime.tryParse(entry['end_date'] as String? ?? '');
      return WalletVoucher(
        id: entry['id'] as String,
        code: code,
        kind: WalletVoucherKind.discount,
        label: code,
        title: type == 'percent'
            ? 'Giảm ${value.toStringAsFixed(0)}%'
            : 'Giảm ${money(value)}',
        description: 'Đơn tối thiểu ${money(minimum)}',
        expiry: end == null ? '' : 'HSD: ${end.day}/${end.month}/${end.year}',
        status: entry['customer_limit_reached'] == true
            ? WalletVoucherStatus.customerLimitReached
            : end != null && end.isBefore(DateTime.now())
            ? WalletVoucherStatus.expired
            : WalletVoucherStatus.available,
      );
    }).toList();
  }
}
