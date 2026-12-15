part of 'main.dart';

extension _ProfileActions on _Timeline {
  Future<void> changeRelation(String action) async {
    if (acting || busy || relation == null) return;
    final seq = relation!['seq'];
    if (action == 'unfriend') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Desfazer amizade com @${widget.handle}?'),
          content: const Text(
            'As trocas exclusivas para amigos deixarão de ser visíveis.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Voltar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Desfazer amizade'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || acting || busy) return;
    }
    final access = action == 'accept' || action == 'unfriend';
    final refreshParent = widget.onAccessChanged;
    markActing(true);
    try {
      final suffix =
          const {'accept', 'decline', 'cancel', 'unfriend'}.contains(action)
          ? '?seq=$seq'
          : '';
      await api.call('/relations/${widget.handle}/$action$suffix', body: {});
    } catch (_) {
      if (mounted)
        notice(context, 'Não foi possível confirmar. Atualizando o perfil.');
    } finally {
      if (access) {
        clearPhotos();
        refreshParent?.call();
      }
      if (mounted) {
        await load(reset: true);
        if (mounted) markActing(false);
      }
    }
  }

  Widget profileActions() {
    final data = relation;
    if (data == null) {
      if (busy) return const LinearProgressIndicator();
      return Column(
        children: [
          const Text('Perfil indisponível.'),
          TextButton(
            onPressed: () => load(reset: true),
            child: const Text('Tentar novamente'),
          ),
        ],
      );
    }
    final following = data['following'] == true;
    final state = data['friendship'];
    final actions = switch (state) {
      'received' => const {'accept': 'Aceitar', 'decline': 'Recusar'},
      'sent' => const {'cancel': 'Cancelar pedido'},
      'friends' => const {'unfriend': 'Desfazer amizade'},
      _ => const {'request': 'Pedir amizade'},
    };
    final status = switch (state) {
      'received' => 'Pedido de amizade recebido',
      'sent' => 'Pedido enviado',
      'friends' => 'Vocês são amigos',
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          if (status != null) Text(status),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              FilledButton.tonal(
                onPressed: busy || acting
                    ? null
                    : () => changeRelation(following ? 'unfollow' : 'follow'),
                child: Text(following ? 'Deixar de seguir' : 'Seguir'),
              ),
              for (final e in actions.entries)
                OutlinedButton(
                  onPressed: busy || acting
                      ? null
                      : () => changeRelation(e.key),
                  child: Text(e.value),
                ),
            ],
          ),
          if (acting) const LinearProgressIndicator(),
        ],
      ),
    );
  }
}
