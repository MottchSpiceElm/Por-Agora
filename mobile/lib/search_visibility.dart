part of 'main.dart';

class _SearchVisibility extends StatefulWidget {
  final Api api;
  final bool enabled;
  const _SearchVisibility(this.api, {required this.enabled});

  @override
  State<_SearchVisibility> createState() => _SearchVisibilityState();
}

class _SearchVisibilityState extends State<_SearchVisibility> {
  bool? _confirmed;
  bool _waiting = false;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  Future<void> _sync([bool? desired]) async {
    if (_waiting) return;
    setState(() => _waiting = true);
    // Nunca exibir um valor como salvo antes da resposta do servidor.
    bool? result;
    try {
      result = await widget.api.searchVisibility(searchable: desired);
    } catch (_) {
      // Uma falha de rede pode ocorrer depois da gravação. Consultar de novo.
      result = null;
    }
    if (!mounted) return;
    setState(() {
      _confirmed = result;
      _waiting = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    const title = Text(
      'Aparecer na busca por @',
      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
    );
    final confirmed = _confirmed;
    if (confirmed == null) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        minTileHeight: 56,
        title: title,
        subtitle: Semantics(
          liveRegion: true,
          child: Text(
            _waiting
                ? 'Consultando sua preferência…'
                : 'Não foi possível confirmar a preferência. Toque para consultar novamente.',
          ),
        ),
        trailing: _waiting ? null : const Icon(Icons.refresh),
        onTap: _waiting || !widget.enabled ? null : () => _sync(),
      );
    }
    final disabled = _waiting || !widget.enabled;
    return SwitchListTile(
      // Recrie o controle no estado final sem animar a transição.
      key: MediaQuery.disableAnimationsOf(context) ? ValueKey(confirmed) : null,
      contentPadding: EdgeInsets.zero,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      title: title,
      subtitle: Text(
        _waiting
            ? 'Salvando preferência…'
            : 'Contas novas aparecem na busca por padrão. Ao desligar, seu @ sai até da busca exata. Quem já sabe seu @ ainda pode usá-lo em Relações. A privacidade das fotos não muda. Pessoas bloqueadas não veem seu perfil.',
        style: const TextStyle(color: Color(0xffd5d5d5)),
      ),
      value: confirmed,
      onChanged: disabled ? null : (value) => _sync(value),
    );
  }
}
