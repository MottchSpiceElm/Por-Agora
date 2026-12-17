import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:por_agora/api.dart';

void main() {
  test('Cadastro exige convite e login nunca o transmite', () async {
    final code = 'a' * 32;
    final doc = LegalNotice('aviso', 'termos', 'b' * 64, 'c' * 64);
    var sends = 0;
    final api = Api(
      httpClient: MockClient((req) async {
        sends++;
        final data = jsonDecode(req.body);
        if (req.url.path == '/login') {
          expect(data.containsKey('invite'), false);
          return http.Response('', 401);
        }
        expect(req.url.path, '/auth/register');
        expect(data['adult_confirmed'], isTrue);
        expect(data['terms_accepted'], isTrue);
        expect(data['privacy_accepted'], isTrue);
        expect(data['privacy_version'], doc.privacyVersion);
        expect(data['terms_version'], doc.termsVersion);
        expect(data.containsKey('accepted_at'), false);
        expect(data['invite'], code);
        return http.Response('', sends == 1 ? 403 : 410);
      }),
    );
    await expectLater(
      api.authenticate(true, 'lua', 'teste123'),
      throwsA(contains('32 caracteres')),
    );
    expect(sends, 0);
    await expectLater(
      api.authenticate(
        true,
        'lua',
        'teste123',
        documents: doc,
        adultConfirmed: true,
        accepted: true,
        invite: ' ${code.toUpperCase()} ',
      ),
      throwsA(contains('fechados')),
    );
    await expectLater(
      api.authenticate(
        true,
        'lua',
        'teste123',
        invite: code,
        documents: doc,
        adultConfirmed: true,
        accepted: true,
      ),
      throwsA(contains('inválido')),
    );
    await expectLater(
      api.authenticate(false, 'lua', 'teste123', invite: code),
      throwsA(contains('login')),
    );
    expect(sends, 3);
  });
}
