import 'faq_source.dart';
import '../../../shared/data/customer_api.dart';

import 'package:lenlab_shared/lenlab_shared.dart';

class ApiFaqSource implements FaqSource {
  ApiFaqSource(LenlabStore store) : api = CustomerApi(store);
  final CustomerApi api;
  @override
  Future<List<FaqItem>> load() async {
    final rows =
        await api.request('/content/faq', authenticated: false) as List;
    return rows.map((row) {
      final category = switch (row['category']) {
        'orders' => FaqCategory.orders,
        'payments' => FaqCategory.payments,
        'shipping' => FaqCategory.shipping,
        _ => FaqCategory.products,
      };
      return FaqItem(
        id: row['id'] as String,
        category: category,
        group: category == FaqCategory.products
            ? 'VỀ SẢN PHẨM'
            : 'VẬN CHUYỂN & ĐƠN HÀNG',
        question: row['question'] as String,
        answer: row['answer'] as String,
      );
    }).toList();
  }
}
