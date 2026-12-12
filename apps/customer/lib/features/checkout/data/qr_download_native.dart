import 'dart:typed_data';

import 'package:flutter/services.dart';

Future<bool> saveQr(Uint8List bytes, String filename, String mime) async =>
    await const MethodChannel('vn.lenlab/payments').invokeMethod<bool>(
      'saveQr',
      {'bytes': bytes, 'filename': filename, 'mime': mime},
    ) ??
    false;
