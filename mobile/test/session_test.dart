import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:por_agora/api.dart';
import 'package:por_agora/session.dart';

class Memory implements SessionStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> save(String? refresh) async {
    value = refresh;
  }
}

http.Response grant(int n) => http.Response(
  jsonEncode({
    'handle': 'ensaio',
    'token': 'access$n',
    'refresh_token': 'renew$n',
    'expires_in': 900,
  }),
  200,
);

void main() {
  test('Reabre com a credencial rotacionada e encerra a sessão', () async {
    final vault = Memory();
    final client = MockClient((req) async {
      if (req.url.path == '/login') return grant(1);
      expect(req.headers.containsKey('Authorization'), isFalse);
      if (req.url.path == '/refresh') {
        expect(jsonDecode(req.body), {'refresh_token': 'renew1'});
        return grant(2);
      }
      expect(req.url.path, '/logout');
      expect(jsonDecode(req.body), {'refresh_token': 'renew2'});
      return http.Response('', 204);
    });
    final first = Api(store: vault, httpClient: client);
    await first.authenticate(false, 'ensaio', 'ficticia');
    expect(vault.value, 'renew1');
    final next = Api(store: vault, httpClient: client);
    expect(await next.restore(), isTrue);
    expect(vault.value, 'renew2');
    expect(next.token, 'access2');
    expect(await next.logout(), isTrue);
    expect(vault.value, isNull);
    expect(await next.restore(), isFalse);
  });
  test('Requisições simultâneas compartilham uma renovação', () async {
    int renewals = 0;
    final api = Api(
      store: Memory(),
      httpClient: MockClient((req) async {
        if (req.url.path == '/login') return grant(1);
        if (req.url.path == '/refresh') {
          renewals++;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return grant(2);
        }
        return req.headers['Authorization'] == 'Bearer access2'
            ? http.Response('[]', 200)
            : http.Response('', 401);
      }),
    );
    await api.authenticate(false, 'ensaio', 'ficticia');
    await Future.wait([api.call('/feed'), api.call('/feed')]);
    expect(renewals, 1);
  });
  test('Erro de rede preserva a credencial e revogação a remove', () async {
    final vault = Memory()..value = 'renew1';
    var offline = true;
    final api = Api(
      store: vault,
      httpClient: MockClient((req) async {
        if (offline) throw http.ClientException('offline');
        return http.Response('', 401);
      }),
    );
    await expectLater(api.restore(), throwsA(isA<http.ClientException>()));
    expect(vault.value, 'renew1');
    offline = false;
    expect(await api.restore(), isFalse);
    expect(vault.value, isNull);
  });
  test(
    'Sair offline limpa o aparelho e informa que a revogação está pendente',
    () async {
      final vault = Memory()..value = 'renew1';
      final api = Api(
        store: vault,
        httpClient: MockClient((req) async {
          if (req.url.path == '/refresh') return grant(2);
          throw http.ClientException('offline');
        }),
      );
      expect(await api.restore(), isTrue);
      expect(await api.logout(), isFalse);
      expect(vault.value, isNull);
      expect(api.token, isEmpty);
    },
  );
}
