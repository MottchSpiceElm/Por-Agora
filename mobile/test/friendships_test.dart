import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:por_agora/api.dart';
import 'package:por_agora/main.dart' as app;

class FakeApi extends Api {
  final calls = <String>[];
  bool fail = false;
  @override
  Future<dynamic> call(
    String path, {
    RowData? body,
    Object? photo,
    bool remove = false,
  }) async {
    calls.add(path);
    if (fail) throw 'offline';
    if (body != null) return null;
    return {
      'items': [
        {'handle': 'violeta', 'seq': 42},
      ],
      'next': null,
    };
  }
}

void main() {
  late FakeApi api;
  setUp(() {
    api = FakeApi();
  });
  Future<void> tap(WidgetTester t, String text) async {
    await t.tap(find.text(text).last);
    await t.pumpAndSettle();
  }

  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: app.Settings(api))));
    await tap(t, 'Pedidos e amizades');
  }

  for (final action in {'Aceitar': 'accept', 'Recusar': 'decline'}.entries) {
    testWidgets(action.key, (t) async {
      await open(t);
      expect(
        api.calls.where((path) => path.startsWith('/friendships/')).single,
        '/friendships/received',
      );
      await tap(t, action.key);
      expect(api.calls.last, '/relations/violeta/${action.value}?seq=42');
      expect(find.text('Nenhum pedido recebido.'), findsOneWidget);
    });
  }
  testWidgets('Enviados, cancelamento e confirmação de desfazer', (t) async {
    await open(t);
    await tap(t, 'Enviados');
    expect(api.calls.last, '/friendships/sent');
    await tap(t, 'Cancelar pedido');
    expect(api.calls.last, '/relations/violeta/cancel?seq=42');
    await tap(t, 'Amigos');
    await tap(t, 'Desfazer amizade');
    await tap(t, 'Voltar');
    expect(api.calls.last, '/friendships/friends');
    await tap(t, 'Desfazer amizade');
    await tap(t, 'Desfazer amizade');
    expect(api.calls.last, '/relations/violeta/unfriend?seq=42');
  });
  testWidgets('Falha de rede e nova tentativa', (t) async {
    api.fail = true;
    await open(t);
    api.fail = false;
    await tap(t, 'Tentar novamente');
    expect(find.text('@violeta'), findsOneWidget);
  });
}
