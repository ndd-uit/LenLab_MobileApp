import 'dart:convert';
import 'dart:typed_data';

import 'admin_order_summary.dart';

Uint8List selectedOrdersCsv(Iterable<AdminOrderSummary> orders) {
  final csv = StringBuffer(
    '\uFEFFMã đơn,Ngày đặt,Tổng tiền (VND),Thanh toán,Trạng thái\r\n',
  );
  for (final order in orders) {
    final date = order.placedAt?.toIso8601String().split('T').first ?? '';
    final payment = order.payment == AdminOrderPayment.cod
        ? 'COD'
        : 'Chuyển khoản';
    csv.write(
      [
        _csvCell(order.displayCode),
        _csvCell(date),
        order.total,
        _csvCell(payment),
        _csvCell(order.status.label),
      ].join(','),
    );
    csv.write('\r\n');
  }
  return Uint8List.fromList(utf8.encode(csv.toString()));
}

String _csvCell(String value) {
  // Keep codes beginning with spreadsheet formula characters as plain text.
  final safe = RegExp(r'^[\s\uFEFF]*[=+@-]|^[\t\r\n]').hasMatch(value)
      ? "'$value"
      : value;
  return '"${safe.replaceAll('"', '""')}"';
}
