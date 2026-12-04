import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lenlab_customer/features/reviews/data/review_photo_picker.dart';

class _TestImagePicker extends ImagePicker {
  @override
  Future<List<XFile>> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
    bool requestFullMetadata = true,
  }) async {
    expect(limit, 2);
    return [
      XFile.fromData(
        Uint8List.fromList([1, 2, 3]),
        name: 'review.png',
      ),
    ];
  }
}

void main() {
  test('review gallery reads picked bytes on the current platform', () async {
    final gallery = GalleryReviewPhotoPicker(picker: _TestImagePicker());
    final photos = await gallery.pick(remaining: 2);
    expect(photos.single.bytes, [1, 2, 3]);
  });
}
