import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:por_agora/api.dart';
import 'package:por_agora/main.dart' as app;

class PendingApi extends Api {
  @override
  bool get needsRefresh => false;
  final requests = <Completer<dynamic>>[];
  final paths = <String>[];
  @override
  Future<dynamic> call(
    String path, {
    RowData? body,
    Object? photo,
    bool remove = false,
  }) {
    paths.add(path);
    requests.add(Completer<dynamic>());
    return requests.last.future;
  }
}

void main() {
  late PendingApi api;
  bool opened = false;
  setUp(() {
    api = PendingApi()..handle = 'ceu';
    opened = false;
  });
  Future<void> mount(WidgetTester t, {String? who}) async {
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
              disableAnimations: true,
              textScaler: TextScaler.linear(1.6),
            ),
            child: app.Timeline(
              api,
              handle: who,
              onCompose: () => opened = true,
            ),
          ),
        ),
      ),
    );
  }

  for (final profile in [true, false]) {
    testWidgets('Esqueleto e ação de troca no perfil=$profile', (t) async {
      await mount(t, who: profile ? 'ceu' : null);
      expect(
        find.bySemanticsLabel(
          profile ? 'Carregando perfil' : 'Carregando trocas',
        ),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Trocar PFP'), findsNothing);
      api.requests.single.complete([]);
      await t.pumpAndSettle();
      expect(
        find.text(
          profile
              ? 'Suas memórias começam aqui.'
              : 'Ainda não há trocas por aqui.',
        ),
        findsOneWidget,
      );
      await t.tap(find.text('Trocar PFP'));
      expect(opened, isTrue);
    });
  }
  testWidgets('Falha não vira lista vazia e permite repetir', (t) async {
    await mount(t);
    api.requests.single.completeError(
      'Este conteúdo ou pedido não está disponível.',
    );
    await t.pumpAndSettle();
    expect(find.text('Ainda não há trocas por aqui.'), findsNothing);
    await t.tap(find.text('Tentar novamente'));
    await t.pump();
    expect(api.paths.last, api.paths.first);
    api.requests.last.complete([]);
    await t.pumpAndSettle();
    expect(find.text('Trocar PFP'), findsOneWidget);
  });
  testWidgets('Resposta atrasada não substitui Amigos', (t) async {
    await mount(t);
    await t.tap(find.text('Amigos'));
    await t.pump();
    api.requests.last.complete([]);
    api.requests.first.completeError('Erro antigo');
    await t.pumpAndSettle();
    expect(find.text('Erro antigo'), findsNothing);
    await t.tap(find.text('Ver Descobrir'));
    expect(api.paths.last, contains('scope=discover&limit=10'));
    api.requests.last.complete([]);
    await t.pumpAndSettle();
  });
  testWidgets('Outro perfil vazio não sugere publicação própria', (t) async {
    await mount(t, who: 'mar');
    expect(find.bySemanticsLabel('Carregando perfil'), findsOneWidget);
    api.requests.first.complete({
      'following': false,
      'friendship': 'none',
      'seq': null,
    });
    await t.pump();
    api.requests.last.complete([]);
    await t.pumpAndSettle();
    expect(find.text('Nenhuma troca visível por aqui.'), findsOneWidget);
    expect(find.text('Trocar PFP'), findsNothing);
  });
  testWidgets('Reserva o tamanho até o primeiro quadro da foto', (t) async {
    const ready = SizedBox.square(dimension: 180);
    bool decoded = false;
    Widget sample() => MaterialApp(
      home: Builder(
        builder: (context) {
          final clip = app.photo(context, api, 'sample', 180) as ClipRRect;
          final photo = clip.child! as Image;
          expect(photo.width, 180);
          expect(photo.height, 180);
          return Center(
            child: photo.frameBuilder!(
              context,
              ready,
              decoded ? 0 : null,
              false,
            ),
          );
        },
      ),
    );
    await t.pumpWidget(sample());
    final pending = find.bySemanticsLabel('Carregando foto');
    expect(t.getSize(pending), const Size.square(180));
    decoded = true;
    await t.pumpWidget(sample());
    expect(pending, findsNothing);
    expect(t.getSize(find.byWidget(ready)), const Size.square(180));
  });
}
