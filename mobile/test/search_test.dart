import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:por_agora/api.dart';
import 'package:por_agora/main.dart' as app;

class SearchApi extends Api {
  final requests = <String>[];
  final old = Completer<RowData>();
  bool fail = false;
  @override
  Future<dynamic> call(
    String path, {
    RowData? body,
    Object? photo,
    bool remove = false,
  }) async {
    requests.add(path);
    if (path.startsWith('/relations/')) {
      return {'following': false, 'friendship': 'none', 'seq': null};
    }
    if (!path.startsWith('/users/search')) return [];
    if (fail) throw 'offline';
    final q = Uri.parse(path).queryParameters;
    if (q['q'] == 'an') return old.future;
    if (q['q'] == 'zz') return {'items': [], 'next': null};
    return {
      'items': [
        {'handle': q['after'] == null ? 'azul' : 'azul2', 'photo': null},
      ],
      'next': q['after'] == null ? 'azul' : null,
    };
  }
}

void main() {
  late SearchApi api;
  setUp(() {
    api = SearchApi();
  });
  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(MaterialApp(home: app.Home(api)));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Buscar pessoas'));
    await t.pumpAndSettle();
    api.requests.clear();
  }

  Future<void> type(WidgetTester t, String s) async {
    await t.enterText(find.byType(TextField), s);
    await t.pump(const Duration(milliseconds: 360));
    await t.pump();
  }

  testWidgets('Debounce, entrada inválida e respostas fora de ordem', (
    t,
  ) async {
    await open(t);
    await type(t, '@a');
    await type(t, 'a%');
    expect(api.requests, isEmpty);
    await t.enterText(find.byType(TextField), 'au');
    await t.pump(const Duration(milliseconds: 200));
    await type(t, 'an');
    await type(t, '  @AZ  ');
    expect(api.requests, ['/users/search?q=an', '/users/search?q=az']);
    api.old.complete({
      'items': [
        {'handle': 'antigo'},
      ],
    });
    await t.pumpAndSettle();
    expect(find.text('@azul'), findsOneWidget);
    expect(find.text('@antigo'), findsNothing);
    await t.tap(find.byTooltip('Limpar busca'));
    await t.pumpAndSettle();
    expect(find.text('@azul'), findsNothing);
  });
  testWidgets('Nova tentativa, paginação, perfil e estado vazio', (t) async {
    await open(t);
    api.fail = true;
    await type(t, 'az');
    api.fail = false;
    await t.tap(find.text('Tentar novamente'));
    await t.pumpAndSettle();
    await t.tap(find.text('Carregar mais'));
    await t.pumpAndSettle();
    expect(api.requests.last, '/users/search?q=az&after=azul');
    expect(find.text('@azul'), findsOneWidget);
    await t.tap(find.text('@azul2'));
    await t.pumpAndSettle();
    expect(api.requests.last, startsWith('/profiles/azul2?'));
    expect(find.text('Pedir amizade'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await type(t, 'zz');
    expect(find.text('Nenhuma pessoa encontrada.'), findsOneWidget);
  });
}
