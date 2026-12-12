import 'package:flutter/services.dart';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/features/checkout/data/qr_download.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('vn.lenlab/payments');
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );
  test(
    'downloads the actual QR image and handles document picker cancellation',
    () async {
      MethodCall? call;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (value) async {
            call = value;
            return false;
          });
      final client = MockClient(
        (_) async =>
            http.Response.bytes([137, 80, 78, 71, 13, 10, 26, 10], 200),
      );
      expect(
        await downloadPaymentQr(
          Uri.parse('https://vietqr.app/img?amount=30000'),
          'LEN00012',
          client: client,
        ),
        false,
      );
      expect(call?.method, 'saveQr');
      expect(call?.arguments['filename'], 'LENLAB-LEN00012.png');
      expect(call?.arguments['mime'], 'image/png');
    },
  );
  test('never saves an error page or an untrusted QR URL', () async {
    final client = MockClient(
      (_) async => http.Response('<html>unavailable</html>', 200),
    );
    await expectLater(
      downloadPaymentQr(
        Uri.parse('https://vietqr.app/img'),
        'LEN00012',
        client: client,
      ),
      throwsA(isA<RepositoryException>()),
    );
    await expectLater(
      downloadPaymentQr(
        Uri.parse('https://other.test/img'),
        'LEN00012',
        client: client,
      ),
      throwsA(isA<RepositoryException>()),
    );
  });
  test(
    'saves server-provided bytes without fetching the cross-origin image',
    () async {
      MethodCall? call;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (value) async {
            call = value;
            return true;
          });
      final client = MockClient(
        (_) async => throw StateError('No external fetch'),
      );
      final bytes = [137, 80, 78, 71, 13, 10, 26, 10];
      expect(
        await downloadPaymentQr(
          Uri.parse('https://vietqr.app/img'),
          'LEN00012',
          client: client,
          loadImage: () async => {
            'data': base64Encode(bytes),
            'mime': 'image/png',
          },
        ),
        isTrue,
      );
      expect(call?.arguments['bytes'], bytes);
      await expectLater(
        downloadPaymentQr(
          Uri.parse('https://vietqr.app/img'),
          'LEN00012',
          client: client,
          loadImage: () async => {
            'data': base64Encode(utf8.encode('<html>error</html>')),
          },
        ),
        throwsA(isA<RepositoryException>()),
      );
    },
  );
}
