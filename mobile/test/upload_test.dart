import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:por_agora/api.dart';
import 'package:por_agora/main.dart' show Compose;
import 'session_test.dart' show Memory, grant;

class RetryApi extends Api {
  final attempts = <String>[];
  final first = Completer<void>();
  @override
  Future<void> upload(XFile photo, RowData body, UploadAttempt attempt) async {
    attempts.add(attempt.key);
    attempt.progress(42);
    if (attempts.length == 1) {
      await first.future;
      throw TimeoutException('offline');
    }
  }
}

void main() {
  testWidgets('Progresso, falha e reenvio do mesmo rascunho', (t) async {
    final api = RetryApi();
    t.view.physicalSize = const Size(380, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    var done = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Compose(
            api,
            () => done++,
            selectPhoto: () async =>
                XFile.fromData(Uint8List.fromList([1, 2, 3])),
          ),
        ),
      ),
    );
    await t.tap(find.text('Escolher na galeria'));
    await t.pump();
    await t.enterText(find.byType(TextField), 'Teste');
    await t.ensureVisible(find.text('Confirmar troca'));
    await t.pump();
    await t.tap(find.text('Confirmar troca'));
    await t.pump();
    expect(find.text('Enviando · 42%'), findsOneWidget);
    api.first.complete();
    await t.pumpAndSettle();
    expect(api.attempts, hasLength(1));
    expect(find.text('Teste'), findsOneWidget);
    await t.ensureVisible(find.text('Tentar de novo'));
    await t.pump();
    await t.tap(find.text('Tentar de novo'));
    await t.pump();
    expect(done, 1);
    expect(api.attempts.first, api.attempts.last);
  });
  test('Fluxo preserva bytes e aguarda confirmação', () async {
    final updates = <int>[];
    final attempt = UploadAttempt(newUploadKey(), updates.add);
    final source = Stream.fromIterable([
      [1, 2],
      [3],
      [4, 5],
    ]);
    final bytes = await attempt.stream(source, 5).expand((e) => e).toList();
    expect(bytes, [1, 2, 3, 4, 5]);
    expect(updates.last, 100);
    expect(attempt.measurement, isNull);
    attempt.finish(90, 'queue;dur=1, receive;dur=2, image;dur=60, save;dur=4');
    expect(attempt.measurement, contains('60.0ms'));
    expect(newUploadKey(), isNot(attempt.key));
  });
  test('Falha de rede não repete automaticamente', () async {
    final keys = <String?>[];
    final api = Api(
      store: Memory(),
      httpClient: MockClient((req) async {
        if (req.url.path == '/login') return grant(1);
        keys.add(req.headers['Idempotency-Key']);
        if (keys.length == 1) throw http.ClientException('offline');
        return http.Response('{}', 200);
      }),
    );
    await api.authenticate(false, 'ensaio', 'ficticio');
    final key = newUploadKey();
    final photo = XFile.fromData(Uint8List.fromList([1, 2, 3]));
    Future<void> send() => api.upload(photo, {
      'visibility': 'private',
    }, UploadAttempt(key, (_) {}));
    await expectLater(send(), throwsA(isA<http.ClientException>()));
    expect(keys, [key]);
    await send();
    expect(keys, [key, key]);
  });
}
