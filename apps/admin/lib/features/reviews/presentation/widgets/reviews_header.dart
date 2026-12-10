import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

import '../../../../shared/widgets/admin_list_styles.dart';
import 'review_card.dart';

class ReviewsHeader extends StatelessWidget {
  const ReviewsHeader({
    super.key,
    required this.search,
    required this.onSearch,
    required this.stars,
    required this.onStars,
    this.onRefresh,
    this.onMenu,
    this.controlsOnly = false,
  });
  final TextEditingController search;
  final ValueChanged<String> onSearch;
  final int? stars;
  final ValueChanged<int?> onStars;
  final VoidCallback? onRefresh;
  final VoidCallback? onMenu;
  final bool controlsOnly;
  @override
  Widget build(BuildContext context) => Container(
    padding: controlsOnly ? const EdgeInsets.all(12) : adminHeaderPadding,
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: adminListBorder)),
    ),
    child: LayoutBuilder(
      builder: (context, c) {
        final title = Row(
          children: [
            if (onMenu != null)
              IconButton(
                tooltip: 'Mở menu quản trị',
                onPressed: onMenu,
                icon: const Icon(Icons.menu, color: adminListInk),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Đánh giá sản phẩm',
                    style: TextStyle(
                      fontSize: 24,
                      height: 32 / 24,
                      fontWeight: FontWeight.bold,
                      color: adminListInk,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    onRefresh == null
                        ? 'Chỉ xem đánh giá; chưa hỗ trợ duyệt, ẩn hoặc phản hồi.'
                        : 'Xem đánh giá của khách hàng và phản hồi với tư cách LENLAB.',
                    style: const TextStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      color: adminListMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
        final input = TextField(
          key: const ValueKey('reviews-search'),
          controller: search,
          onChanged: onSearch,
          style: const TextStyle(fontSize: 14, color: adminListInk),
          decoration: InputDecoration(
            hintText: 'Tìm tên, sản phẩm...',
            hintStyle: const TextStyle(color: adminListMuted, fontSize: 14),
            filled: true,
            fillColor: const Color(0xFFF9FAFB),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            prefixIcon: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: reviewAsset('imgContainer8', 13.5, 13.5),
            ),
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Xóa tìm kiếm',
                    onPressed: () {
                      search.clear();
                      onSearch('');
                    },
                    icon: const Icon(Icons.close, size: 16),
                  ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
            ),
          ),
        );
        final filter = PopupMenuButton<int>(
          key: const ValueKey('reviews-stars'),
          tooltip: 'Lọc theo sao',
          position: PopupMenuPosition.under,
          onSelected: (value) => onStars(value == 0 ? null : value),
          itemBuilder: (_) => [
            for (var value = 0; value <= 5; value++)
              PopupMenuItem(
                value: value,
                child: DropdownOption(
                  selected: value == (stars ?? 0),
                  child: Text(value == 0 ? 'Tất cả số sao' : '$value sao'),
                ),
              ),
          ],
          child: Container(
            constraints: const BoxConstraints(minHeight: adminControlSize),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFD1D5DB)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                reviewAsset('imgContainer9', 13.5, 9),
                const SizedBox(width: 8),
                Text(
                  stars == null ? 'Lọc theo sao' : '$stars sao',
                  style: const TextStyle(fontSize: 14, color: adminListInk),
                ),
              ],
            ),
          ),
        );
        final controls = Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(width: c.maxWidth < 300 ? c.maxWidth : 264, child: input),
            filter,
            if (onRefresh != null)
              IconButton(
                tooltip: 'Tải lại đánh giá',
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh),
              ),
          ],
        );
        if (!controlsOnly) return title;
        return c.maxWidth >= 600
            ? Row(
                children: [
                  SizedBox(width: 320, height: adminControlSize, child: input),
                  const Spacer(),
                  filter,
                  const SizedBox(width: 12),
                  if (onRefresh != null)
                    IconButton(
                      tooltip: 'Tải lại đánh giá',
                      onPressed: onRefresh,
                      icon: const Icon(Icons.refresh),
                    ),
                ],
              )
            : controls;
      },
    ),
  );
}
