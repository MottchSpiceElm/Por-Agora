part of 'main.dart';

extension _Privacy on _Settings {
  Future<void> accountAction(bool deleting) async {
    final api = widget.api;
    final go = await _confirm(
      context,
      deleting ? 'Excluir minha conta' : 'Exportar meus dados',
      deleting
          ? 'A exclusão é definitiva. Seu perfil, suas fotos e relações serão apagados e todas as sessões serão encerradas. A limpeza de arquivos pode levar mais tempo. Para guardar uma cópia, cancele e exporte antes.'
          : 'O ZIP não tem senha e inclui fotos privadas, legendas e relações. Salve em um local protegido.',
      deleting ? 'Continuar' : 'Escolher onde salvar',
    );
    if (!mounted || go == null) return;
    final password = deleting
        ? await _confirm(
            context,
            'Confirme a exclusão',
            'Não será possível desfazer esta ação.',
            'Excluir definitivamente',
            password: true,
          )
        : '';
    if (!mounted || password == null) return;
    setBusy(true);
    try {
      if (deleting) {
        await api.deleteAccount(password);
      } else {
        final saved = await saveZip(api.exportData);
        if (mounted)
          notice(
            context,
            saved
                ? 'ZIP salvo. Guarde em local protegido.'
                : 'Exportação cancelada.',
          );
      }
    } catch (e) {
      if (mounted)
        notice(
          context,
          e is String ? e : 'Não foi possível confirmar a operação.',
        );
    } finally {
      if (mounted) setBusy(false);
    }
  }
}

Future<String?> _confirm(
  BuildContext context,
  String title,
  String text,
  String action, {
  bool password = false,
}) {
  var value = '';
  final still = MediaQuery.disableAnimationsOf(context);
  return showGeneralDialog<String>(
    context: context,
    transitionDuration: still
        ? Duration.zero
        : const Duration(milliseconds: 150),
    pageBuilder: (c, _, __) => StatefulBuilder(
      builder: (c, update) {
        final style = TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: const Color(0xffdbff72),
        );
        return AlertDialog(
          backgroundColor: const Color(0xff181818),
          scrollable: true,
          title: Text(title, style: const TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text, style: const TextStyle(color: Colors.white)),
              if (password)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: TextField(
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Senha atual'),
                    onChanged: (v) => update(() => value = v),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              style: style,
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancelar'),
            ),
            TextButton(
              style: style,
              onPressed: password && value.isEmpty
                  ? null
                  : () => Navigator.pop(c, value),
              child: Text(action),
            ),
          ],
        );
      },
    ),
  );
}
