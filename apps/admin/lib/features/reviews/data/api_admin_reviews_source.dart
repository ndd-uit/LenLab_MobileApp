import '../../../data/admin_api.dart';
import 'admin_reviews_source.dart';

class ApiAdminReviewsSource
    implements AdminReviewsSource, AdminReviewReplyCommands {
  ApiAdminReviewsSource(this.api);
  final AdminApi api;

  @override
  Future<void> reply(String id, String message) async {
    await api.request(
      '/admin/manage/reviews/${Uri.encodeComponent(id)}',
      method: 'PATCH',
      body: {'admin_reply': message.trim()},
    );
  }

  @override
  Future<AdminReviewsResult> fetch(AdminReviewsQuery query) async {
    final rows = (await api.all('reviews')).cast<Map>();
    rows.sort(
      (a, b) => (b['created_at'] as String? ?? '').compareTo(
        a['created_at'] as String? ?? '',
      ),
    );
    return filterAdminReviews(
      rows
          .map((row) {
            final created = DateTime.tryParse(
              row['created_at'] as String? ?? '',
            )?.toLocal();
            return AdminReview(
              id: row['id'] as String,
              customerName:
                  row['users']?['full_name'] as String? ?? 'Khách hàng',
              productName: row['products']?['name'] as String? ?? 'Sản phẩm',
              rating: (row['rating'] as num).toInt(),
              comment: row['comment'] as String? ?? '',
              timeLabel: created == null
                  ? 'Chưa rõ thời gian'
                  : '${created.day}/${created.month}/${created.year}',
              status: row['is_visible'] == true
                  ? AdminReviewStatus.visible
                  : AdminReviewStatus.hidden,
              photos:
                  {
                        ...(row['photos'] as List? ?? const []),
                        ...(row['images'] as List? ?? const []),
                      }
                      .whereType<String>()
                      .where(api.acceptsImageUrl)
                      .toList(growable: false),
              networkPhotos: true,
              adminReply: row['admin_reply'] as String?,
            );
          })
          .toList(growable: false),
      query,
    );
  }
}
