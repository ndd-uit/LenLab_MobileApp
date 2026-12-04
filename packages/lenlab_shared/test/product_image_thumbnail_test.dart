import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  const detail =
      'https://test.invalid/storage/v1/object/public/lenlab-images/owner/catalog/'
      '12345678-1234-1234-1234-123456789abc-detail.webp';
  const oldImage = 'https://test.invalid/legacy.png';

  testWidgets('catalog cards request the small image and can fall back', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: P2Asset(detail, thumbnail: true)),
    );
    final image = tester.widget<Image>(find.byType(Image));
    expect(
      (image.image as NetworkImage).url,
      detail.replaceFirst('-detail.webp', '-thumb.webp'),
    );
    final fallback = image.errorBuilder!(
      tester.element(find.byType(Image)),
      StateError('thumbnail unavailable'),
      null,
    ) as Image;
    expect((fallback.image as NetworkImage).url, detail);
  });

  testWidgets('detail views and older URLs still request the stored image', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: P2Asset(detail)));
    expect(
      (tester.widget<Image>(find.byType(Image)).image as NetworkImage).url,
      detail,
    );

    await tester.pumpWidget(
      const MaterialApp(home: P2Asset(oldImage, thumbnail: true)),
    );
    expect(
      (tester.widget<Image>(find.byType(Image)).image as NetworkImage).url,
      oldImage,
    );
  });
}
