import 'package:flutter/material.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/app/navigation.dart';

import '../home_styles.dart';

class HomeHero extends StatelessWidget {
  const HomeHero({
    super.key,
    this.imageUrl,
    this.imageLabel,
    this.link,
    this.showDefaultLink = true,
    this.linkBottomInset = 16.5,
  });
  final bool showDefaultLink;
  final double linkBottomInset;

  final String? imageUrl, imageLabel, link;
  static const aspectRatio = 358 / 508.696;

  static NetworkImage networkImage(String url) => NetworkImage(
    url,
    webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
  );

  static const _defaultImage = P2Asset(
    'home-knit-hero.jpg',
    label: 'Áo len đan và cuộn len',
  );

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(15),
    child: AspectRatio(
      aspectRatio: aspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (imageUrl case final url?)
            Image(
              key: ValueKey(url),
              image: networkImage(url),
              semanticLabel: imageLabel,
              fit: BoxFit.cover,
              frameBuilder: (_, child, frame, _) => frame == null
                  ? const ColoredBox(
                      color: P2.rose,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : child,
              errorBuilder: (_, _, _) => const ColoredBox(
                color: P2.rose,
                child: Center(child: Text('Không tải được ảnh banner')),
              ),
            )
          else
            _defaultImage,
          if (link != null || showDefaultLink)
            Positioned(
              bottom: linkBottomInset,
              left: 0,
              right: 0,
              child: Center(
                child: SizedBox(
                  width: 142,
                  child: InkWell(
                    onTap: () => go(context, link ?? '/about'),
                    borderRadius: BorderRadius.circular(99),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Center(
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 31),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFAC638)
                                .withValues(alpha: .45),
                            border: Border.all(
                              color: const Color(0xFFFAC638)
                                  .withValues(alpha: .6),
                              width: 2,
                            ),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Text(
                            'Xem thêm',
                            style: TextStyle(
                              fontFamily: homeFont,
                              fontSize: 15,
                              height: 1.2,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
