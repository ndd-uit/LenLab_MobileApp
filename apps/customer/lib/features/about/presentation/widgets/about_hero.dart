import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class AboutHero extends StatelessWidget {
  const AboutHero({super.key, this.illustrativeHistory = false});
  final bool illustrativeHistory;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(32),
    child: Stack(
      children: [
        Positioned.fill(
          child: P2Asset.node(
            '2026:3774',
            'imgBackgroundShadow',
            fit: BoxFit.cover,
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Colors.black.withValues(alpha: .5),
                  Colors.transparent,
                ],
                stops: const [0, .4],
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(24, 152, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                illustrativeHistory ? 'SINCE 2021' : 'LENLAB',
                style: const TextStyle(
                  fontSize: 12,
                  height: 16 / 12,
                  letterSpacing: .6,
                  fontWeight: FontWeight.w700,
                  color: P2.checkoutButton,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Gửi ấm áp trong\ntừng mũi len',
                style: TextStyle(
                  fontSize: 32,
                  height: 1.25,
                  letterSpacing: -.8,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
