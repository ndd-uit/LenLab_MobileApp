import 'package:flutter/material.dart';

class AdminCatalogImage extends StatelessWidget {
  const AdminCatalogImage(
    this.reference, {
    super.key,
    this.errorIconSize,
    this.fit = BoxFit.cover,
  });

  final BoxFit fit;
  final String reference;
  final double? errorIconSize;

  static final _bundledFile = RegExp(
    r'^[a-zA-Z0-9_-]+\.(png|jpe?g|webp|gif)$',
    caseSensitive: false,
  );

  @override
  Widget build(BuildContext context) {
    final value = reference.trim();
    final uri = Uri.tryParse(value);
    Widget unavailable() =>
        Center(child: Icon(Icons.broken_image_outlined, size: errorIconSize));
    if (_bundledFile.hasMatch(value)) {
      return Image.asset(
        'assets/figma/$value',
        package: 'lenlab_shared',
        fit: fit,
        errorBuilder: (_, _, _) => unavailable(),
      );
    }
    if (uri != null &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        (uri.scheme == 'https' ||
            (uri.scheme == 'http' &&
                (uri.host == 'localhost' || uri.host == '127.0.0.1')))) {
      return Image.network(
        value,
        fit: fit,
        webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
        errorBuilder: (_, _, _) => unavailable(),
      );
    }
    return unavailable();
  }
}
