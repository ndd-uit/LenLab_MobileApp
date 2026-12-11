import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lenlab_shared/lenlab_shared.dart';
import 'package:lenlab_customer/shared/data/customer_api.dart';
import 'package:lenlab_customer/features/address_book/data/api_address_source.dart';

class _Auth implements CustomerAuthSource {
  @override
  Future<CustomerIdentity> signIn({
    required String identity,
    required String password,
  }) async =>
      const CustomerIdentity(id: 'u1', name: 'Test', accessToken: 'token');
  @override
  Future<CustomerIdentity> register({
    required String name,
    required String identity,
    required String password,
  }) => signIn(identity: identity, password: password);
}

void main() {
  late LenlabStore store;
  setUp(() async {
    store = LenlabStore(authSource: _Auth());
    await store.signIn(identity: 'test', password: 'test');
  });
  tearDown(() => store.dispose());
  test(
    'guests can read a public feed without an authorization header',
    () async {
      store.logout();
      final api = CustomerApi(
        store,
        client: MockClient((request) async {
          expect(request.headers['authorization'], isNull);
          return http.Response('[{"id":"banner"}]', 200);
        }),
      );
      expect(await api.request('/content/banners', authenticated: false), [
        {'id': 'banner'},
      ]);
    },
  );
  test('authenticated API propagates server validation messages', () async {
    final api = CustomerApi(
      store,
      baseUrl: 'http://test/api',
      client: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer token');
        return http.Response(
          jsonEncode({
            'message': ['Địa chỉ không hợp lệ'],
          }),
          400,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await expectLater(
      api.request('/addresses'),
      throwsA(
        isA<RepositoryException>().having(
          (e) => e.message,
          'message',
          'Địa chỉ không hợp lệ',
        ),
      ),
    );
  });
  test(
    'API preserves nested Nest validation, quota and rate limit errors',
    () async {
      for (final entry in {
        400: ['Câu hỏi không hợp lệ'],
        429: 'Bạn gửi quá nhanh. Vui lòng thử lại sau một phút.',
        503: 'Trợ lý AI đang đạt giới hạn sử dụng.',
      }.entries) {
        final api = CustomerApi(
          store,
          client: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'statusCode': entry.key,
                'error': {'message': entry.value},
              }),
              entry.key,
              headers: {'content-type': 'application/json; charset=utf-8'},
            ),
          ),
        );
        await expectLater(
          api.request('/chatbot/conversation', method: 'POST'),
          throwsA(
            isA<RepositoryException>().having(
              (e) => e.message,
              'message',
              entry.value is List
                  ? (entry.value as List).join('\n')
                  : entry.value,
            ),
          ),
        );
      }
    },
  );
  test('a late response cannot populate a different session', () async {
    final response = Completer<http.Response>();
    final started = Completer<void>();
    final api = CustomerApi(
      store,
      client: MockClient((_) async {
        started.complete();
        return response.future;
      }),
    );
    final pending = api.request('/addresses');
    final assertion = expectLater(pending, throwsA(isA<RepositoryException>()));
    await started.future;
    store.logout();
    response.complete(http.Response('[]', 200));
    await assertion;
  });
  test(
    'address edit uses server identity and updates persisted records',
    () async {
      var name = 'Tên cũ';
      final api = CustomerApi(
        store,
        baseUrl: 'http://test/api',
        client: MockClient((request) async {
          if (request.method == 'PATCH') {
            expect(request.url.path, '/api/addresses/a1');
            name = (jsonDecode(request.body) as Map)['name'] as String;
            return http.Response(jsonEncode({'id': 'a1'}), 200);
          }
          expect(request.method, 'GET');
          return http.Response(
            jsonEncode([
              {
                'id': 'a1',
                'recipient_name': name,
                'phone': '0000000000',
                'province': 'Test Province',
                'district': 'Test District',
                'ward': 'Test Ward',
                'address_detail': 'Test Street',
                'is_default': true,
              },
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      final source = ApiAddressSource(store, api: api);
      final original = (await source.load()).single;
      expect(original.id, 'a1');
      final saved = await source.save(
        const Address(
          name: 'Tên mới',
          phone: '0000000000',
          city: 'Test Province',
          district: 'Test District',
          ward: 'Test Ward',
          street: 'Test Street',
        ),
        replacing: original,
      );
      expect(saved.id, 'a1');
      expect(saved.ownerId, 'u1');
      expect(store.addresses.single.name, 'Tên mới');
    },
  );
}
