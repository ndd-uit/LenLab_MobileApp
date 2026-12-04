import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../review_styles.dart';
import '../../../../app/customer_scope.dart';

class ReviewCard extends StatelessWidget {
  const ReviewCard({super.key, required this.review, this.last = false});
  final ProductReview review;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final gradient = switch (review.initials) {
      'MA' => const [Color(0xFF60A5FA), Color(0xFFA855F7)],
      'HP' => const [Color(0xFFFB923C), Color(0xFFEC4899)],
      _ => const [Color(0xFF4ADE80), Color(0xFF14B8A6)],
    };
    return Container(
      padding: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(color: reviewRed.withValues(alpha: .2)),
              ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (review.avatar != null)
                ClipOval(
                  child: review.avatar!.startsWith('https://')
                      ? Image.network(
                          review.avatar!,
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.person_outline),
                        )
                      : P2Asset.node(
                          review.assetNode,
                          review.avatar!,
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                        ),
                )
              else
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: gradient,
                    ),
                  ),
                  child: Text(
                    review.initials,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: Color(0xFF1C1510),
                    ),
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      review.name,
                      style: P2
                          .serif(14, color: reviewRed, weight: FontWeight.w700)
                          .copyWith(height: 20 / 14),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Semantics(
                          label: '${review.rating} sao',
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final star in review.starAssets)
                                Padding(
                                  padding: const EdgeInsets.only(right: 2),
                                  child: P2Asset.node(
                                    review.assetNode,
                                    star,
                                    width: 11.667,
                                    height: 11.083,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Container(
                          width: 4,
                          height: 4,
                          decoration: const BoxDecoration(
                            color: Color(0xFFB9AB9D),
                            shape: BoxShape.circle,
                          ),
                        ),
                        Text(
                          review.dateLabel,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 16 / 12,
                            color: reviewText,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            review.text,
            style: P2.serif(14, color: reviewRed).copyWith(height: 22.75 / 14),
          ),
          if (review.hasImages) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final photo in review.localPhotos)
                  _ReviewThumbnail(
                    label: 'Xem ảnh đánh giá của ${review.name}',
                    image: (fit) => Image.memory(
                      photo.bytes,
                      fit: fit,
                      cacheWidth: fit == BoxFit.cover ? 240 : null,
                      errorBuilder: (_, _, _) =>
                          const _UnavailableReviewPhoto(),
                    ),
                  ),
                for (final photo in review.photos)
                  _ReviewThumbnail(
                    label: 'Xem ảnh đánh giá của ${review.name}',
                    image: (fit) =>
                        photo.startsWith('https://') ||
                            photo.startsWith('http://')
                        ? Image.network(
                            photo,
                            fit: fit,
                            errorBuilder: (_, _, _) =>
                                const _UnavailableReviewPhoto(),
                          )
                        : P2Asset.node(review.assetNode, photo, fit: fit),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (CustomerScope.of(context).repository is MockLenlabRepository)
                InkWell(
                  onTap: () => reviewNotice(
                    context,
                    'Chưa gửi lượt hữu ích trong bản dùng thử.',
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        reviewAsset('imgContainer3', 14, 13.333),
                        const SizedBox(width: 6),
                        Text(
                          review.helpful == null
                              ? 'Hữu ích'
                              : 'Hữu ích (${review.helpful})',
                          style: const TextStyle(
                            fontSize: 12,
                            height: 16 / 12,
                            fontWeight: FontWeight.w500,
                            color: reviewText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (review.purchased) ...[
                const Text(
                  '|',
                  style: TextStyle(fontSize: 12, color: reviewText),
                ),
                Text(
                  'Đã mua hàng',
                  style: P2
                      .serif(12, color: P2.green)
                      .copyWith(height: 16 / 12),
                ),
              ],
              if (review.variant != null) ...[
                const Text(
                  '|',
                  style: TextStyle(fontSize: 12, color: reviewText),
                ),
                Text(
                  'Phân loại: ${review.variant}',
                  style: P2
                      .serif(12, color: reviewText)
                      .copyWith(height: 16 / 12),
                ),
              ],
            ],
          ),
          if (review.adminReply?.trim().isNotEmpty ?? false)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: P2.rose,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('LENLAB phản hồi:\n${review.adminReply}'),
            ),
        ],
      ),
    );
  }
}

class _ReviewThumbnail extends StatelessWidget {
  const _ReviewThumbnail({required this.label, required this.image});

  final String label;
  final Widget Function(BoxFit fit) image;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showDialog<void>(
            context: context,
            builder: (context) => Dialog(
              insetPadding: const EdgeInsets.all(16),
              backgroundColor: P2.cream,
              child: SizedBox(
                width: 720,
                height: MediaQuery.sizeOf(context).height * .78,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        tooltip: 'Đóng ảnh',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: InteractiveViewer(
                          child: SizedBox.expand(child: image(BoxFit.contain)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          child: SizedBox(width: 80, height: 80, child: image(BoxFit.cover)),
        ),
      ),
    ),
  );
}

class _UnavailableReviewPhoto extends StatelessWidget {
  const _UnavailableReviewPhoto();

  @override
  Widget build(BuildContext context) =>
      const Center(child: Icon(Icons.broken_image_outlined, color: P2.brown));
}
