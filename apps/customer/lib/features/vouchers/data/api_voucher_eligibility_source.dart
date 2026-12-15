import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../shared/data/customer_api.dart';

class ApiVoucherEligibilitySource implements VoucherEligibilitySource {
  ApiVoucherEligibilitySource(this.store, {CustomerApi? api})
    : api = api ?? CustomerApi(store);
  final LenlabStore store;
  final CustomerApi api;

  @override
  Future<VoucherEvaluation> evaluate(
    VoucherEvaluationContext context, {
    String? campaignId,
    String? code,
  }) async {
    if (context.lines.isEmpty) {
      return VoucherEvaluation(
        status: VoucherEligibilityStatus.ineligible,
        reason: 'EMPTY_SELECTION',
        contextKey: context.key,
      );
    }
    var resolvedCode = code?.trim();
    if (campaignId != null) {
      final campaigns = await api.request(
        '/vouchers/available',
        authenticated: false,
      );
      store.requireSession(context.session);
      if (campaigns is! List) {
        throw const RepositoryException('Dữ liệu voucher không hợp lệ.');
      }
      final matches = campaigns.whereType<Map>().where(
        (v) => v['id'] == campaignId,
      );
      resolvedCode = matches.isEmpty ? null : matches.first['code'] as String?;
    }
    if (resolvedCode == null || resolvedCode.isEmpty) {
      return VoucherEvaluation(
        status: VoucherEligibilityStatus.ineligible,
        reason: 'INVALID_SELECTION',
        contextKey: context.key,
      );
    }
    store.requireSession(context.session);
    final result = await api.request(
      '/vouchers/validate-for-me',
      method: 'POST',
      body: {'code': resolvedCode, 'subtotal': context.subtotal},
    );
    store.requireSession(context.session);
    if (result is! Map || result['isValid'] is! bool) {
      throw const RepositoryException('Dữ liệu voucher không hợp lệ.');
    }
    if (result['isValid'] != true) {
      return VoucherEvaluation(
        status: VoucherEligibilityStatus.ineligible,
        reason: result['reasonCode'] == 'CUSTOMER_QUOTA_EXHAUSTED'
            ? 'CUSTOMER_QUOTA_EXHAUSTED'
            : 'API_INELIGIBLE',
        contextKey: context.key,
      );
    }
    final discount = result['discount'];
    if (discount is! num ||
        !discount.isFinite ||
        discount != discount.truncate() ||
        discount < 0 ||
        discount > context.subtotal) {
      throw const RepositoryException('Số tiền giảm giá không hợp lệ.');
    }
    final voucher = result['voucher'];
    final validatedCode = voucher is Map && voucher['code'] is String
        ? (voucher['code'] as String).trim()
        : resolvedCode;
    if (validatedCode.isEmpty) {
      throw const RepositoryException('Mã voucher không hợp lệ.');
    }
    final id = voucher is Map ? voucher['id'] as String? : campaignId;
    return VoucherEvaluation(
      status: VoucherEligibilityStatus.eligible,
      reason: 'ELIGIBLE',
      validatedCode: validatedCode,
      contextKey: context.key,
      campaignId: id,
      itemsDiscountVnd: discount.toInt(),
    );
  }
}
