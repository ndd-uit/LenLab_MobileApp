import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:lenlab_shared/lenlab_shared.dart';

import 'qr_download_native.dart'
    if (dart.library.js_interop) 'qr_download_web.dart'
    as platform;

Future<bool> downloadPaymentQr(
  Uri url,
  String reference, {
  http.Client? client,
  Future<dynamic> Function()? loadImage,
}) async {
  if (url.scheme != 'https' ||
      url.host != 'vietqr.app' ||
      url.userInfo.isNotEmpty) {
    throw const RepositoryException('Liên kết QR không hợp lệ.');
  }
  final ownClient = client == null;
  final transport = client ?? http.Client();
  try {
    final response = loadImage == null
        ? await transport.get(url).timeout(const Duration(seconds: 20))
        : null;
    final payload = loadImage == null ? null : await loadImage();
    if (loadImage != null &&
        (payload is! Map ||
            payload['data'] is! String ||
            (payload['data'] as String).length > 7 * 1024 * 1024)) {
      throw const RepositoryException('Dữ liệu ảnh QR không hợp lệ.');
    }
    final bytes =
        response?.bodyBytes ?? base64Decode(payload['data'] as String);
    final png =
        bytes.length >= 8 &&
        bytes[0] == 137 &&
        bytes[1] == 80 &&
        bytes[2] == 78 &&
        bytes[3] == 71 &&
        bytes[4] == 13 &&
        bytes[5] == 10 &&
        bytes[6] == 26 &&
        bytes[7] == 10;
    final jpeg =
        bytes.length >= 3 &&
        bytes[0] == 255 &&
        bytes[1] == 216 &&
        bytes[2] == 255;
    if ((response != null && response.statusCode != 200) ||
        bytes.length > 5 * 1024 * 1024 ||
        (!png && !jpeg)) {
      throw const RepositoryException(
        'Không tải được ảnh QR. Vui lòng thử lại.',
      );
    }
    final safeReference = reference
        .replaceAll(RegExp('[^A-Za-z0-9_-]'), '')
        .substring(
          0,
          reference
              .replaceAll(RegExp('[^A-Za-z0-9_-]'), '')
              .length
              .clamp(0, 48),
        );
    return await platform.saveQr(
      bytes,
      'LENLAB-$safeReference.${png ? 'png' : 'jpg'}',
      png ? 'image/png' : 'image/jpeg',
    );
  } finally {
    if (ownClient) transport.close();
  }
}
