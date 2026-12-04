import 'dart:async';

import 'package:flutter/foundation.dart';

import 'admin_coupon_fields.dart';
import 'admin_fixed_coupon_source.dart';
import 'admin_percentage_coupon_source.dart';

enum AdminVoucherPublication { draft, published, hidden }

class AdminVoucherRecord {
  const AdminVoucherRecord({
    required this.id,
    required this.version,
    required this.fields,
    this.publication = AdminVoucherPublication.draft,
    this.usedCount,
  });
  final String id;
  final int version;
  final AdminCouponFields fields;
  final AdminVoucherPublication publication;
  final int? usedCount;
}

/// Admin RAM metadata only. Publication never evaluates eligibility or usage.
abstract class AdminVoucherSource extends ChangeNotifier {
  List<AdminVoucherRecord> get items;
  FutureOr<void> load() {}
  void reset();
  FutureOr<AdminVoucherRecord> save(
    AdminCouponFields fields, {
    String? id,
    int? expectedVersion,
  });
  FutureOr<void> publication(
    String id,
    int expectedVersion,
    AdminVoucherPublication next,
  );
}

class MockAdminVoucherSource extends AdminVoucherSource {
  final _items = <AdminVoucherRecord>[];
  @override
  List<AdminVoucherRecord> get items => List.unmodifiable(_items);
  int _next = 1;
  bool failNext = false;
  @override
  void reset() {
    _items.clear();
    notifyListeners();
  }

  void _checkFailure() {
    if (failNext) {
      failNext = false;
      throw StateError('Không thể lưu voucher. Vui lòng thử lại.');
    }
  }

  static DateTime? date(String? text) {
    if (text == null) return null;
    final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(text);
    if (m == null) return null;
    final d = int.parse(m[1]!), mo = int.parse(m[2]!), y = int.parse(m[3]!);
    final value = DateTime.utc(y, mo, d);
    return value.year == y && value.month == mo && value.day == d
        ? value
        : null;
  }

  static void validate(AdminCouponFields f, {bool publish = false}) {
    if (f.code != null && !RegExp(r'^[A-Z0-9]+$').hasMatch(f.code!)) {
      throw ArgumentError('Mã chỉ gồm A-Z và 0-9; để trống nếu chọn bằng ID.');
    }
    if ((f.minimumOrder != null && f.minimumOrder! < 0) ||
        (f.quantityLimit != null && f.quantityLimit! <= 0)) {
      throw ArgumentError('Minimum không âm; giới hạn số lượng phải dương.');
    }
    if (f case final AdminFixedCoupon fixed) {
      if ((fixed.amount != null && fixed.amount! <= 0) ||
          (publish && fixed.amount == null)) {
        throw ArgumentError('Giá trị giảm phải dương.');
      }
    } else if (f case final AdminPercentageCoupon percent) {
      if ((percent.percentage != null &&
              (percent.percentage! <= 0 || percent.percentage! > 100)) ||
          (percent.maximumDiscount != null && percent.maximumDiscount! <= 0) ||
          (publish &&
              (percent.percentage == null ||
                  percent.maximumDiscount == null))) {
        throw ArgumentError(
          'Phần trăm 1–100; mức giảm tối đa phải dương và tường minh khi publish.',
        );
      }
    } else {
      throw ArgumentError('Loại voucher chưa hỗ trợ.');
    }
    final start = date(f.startDateLabel), end = date(f.expiryDateLabel);
    if ((f.startDateLabel != null && start == null) ||
        (f.expiryDateLabel != null && end == null) ||
        (start != null && end != null && !end.isAfter(start))) {
      throw ArgumentError('Ngày dd/mm/yyyy hợp lệ; kết thúc sau bắt đầu.');
    }
    if (publish &&
        (f.minimumOrder == null ||
            f.quantityLimit == null ||
            start == null ||
            end == null)) {
      throw ArgumentError(
        'Cần minimum, giới hạn số lượng và hai ngày tường minh trước publish.',
      );
    }
  }

  @override
  AdminVoucherRecord save(
    AdminCouponFields fields, {
    String? id,
    int? expectedVersion,
  }) {
    validate(fields);
    final index = id == null ? -1 : _items.indexWhere((v) => v.id == id);
    if (id != null &&
        (index < 0 ||
            _items[index].version != expectedVersion ||
            _items[index].publication != AdminVoucherPublication.draft)) {
      throw StateError('Voucher đã đổi hoặc không còn là bản nháp.');
    }
    if (fields.code != null &&
        _items.any((v) => v.id != id && v.fields.code == fields.code)) {
      throw ArgumentError('Mã voucher đã tồn tại.');
    }
    _checkFailure();
    final record = AdminVoucherRecord(
      id: id ?? 'admin-voucher-${_next++}',
      version: index < 0 ? 1 : _items[index].version + 1,
      fields: fields,
    );
    if (index < 0) {
      _items.add(record);
    } else {
      _items[index] = record;
    }
    notifyListeners();
    return record;
  }

  @override
  void publication(
    String id,
    int expectedVersion,
    AdminVoucherPublication next,
  ) {
    final index = _items.indexWhere((v) => v.id == id);
    if (index < 0 || _items[index].version != expectedVersion) {
      throw StateError('Voucher đã thay đổi.');
    }
    final old = _items[index];
    final valid = next == AdminVoucherPublication.published
        ? old.publication != AdminVoucherPublication.published
        : next == AdminVoucherPublication.hidden &&
              old.publication == AdminVoucherPublication.published;
    if (!valid) throw StateError('Không cho phép đổi trạng thái này.');
    if (next == AdminVoucherPublication.published) {
      validate(old.fields, publish: true);
    }
    _checkFailure();
    _items[index] = AdminVoucherRecord(
      id: id,
      version: old.version + 1,
      fields: old.fields,
      publication: next,
    );
    notifyListeners();
  }
}
