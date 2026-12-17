import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:por_agora/main.dart' as app;
import 'package:por_agora/api.dart';

class FakeApi extends Api {
  @override
  Future<dynamic> call(
    String path, {
    Map<String, dynamic>? body,
    Object? photo,
    bool remove = false,
  }) async => [];
}

void main() {
  testWidgets('Cadastro e cache limitado', (t) async {
    FlutterSecureStorage.setMockInitialValues({});
    app.main();
    await t.pumpAndSettle();
    expect(imageCache.maximumSize, 40);
    expect(imageCache.maximumSizeBytes, 40 * 1024 * 1024);
    await t.tap(find.text('Criar conta'));
    await t.pumpAndSettle();
    expect(find.text('Já tenho conta'), findsOneWidget);
    expect(find.text('Código de convite'), findsOneWidget);
    await t.ensureVisible(find.text('Já tenho conta'));
    await t.tap(find.text('Já tenho conta'));
    await t.pumpAndSettle();
    expect(find.text('Código de convite'), findsNothing);
  });
  testWidgets('Navegação e confirmação explícita', (t) async {
    t.view.physicalSize = const Size(360, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(home: app.Home(FakeApi()..handle = 'luna')));
    await t.pumpAndSettle();
    expect(find.text('Descobrir'), findsOneWidget);
    await t.tap(find.text('Trocar'));
    await t.pumpAndSettle();
    expect(find.text('Só eu'), findsOneWidget);
    await t.drag(find.byType(ListView), const Offset(0, -420));
    await t.pumpAndSettle();
    expect(
      t
          .widget<FilledButton>(find.byType(FilledButton, skipOffstage: false))
          .onPressed,
      isNull,
    );
    await t.tap(find.text('Perfil'));
    await t.pumpAndSettle();
    expect(find.text('@luna'), findsOneWidget);
    await t.tap(find.text('Ajustes'));
    await t.pumpAndSettle();
    expect(find.text('Bloquear'), findsOneWidget);
  });
}
