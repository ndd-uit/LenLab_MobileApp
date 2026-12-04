import 'package:lenlab_shared/lenlab_shared.dart';

import '../../orders/data/api_order_source.dart';

class ReviewOrderSource {
  ReviewOrderSource(this.store);
  final LenlabStore store;
  Future<Order> load(String orderId) async {
    store.requireCustomer();
    final actor = store.captureSession();
    // Guard before and after the simulated request; never load an arbitrary seed.
    if (store.repository is! MockLenlabRepository) {
      final order = await ApiOrderDetailSource(ApiOrders(store)).load(orderId);
      if (order == null || order.state != OrderState.delivered)
        throw const RepositoryException('Chỉ có thể đánh giá đơn đã giao.');
      store.requireSession(actor);
      return store.reviewOrder(orderId);
    }
    store.reviewOrder(orderId);
    if (store.repository case final MockLenlabRepository mock) {
      await mock.operation('reviewEligibility');
    } else {
      throw const RepositoryException(
        'Chưa cấu hình nguồn đơn hàng để đánh giá.',
      );
    }
    store.requireSession(actor);
    return store.reviewOrder(orderId);
  }
}
