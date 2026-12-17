import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:por_agora/main.dart' as app;
import 'package:por_agora/api.dart';

class Lab extends Api {
  int deleted = 0;
  @override
  Future<void> deleteAccount(String password) async {
    deleted++;
  }
}

void main() {
  testWidgets('ZIP informa risco e exclusão exige duas etapas e senha', (
    t,
  ) async {
    final api = Lab();
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(
              disableAnimations: true,
              textScaler: TextScaler.linear(1.4),
            ),
            child: app.Settings(api),
          ),
        ),
      ),
    );
    Future<void> tap(String label) async {
      final f = find.text(label);
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await t.drag(find.byType(ListView), const Offset(0, -640));
    await t.pumpAndSettle();
    await tap('Exportar meus dados (ZIP)');
    expect(find.textContaining('não tem senha'), findsOneWidget);
    await tap('Cancelar');
    await tap('Excluir minha conta');
    await tap('Continuar');
    expect(
      t
          .widget<TextButton>(
            find.widgetWithText(TextButton, 'Excluir definitivamente'),
          )
          .onPressed,
      isNull,
    );
    expect(api.deleted, 0);
    await t.enterText(find.byType(TextField).last, 'x');
    await t.pumpAndSettle();
    await tap('Excluir definitivamente');
    expect(api.deleted, 1);
  });
}
