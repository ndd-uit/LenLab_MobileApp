import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../home_styles.dart';

class HomeFeaturedBadge extends StatelessWidget {
  const HomeFeaturedBadge({super.key, required this.label, required this.sale});

  final String label;
  final bool sale;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        color: sale ? const Color(0xE6FF1111) : const Color(0x99000000),
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: homeFont,
            fontSize: 10,
            height: 1.5,
            letterSpacing: .25,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    ),
  );
}
