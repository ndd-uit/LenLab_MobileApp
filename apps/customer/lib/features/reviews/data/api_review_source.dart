import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../shared/data/customer_api.dart';

class ApiReviewSource implements ReviewSource {
  ApiReviewSource(this.store) : api = CustomerApi(store);
  final LenlabStore store;
  final CustomerApi api;
  @override
  Future<ReviewCollection> load(String productId) async {
    final rows = await api.request(
      '/products/${Uri.encodeComponent(productId)}/reviews',
      authenticated: false,
    ) as List;
    final reviews = rows.map((r) {
      final user = r['users'] is Map ? r['users'] as Map : const {};
      final name = user['full_name'] as String? ?? 'Khách hàng';
      return ProductReview(
        id: r['id'] as String,
        productId: productId,
        orderId: r['order_id'] as String?,
        authorId: r['user_id'] as String?,
        name: name,
        adminReply: r['admin_reply'] as String?,
        initials: name
            .trim()
            .split(RegExp(r'\s+'))
            .take(2)
            .where((v) => v.isNotEmpty)
            .map((v) => v[0])
            .join()
            .toUpperCase(),
        rating: (r['rating'] as num).toInt(),
        text: r['comment'] as String? ?? r['content'] as String? ?? '',
        helpful: (r['helpful_count'] as num?)?.toInt(),
        date: DateTime.tryParse(r['created_at'] as String? ?? ''),
        avatar: user['avatar'] as String?,
        photos: ((r['photos'] ?? r['images']) as List? ?? []).cast<String>(),
        starAssets: List.generate(
          5,
          (i) => i < (r['rating'] as num) ? 'imgIcon4' : 'imgIcon11',
        ),
      );
    }).toList();
    store.cacheProductReviews(productId, reviews);
    return ReviewCollection(productId: productId, reviews: reviews);
  }
}

class ApiPostPurchaseReviewSource implements PostPurchaseReviewSource {
  ApiPostPurchaseReviewSource(this.store, {CustomerApi? api})
    : api = api ?? CustomerApi(store);
  final LenlabStore store;
  final CustomerApi api;
  @override
  Future<void> save(ReviewDraft draft) async {
    final actor = store.captureSession();
    final mimes = [for (final photo in draft.photos) _mime(photo)];
    final urls = <String>[];
    for (var i = 0; i < draft.photos.length; i++) {
      final photo = draft.photos[i];
      store.requireSession(actor);
      urls.add(
        await api.upload(
          photo.bytes,
          'review',
          mime: mimes[i],
          name: photo.name,
        ),
      );
    }
    store.requireSession(actor);
    await api.request(
      '/products/${Uri.encodeComponent(draft.productId)}/reviews',
      method: 'POST',
      body: {
        'orderId': draft.orderId,
        'rating': draft.rating,
        'comment': draft.text,
        'photos': urls,
      },
    );
  }

  String _mime(ReviewPhoto photo) {
    final bytes = photo.bytes;
    bool matches(int offset, List<int> signature) =>
        bytes.length >= offset + signature.length &&
        signature.asMap().entries.every(
          (entry) => bytes[offset + entry.key] == entry.value,
        );
    if (matches(0, const [137, 80, 78, 71, 13, 10, 26, 10])) {
      return 'image/png';
    }
    if (matches(0, const [255, 216, 255])) {
      return 'image/jpeg';
    }
    if (matches(0, const [82, 73, 70, 70]) &&
        matches(8, const [87, 69, 66, 80])) {
      return 'image/webp';
    }
    throw RepositoryException('${photo.name}: Chọn ảnh JPG, PNG hoặc WebP.');
  }
}
