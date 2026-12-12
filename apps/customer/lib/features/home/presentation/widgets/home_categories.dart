import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/navigation.dart';

import '../home_styles.dart';
import '../../data/home_content.dart';

class HomeCategories extends StatelessWidget {
  const HomeCategories({super.key, this.labels, this.icons = const {}});
  final List<String>? labels;
  final Map<String, String> icons;

  String _categoryName(String label) => switch (label) {
    'Đồ trang trí' => 'Decor',
    'Thời trang len' => 'Thời trang',
    _ => label,
  };

  @override
  Widget build(BuildContext context) {
    final labels =
        this.labels ?? homeCategories.map((item) => item.label).toList();
    if (labels.isEmpty) return const SizedBox.shrink();
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    const labelStyle = TextStyle(
      fontFamily: homeFont,
      fontSize: 12,
      height: 1.25,
      fontWeight: FontWeight.w600,
      color: P2.brown,
      letterSpacing: 0,
    );
    final widths = <double>[];
    var rowHeight = 111.0;
    for (final label in labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: labelStyle),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      widths.add(
        math.max(96 * math.max(1, scale), painter.width.ceilToDouble() + 2),
      );
      rowHeight = math.max(rowHeight, 80 + 8 + painter.height + 8);
      painter.dispose();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Danh mục',
            style: P2
                .serif(20, color: P2.green, weight: FontWeight.w700)
                .copyWith(height: 1.4, letterSpacing: -.5),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: rowHeight,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: {
                ...ScrollConfiguration.of(context).dragDevices,
                PointerDeviceKind.mouse,
              },
            ),
            child: ListView.separated(
              key: ValueKey(
                this.labels == null ? 'home-categories' : 'home-api-categories',
              ),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemCount: labels.length,
              itemBuilder: (context, index) {
                final label = labels[index];
                final item = homeCategories.firstWhere(
                  (item) =>
                      _categoryName(item.label).toLowerCase() ==
                      _categoryName(label).toLowerCase(),
                  orElse: () => homeCategories.first,
                );
                return SizedBox(
                  width: widths[index],
                  child: InkWell(
                    onTap: () => go(
                      context,
                      '/products',
                      this.labels == null ? _categoryName(label) : label,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    child: Column(
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: P2.cream,
                            border: Border.all(color: P2.brown.withValues(alpha: .55), width: 1.5),
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x40000000),
                                offset: Offset(0, 4),
                                blurRadius: 2,
                              ),
                            ],
                          ),
                          child: this.labels != null
                              ? CategoryIcon(value: icons[label] ?? 'default')
                              : P2Asset.node(
                                  '2026:664',
                                  item.icon,
                                  width: item.width,
                                  height: item.height,
                                ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          style: labelStyle,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 2.65),
      ],
    );
  }
}
