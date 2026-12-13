import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../shared/data/customer_api.dart';
import 'voucher_source.dart';

class ApiVoucherSource implements VoucherSource {
  ApiVoucherSource(this.store);
  final LenlabStore store;
  static bool isCurrentOffer(Object? entry, DateTime now) {
    if (entry is! Map || entry['customer_limit_reached'] == true) return false;
    final start = DateTime.tryParse(entry['start_date'].toString());
    final end = DateTime.tryParse(entry['end_date'].toString());
    if (start == null ||
        end == null ||
        now.isBefore(start) ||
        now.isAfter(end)) {
      return false;
    }
    final limit = entry['usage_limit'];
    final used = entry['used_count'] ?? 0;
    return limit == null || (limit is num && used is num && used < limit);
  }

  @override
  Future<List<WalletVoucher>> load({bool offersOnly = false}) async {
    final authenticated = store.currentUser != null;
    final data = await CustomerApi(store).request(
      authenticated ? '/vouchers/mine' : '/vouchers/available',
      authenticated: authenticated,
    );
    if (data is! List) {
      throw const RepositoryException('Dữ liệu voucher không hợp lệ.');
    }
    final now = DateTime.now();
    return data.where((entry) => !offersOnly || isCurrentOffer(entry, now)).map(
      (entry) {
        if (entry is! Map ||
            entry['id'] is! String ||
            entry['code'] is! String) {
          throw const RepositoryException('Dữ liệu voucher không hợp lệ.');
        }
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
          expiry: end == null ? '' : '${end.day}/${end.month}/${end.year}',
          status: entry['customer_limit_reached'] == true
              ? WalletVoucherStatus.customerLimitReached
              : end != null && end.isBefore(now)
              ? WalletVoucherStatus.expired
              : WalletVoucherStatus.available,
        );
      },
    ).toList();
  }
}
