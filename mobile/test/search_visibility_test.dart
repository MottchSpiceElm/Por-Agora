import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:por_agora/api.dart';
import 'package:por_agora/main.dart' as app;

class PrivacyApi extends Api {
  bool saved;
  PrivacyApi(this.saved);
  int writes = 0;

  @override
  Future<bool> searchVisibility({bool? searchable}) async {
    if (searchable != null) {
      writes++;
      saved = searchable;
    }
    return saved;
  }
}

void main() {
  for (final initial in [false, true]) {
    testWidgets(
      'Ajustes respeita o estado salvo $initial sem gravar ao abrir',
      (t) async {
        final api = PrivacyApi(initial);
        await t.pumpWidget(
          MaterialApp(home: Scaffold(body: app.Settings(api))),
        );
        await t.pumpAndSettle();
        final control = find.byType(SwitchListTile);
        await t.ensureVisible(control);
        await t.pumpAndSettle();
        expect(t.widget<SwitchListTile>(control).value, initial);
        expect(api.writes, 0);
        expect(find.textContaining('busca exata'), findsOneWidget);
        await t.tap(find.byType(Switch));
        await t.pumpAndSettle();
        expect(api.writes, 1);
        expect(t.widget<SwitchListTile>(control).value, !initial);
      },
    );
  }
}
