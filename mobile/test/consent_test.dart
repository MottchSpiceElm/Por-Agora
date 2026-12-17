import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:por_agora/main.dart' as app;
import 'package:por_agora/api.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;

void main() {
  final docs = LegalNotice(
    'Privacidade\nDocumento A',
    'Termos\nDocumento B',
    'a' * 64,
    'b' * 64,
  );
  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> start(
    WidgetTester t,
    Future<LegalNotice> Function() load,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    t.view.physicalSize = const Size(360, 750);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: MediaQuery(
          data: const MediaQueryData(
            disableAnimations: true,
            textScaler: TextScaler.linear(1.25),
          ),
          child: app.Login(loadNotice: load),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('Criar conta'));
  }

  bool enabled(WidgetTester t) =>
      t.widget<FilledButton>(find.byType(FilledButton)).onPressed != null;
  testWidgets('Exige as duas caixas, permite ler e limpa ao alternar', (
    t,
  ) async {
    await start(t, () async => docs);
    final checks = find.byType(CheckboxListTile);
    expect(checks, findsNWidgets(2));
    expect(enabled(t), isFalse);
    expect(t.getSize(checks.first).height, greaterThanOrEqualTo(48));
    await tap(t, checks.first);
    expect(enabled(t), isFalse);
    await tap(t, find.text('Ler aviso e termos completos'));
    expect(find.text('Documento A'), findsOneWidget);
    expect(find.text('Documento B'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(enabled(t), isFalse);
    await tap(t, checks.last);
    expect(enabled(t), isTrue);
    await tap(t, checks.first);
    expect(enabled(t), isFalse);
    await tap(t, find.text('Já tenho conta'));
    expect(checks, findsNothing);
    await tap(t, find.text('Criar conta'));
    expect(enabled(t), isFalse);
    expect(
      t.widgetList<CheckboxListTile>(checks).every((c) => c.value == false),
      isTrue,
    );
  });
  testWidgets('Sem documentos não há aceite. Recuperação exige confirmação', (
    t,
  ) async {
    var first = true;
    await start(t, () async {
      if (first) {
        first = false;
        throw const FormatException();
      }
      return docs;
    });
    expect(enabled(t), isFalse);
    expect(
      t.widget<CheckboxListTile>(find.byType(CheckboxListTile).first).onChanged,
      isNull,
    );
    await tap(t, find.text('Tentar carregar novamente'));
    expect(enabled(t), isFalse);
    expect(find.text('Ler aviso e termos completos'), findsOneWidget);
  });
  test('Versão desatualizada exige nova leitura', () async {
    final api = Api(
      httpClient: MockClient((_) async => http.Response('', 422)),
    );
    await expectLater(
      api.authenticate(
        true,
        'teste',
        '',
        invite: 'c' * 32,
        documents: docs,
        adultConfirmed: true,
        accepted: true,
      ),
      throwsA(isA<ReviewRequired>()),
    );
  });
}
