import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_customer/features/reviews/data/api_review_source.dart';
import 'package:lenlab_customer/shared/data/customer_api.dart';
import 'package:lenlab_shared/lenlab_shared.dart';

class _Auth implements CustomerAuthSource {
  @override
  Future<CustomerIdentity> signIn({
    required String identity,
    required String password,
  }) async =>
      CustomerIdentity(id: identity, name: identity, accessToken: identity);

  @override
  Future<CustomerIdentity> register({
    required String name,
    required String identity,
    required String password,
  }) => signIn(identity: identity, password: password);
}

ReviewDraft _draft(List<List<int>> signatures) => ReviewDraft(
  orderId: 'order',
  productId: 'product',
  authorId: 'customer-a',
  rating: 5,
  text: 'Review',
  photos: [
    for (final (index, bytes) in signatures.indexed)
      ReviewPhoto(name: 'photo-$index', bytes: Uint8List.fromList(bytes)),
  ],
);

const _jpeg = [255, 216, 255];
const _png = [137, 80, 78, 71, 13, 10, 26, 10];
const _webp = [82, 73, 70, 70, 0, 0, 0, 0, 87, 69, 66, 80];

void main() {
  late LenlabStore store;
  setUp(() async {
    store = LenlabStore(authSource: _Auth());
    await store.signIn(identity: 'customer-a', password: 'test');
  });
  tearDown(() => store.dispose());

  ApiPostPurchaseReviewSource source(
    Future<http.Response> Function(http.Request) respond,
  ) => ApiPostPurchaseReviewSource(
    store,
    api: CustomerApi(
      store,
      baseUrl: 'http://test/api',
      client: MockClient(respond),
    ),
  );

  test('uploads all supported types and sends the resulting links', () async {
    final mimes = <String>[];
    final review = source((request) async {
      expect(request.headers['authorization'], 'Bearer customer-a');
      final body = jsonDecode(request.body) as Map;
      if (request.url.path == '/api/media') {
        mimes.add(body['mime'] as String);
        expect(body['purpose'], 'review');
        return http.Response(
          '{"url":"https://example.test/img${mimes.length}"}',
          201,
        );
      }
      expect(request.url.path, '/api/products/product/reviews');
      expect(body['photos'], [
        'https://example.test/img1',
        'https://example.test/img2',
        'https://example.test/img3',
      ]);
      return http.Response('{}', 201);
    });
    await review.save(_draft([_jpeg, _png, _webp]));
    expect(mimes, ['image/jpeg', 'image/png', 'image/webp']);
  });

  test('unsupported image is rejected before any photo uploads', () async {
    final review = source((_) async => throw StateError('Unexpected request'));
    await expectLater(
      review.save(
        _draft([
          _png,
          [1, 2, 3],
        ]),
      ),
      throwsA(isA<RepositoryException>()),
    );
  });

  test(
    'late upload cannot submit a review or upload again after account change',
    () async {
      final started = Completer<void>();
      final upload = Completer<http.Response>();
      var calls = 0;
      final review = source((request) {
        calls++;
        expect(request.url.path, '/api/media');
        started.complete();
        return upload.future;
      });
      final pending = review.save(_draft([_webp, _png]));
      final failed = expectLater(pending, throwsA(isA<RepositoryException>()));
      await started.future;
      store.logout();
      await store.signIn(identity: 'customer-b', password: 'test');
      upload.complete(http.Response('{"url":"https://example.test/img"}', 201));
      await failed;
      expect(calls, 1);
    },
  );
}
