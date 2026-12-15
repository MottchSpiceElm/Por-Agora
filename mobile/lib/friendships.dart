part of 'main.dart';

class Friendships extends StatelessWidget {
  final Api api;
  const Friendships(this.api, {super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Pedidos e amizades'),
        bottom: const TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          tabs: [
            Tab(text: 'Recebidos'),
            Tab(text: 'Enviados'),
            Tab(text: 'Amigos'),
          ],
        ),
      ),
      body: Builder(
        builder: (context) {
          final controller = DefaultTabController.of(context);
          return ListenableBuilder(
            listenable: controller,
            builder: (_, _) {
              final kind = ['received', 'sent', 'friends'][controller.index];
              return _Links(api, kind, key: ValueKey(kind));
            },
          );
        },
      ),
    ),
  );
}

class _Links extends StatefulWidget {
  final Api api;
  final String kind;
  const _Links(this.api, this.kind, {super.key});
  @override
  State<_Links> createState() => _LinksState();
}

class _LinksState extends State<_Links> {
  final rows = <RowData>[];
  int? next;
  bool busy = false, failed = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool more = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
      if (!more) {
        rows.clear();
        next = null;
      }
    });
    try {
      final suffix = more ? '?after=$next' : '';
      final data = await widget.api.call('/friendships/${widget.kind}$suffix');
      if (!mounted) return;
      rows.addAll((data['items'] as List).cast<RowData>());
      next = data['next'] as int?;
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> act(RowData row, String action, String label) async {
    if (busy) return;
    final handle = row['handle'];
    if (action == 'unfriend') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Desfazer amizade com @$handle?'),
          content: const Text(
            'Vocês deixarão de ver as trocas exclusivas para amigos.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Voltar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(label),
            ),
          ],
        ),
      );
      if (ok != true || !mounted || busy) return;
    }
    setState(() => busy = true);
    try {
      await widget.api.call(
        '/relations/$handle/$action?seq=${row['seq']}',
        body: {},
      );
      clearPhotos();
      if (!mounted) return;
      rows.remove(row);
      notice(
        context,
        const {
          'accept': 'Pedido aceito.',
          'decline': 'Pedido recusado.',
          'cancel': 'Pedido cancelado.',
          'unfriend': 'Amizade desfeita.',
        }[action]!,
      );
    } catch (_) {
      if (mounted) {
        notice(
          context,
          'Não foi possível confirmar a ação. Atualizando a lista.',
        );
        busy = false;
        await load();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final actions = switch (widget.kind) {
      'received' => const {'accept': 'Aceitar', 'decline': 'Recusar'},
      'sent' => const {'cancel': 'Cancelar pedido'},
      _ => const {'unfriend': 'Desfazer amizade'},
    };
    return RefreshIndicator(
      onRefresh: load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: rows.length + 1,
        itemBuilder: (context, i) {
          if (i == rows.length) {
            if (busy) return const LinearProgressIndicator();
            if (failed || next != null)
              return TextButton(
                onPressed: () => load(more: next != null),
                child: Text(failed ? 'Tentar novamente' : 'Carregar mais'),
              );
            if (rows.isNotEmpty) return const SizedBox.shrink();
            return Column(
              children: [
                Text(switch (widget.kind) {
                  'received' => 'Nenhum pedido recebido.',
                  'sent' => 'Nenhum pedido enviado.',
                  _ => 'Suas amizades aparecerão aqui.',
                }),
                TextButton(onPressed: load, child: const Text('Atualizar')),
              ],
            );
          }
          final row = rows[i];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '@${row['handle']}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final e in actions.entries)
                    OutlinedButton(
                      onPressed: busy ? null : () => act(row, e.key, e.value),
                      child: Text(e.value),
                    ),
                ],
              ),
              const Divider(),
            ],
          );
        },
      ),
    );
  }
}
