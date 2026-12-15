import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:por_agora/api.dart';
import 'package:por_agora/main.dart' as app;

class ProfileApi extends Api {
  String state = 'none';
  bool following = false, offline = false;
  final actions = <String>[];
  @override
  Future<dynamic> call(
    String path, {
    RowData? body,
    Object? photo,
    bool remove = false,
  }) async {
    if (!path.startsWith('/relations/')) return [];
    if (offline) throw 'offline';
    if (body == null)
      return {
        'following': following,
        'friendship': state,
        'seq': state == 'none' ? null : 123,
      };
    actions.add(path);
    switch (path.split('/').last.split('?').first) {
      case 'follow':
        following = true;
      case 'unfollow':
        following = false;
      case 'request':
        state = 'sent';
      case 'accept':
        state = 'friends';
      default:
        state = 'none';
    }
  }
}

void main() {
  late ProfileApi api;
  int updates = 0;
  setUp(() {
    api = ProfileApi()..handle = 'ceu';
    updates = 0;
  });
  Future<void> open(WidgetTester t, [String who = 'mar']) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: app.Timeline(
            api,
            handle: who,
            onAccessChanged: () => updates++,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    await t.tap(find.text(label).last);
    await t.pumpAndSettle();
  }

  testWidgets('Seguir e cancelar pedido em perfil vazio', (t) async {
    await open(t);
    await tap(t, 'Seguir');
    await tap(t, 'Pedir amizade');
    expect(find.text('Pedido enviado'), findsOneWidget);
    await tap(t, 'Cancelar pedido');
    await tap(t, 'Deixar de seguir');
    expect(api.actions, [
      '/relations/mar/follow',
      '/relations/mar/request',
      '/relations/mar/cancel?seq=123',
      '/relations/mar/unfollow',
    ]);
    expect(updates, 0);
  });
  testWidgets('Aceitar e desfazer atualizam permissões', (t) async {
    api.state = 'received';
    await open(t);
    await tap(t, 'Aceitar');
    expect(find.text('Vocês são amigos'), findsOneWidget);
    await tap(t, 'Desfazer amizade');
    await tap(t, 'Voltar');
    expect(updates, 1);
    await tap(t, 'Desfazer amizade');
    await tap(t, 'Desfazer amizade');
    expect(updates, 2);
    expect(api.actions, [
      '/relations/mar/accept?seq=123',
      '/relations/mar/unfriend?seq=123',
    ]);
  });
  testWidgets('Indisponível, nova tentativa e recusa', (t) async {
    api.offline = true;
    api.state = 'received';
    await open(t);
    expect(find.text('Seguir'), findsNothing);
    api.offline = false;
    await tap(t, 'Tentar novamente');
    await tap(t, 'Recusar');
    expect(api.actions.single, '/relations/mar/decline?seq=123');
  });
  testWidgets('Perfil próprio sem ações sociais', (t) async {
    await open(t, 'ceu');
    expect(find.text('Pedir amizade'), findsNothing);
    expect(find.text('Seguir'), findsNothing);
  });
}
