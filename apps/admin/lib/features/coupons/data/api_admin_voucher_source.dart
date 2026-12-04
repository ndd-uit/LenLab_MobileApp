import '../../../data/admin_api.dart';
import 'admin_coupon_fields.dart';
import 'admin_fixed_coupon_source.dart';
import 'admin_percentage_coupon_source.dart';
import 'admin_voucher_source.dart';

class ApiAdminVoucherSource extends AdminVoucherSource {
  ApiAdminVoucherSource(this.api);
  final AdminApi api;
  List<AdminVoucherRecord> _items = const [];
  int _revision = 0;
  int _session = 0;
  bool _disposed = false;

  @override
  List<AdminVoucherRecord> get items => _items;

  @override
  void reset() {
    _session++;
    _revision++;
    _items = const [];
    notifyListeners();
  }

  @override
  Future<void> load() async {
    final revision = ++_revision;
    final rows = await api.all('vouchers');
    if (_disposed || revision != _revision) return;
    _items = List.unmodifiable([
      for (final row in rows.cast<Map<String, dynamic>>())
        if (row['discount_type'] == 'fixed' ||
            row['discount_type'] == 'percent')
          _record(row),
    ]);
    notifyListeners();
  }

  @override
  Future<AdminVoucherRecord> save(
    AdminCouponFields fields, {
    String? id,
    int? expectedVersion,
  }) async {
    final session = _session;
    final code = fields.code;
    if (code == null || code.isEmpty) {
      throw ArgumentError('Nhập mã voucher để lưu vào hệ thống.');
    }
    MockAdminVoucherSource.validate(fields, publish: true);
    if (id != null) {
      final old = _current(id, expectedVersion);
      if (old.publication != AdminVoucherPublication.draft) {
        throw StateError('Chỉ có thể sửa nội dung của bản nháp.');
      }
    }
    final fixed = fields is AdminFixedCoupon;
    final row = await api.request(
      id == null ? '/admin/manage/vouchers' : '/admin/manage/vouchers/$id',
      method: id == null ? 'POST' : 'PATCH',
      body: {
        if (id != null) 'expected_version': expectedVersion,
        'code': code,
        'discount_type': fixed ? 'fixed' : 'percent',
        'discount_value': fixed
            ? fields.amount
            : (fields as AdminPercentageCoupon).percentage,
        if (fields is AdminPercentageCoupon)
          'max_discount': fields.maximumDiscount,
        'min_order_amount': fields.minimumOrder,
        'usage_limit': fields.quantityLimit,
        'start_date': _startOfDay(fields.startDateLabel!).toIso8601String(),
        'end_date': _startOfDay(fields.expiryDateLabel!)
            .add(const Duration(days: 1))
            .subtract(const Duration(milliseconds: 1))
            .toIso8601String(),
        'publication': 'draft',
        'status': 'active',
      },
    );
    return _replace(_record(row as Map<String, dynamic>), session);
  }

  @override
  Future<void> publication(
    String id,
    int expectedVersion,
    AdminVoucherPublication next,
  ) async {
    final session = _session;
    final old = _current(id, expectedVersion);
    final publishing = next == AdminVoucherPublication.published;
    if (publishing) {
      if (old.publication == next) throw StateError('Voucher đã được công bố.');
      MockAdminVoucherSource.validate(old.fields, publish: true);
    } else if (next != AdminVoucherPublication.hidden ||
        old.publication != AdminVoucherPublication.published) {
      throw StateError('Không cho phép đổi trạng thái này.');
    }
    final row = await api.request(
      '/admin/manage/vouchers/$id',
      method: 'PATCH',
      body: {
        'expected_version': expectedVersion,
        'publication': publishing ? 'public' : 'draft',
        'status': publishing ? 'active' : 'inactive',
      },
    );
    _replace(_record(row as Map<String, dynamic>), session);
  }

  AdminVoucherRecord _current(String id, int? version) {
    final match = items.where((row) => row.id == id).firstOrNull;
    if (match == null || match.version != version) {
      throw StateError('Voucher đã thay đổi. Hãy tải lại danh sách.');
    }
    return match;
  }

  Future<void> delete(String id, int expectedVersion) async {
    if (_disposed) return;
    final session = _session;
    _current(id, expectedVersion);
    await api.request(
      '/admin/manage/vouchers/${Uri.encodeComponent(id)}?expectedVersion=$expectedVersion',
      method: 'DELETE',
    );
    if (!_disposed && session == _session) {
      _revision++;
      _items = List.unmodifiable(items.where((row) => row.id != id));
      notifyListeners();
    }
  }

  AdminVoucherRecord _replace(AdminVoucherRecord value, int session) {
    if (!_disposed && session == _session) {
      _revision++;
      _items = List.unmodifiable([
        value,
        ...items.where((row) => row.id != value.id),
      ]);
      notifyListeners();
    }
    return value;
  }

  static const _vietnamOffset = Duration(hours: 7);
  static DateTime _startOfDay(String value) =>
      MockAdminVoucherSource.date(value)!.subtract(_vietnamOffset);

  static String? _date(Object? value) {
    final instant = DateTime.tryParse(value?.toString() ?? '');
    if (instant == null) return null;
    final date = instant.toUtc().add(_vietnamOffset);
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${pad(date.day)}/${pad(date.month)}/${date.year}';
  }

  static AdminVoucherRecord _record(Map<String, dynamic> row) {
    int? whole(String key) {
      final v = row[key];
      return v is num && v == v.truncate() ? v.toInt() : null;
    }

    final code = row['code'] as String?;
    final minimum = whole('min_order_amount');
    final limit = whole('usage_limit');
    final start = _date(row['start_date']), end = _date(row['end_date']);
    final fields = row['discount_type'] == 'fixed'
        ? AdminFixedCoupon(
            code: code,
            amount: whole('discount_value'),
            minimumOrder: minimum,
            quantityLimit: limit,
            startDateLabel: start,
            expiryDateLabel: end,
          )
        : AdminPercentageCoupon(
            code: code,
            percentage: whole('discount_value'),
            maximumDiscount: whole('max_discount'),
            minimumOrder: minimum,
            quantityLimit: limit,
            startDateLabel: start,
            expiryDateLabel: end,
          );
    return AdminVoucherRecord(
      id: row['id'] as String,
      version: (row['version'] as num).toInt(),
      fields: fields,
      usedCount: whole('used_count'),
      publication: row['status'] != 'active'
          ? AdminVoucherPublication.hidden
          : row['publication'] == 'public'
          ? AdminVoucherPublication.published
          : AdminVoucherPublication.draft,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
