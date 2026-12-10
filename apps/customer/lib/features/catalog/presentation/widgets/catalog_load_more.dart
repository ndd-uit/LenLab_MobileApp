import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class CatalogLoadMore extends StatelessWidget {
  const CatalogLoadMore({
    super.key,
    required this.shown,
    required this.total,
    required this.onLoadMore,
  });
  final int shown, total;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Column(
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            shown < total
                ? 'Đang hiển thị $shown/$total sản phẩm'
                : 'Đã hiển thị tất cả $total sản phẩm',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, height: 1.5, color: P2.brown),
          ),
        ),
        if (shown < total) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const ValueKey('catalog-load-more'),
            onPressed: onLoadMore,
            style: OutlinedButton.styleFrom(
              foregroundColor: P2.brown,
              side: const BorderSide(color: P2.brown),
              minimumSize: const Size(200, 48),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: const StadiumBorder(),
            ),
            icon: const Icon(Icons.expand_more_rounded, size: 22),
            label: const Text('Xem thêm'),
          ),
        ],
      ],
    ),
  );
}
