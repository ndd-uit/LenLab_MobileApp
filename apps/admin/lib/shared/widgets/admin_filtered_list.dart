import 'package:flutter/material.dart';

import 'admin_list_styles.dart';

/// Keep the controls visible while the results scroll independently.
class AdminFilteredList extends StatelessWidget {
  const AdminFilteredList({
    super.key,
    required this.filters,
    required this.children,
    this.controller,
    this.spacing = 24,
  });

  final Widget filters;
  final List<Widget> children;
  final ScrollController? controller;
  final double spacing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final results = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
      if (!constraints.hasBoundedHeight) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            filters,
            SizedBox(height: spacing),
            results,
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: adminPagePadding.copyWith(bottom: spacing / 2),
            child: filters,
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: controller,
              padding: adminPagePadding.copyWith(top: spacing / 2),
              child: results,
            ),
          ),
        ],
      );
    },
  );
}
