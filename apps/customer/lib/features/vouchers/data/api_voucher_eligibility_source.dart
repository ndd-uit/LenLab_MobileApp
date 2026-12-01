import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:lenlab_shared/lenlab_shared.dart';

class ApiVoucherEligibilitySource implements VoucherEligibilitySource {
  ApiVoucherEligibilitySource(this.store);
  final LenlabStore store;
  String? validatedCode;
  static const base = String.fromEnvironment(
    'LENLAB_API_URL',
    defaultValue: 'http://10.0.2.2:3000/api',
  );

  @override
  Future<VoucherEvaluation> evaluate(
    VoucherEvaluationContext context, {
    String? campaignId,
    String? code,
  }) async {
    if (context.lines.isEmpty) {
      return VoucherEvaluation(status: VoucherEligibilityStatus.ineligible, reason: 'EMPTY_SELECTION', contextKey: context.key);
    }
    try {
      var resolvedCode = code?.trim();
      if (campaignId != null) {
        final response = await http.get(Uri.parse('$base/vouchers/available')).timeout(const Duration(seconds: 15));
        if (response.statusCode != 200) throw const RepositoryException('Không thể tải voucher.');
        final campaigns = jsonDecode(utf8.decode(response.bodyBytes));
        if (campaigns is! List) throw const RepositoryException('Dữ liệu voucher không hợp lệ.');
        final matches = campaigns.whereType<Map>().where((v) => v['id'] == campaignId);
        resolvedCode = matches.isEmpty ? null : matches.first['code'] as String?;
      }
      if (resolvedCode == null || resolvedCode.isEmpty) {
        return VoucherEvaluation(status: VoucherEligibilityStatus.ineligible, reason: 'INVALID_SELECTION', contextKey: context.key);
      }
      final response = await http.post(Uri.parse('$base/vouchers/validate'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'code': resolvedCode, 'subtotal': context.subtotal}),
      ).timeout(const Duration(seconds: 15));
      store.requireSession(context.session);
      if (response.statusCode != 200 && response.statusCode != 201) throw const RepositoryException('Không thể kiểm tra voucher.');
      final result = jsonDecode(utf8.decode(response.bodyBytes));
      if (result is! Map || result['isValid'] is! bool) throw const RepositoryException('Dữ liệu voucher không hợp lệ.');
      if (result['isValid'] != true) {
        return VoucherEvaluation(status: VoucherEligibilityStatus.ineligible, reason: 'API_INELIGIBLE', contextKey: context.key);
      }
      final discount = result['discount'];
      if (discount is! num || !discount.isFinite || discount != discount.truncate() ||
          discount < 0 || discount > context.subtotal) {
        throw const RepositoryException('Số tiền giảm giá không hợp lệ.');
      }
      final voucher = result['voucher'];
      validatedCode = voucher is Map && voucher['code'] is String ? voucher['code'] as String : resolvedCode;
      final id = voucher is Map ? voucher['id'] as String? : campaignId;
      return VoucherEvaluation(status: VoucherEligibilityStatus.needsContext, reason: 'CHECKOUT_NOT_CONNECTED', contextKey: context.key,
        campaignId: id, itemsDiscountVnd: discount.toInt());
    } on TimeoutException {
      throw const RepositoryException('Kết nối quá thời gian.');
    } on http.ClientException {
      throw const RepositoryException('Không kết nối được backend.');
    } on FormatException {
      throw const RepositoryException('Dữ liệu voucher không hợp lệ.');
    }
  }
}
