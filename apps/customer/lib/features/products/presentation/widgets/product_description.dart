import 'package:flutter/material.dart';

import '../detail_styles.dart';

class ProductDescription extends StatefulWidget {
  const ProductDescription({
    super.key,
    required this.description,
    required this.detail,
  });

  final String description;
  final String detail;

  @override
  State<ProductDescription> createState() => _ProductDescriptionState();
}

class _ProductDescriptionState extends State<ProductDescription> {
  static const lineLimit = 3;
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final description = widget.description.trim();
    final detail = widget.detail.trim();
    final summary = description.isNotEmpty ? description : detail;
    if (summary.isEmpty) {
      return Text(
        'Sản phẩm len thủ công từ LENLAB.',
        style: detailSerif(16, weight: FontWeight.w400, height: 26 / 16),
      );
    }
    final extra = detail.isNotEmpty && !summary.contains(detail);
    final style = DefaultTextStyle.of(context).style
        .merge(detailSerif(16, weight: FontWeight.w400, height: 26 / 16));
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: summary, style: style),
          textDirection: Directionality.of(context),
          textAlign: TextAlign.justify,
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
          maxLines: lineLimit,
          ellipsis: '…',
        )..layout(maxWidth: constraints.maxWidth);
        final canExpand = extra || painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              summary,
              style: style,
              textAlign: TextAlign.justify,
              maxLines: expanded ? null : lineLimit,
              overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            ),
            if (expanded && extra) ...[
              const SizedBox(height: 8),
              Text(detail, style: style, textAlign: TextAlign.justify),
            ],
            if (canExpand)
              TextButton(
                onPressed: () => setState(() => expanded = !expanded),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  alignment: Alignment.centerLeft,
                ),
                child: Text(
                  expanded ? 'Thu gọn' : 'Xem thêm...',
                  style: const TextStyle(
                    color: detailText,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
