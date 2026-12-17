part of 'main.dart';

Widget photo(
  BuildContext c,
  Api api,
  String id,
  double size, {
  bool thumb = false,
}) {
  final width = math.min(
    thumb ? 256 : 640,
    (size * MediaQuery.devicePixelRatioOf(c)).ceil(),
  );
  Widget render() => ClipRRect(
    borderRadius: BorderRadius.circular(size * .18),
    child: Image.network(
      '$base/media/$id/${thumb ? "thumb" : "feed"}?s=${api.session}',
      headers: api.headers,
      width: size,
      height: size,
      cacheWidth: width,
      fit: BoxFit.cover,
      frameBuilder: (_, child, frame, sync) =>
          frame == null && !sync ? _waitingPhoto(size) : child,
      errorBuilder: (_, __, ___) => SizedBox.square(
        dimension: size,
        child: const Icon(Icons.hide_image_outlined),
      ),
    ),
  );
  if (!api.needsRefresh) return render();
  return FutureBuilder<void>(
    future: api.ensureAccess(),
    builder: (_, state) {
      if (state.hasError)
        return SizedBox.square(
          dimension: size,
          child: const Icon(Icons.hide_image_outlined),
        );
      return state.connectionState == ConnectionState.done
          ? render()
          : _waitingPhoto(size);
    },
  );
}

String date(RowData r) {
  final d = DateTime.parse(r['created_at']).toLocal();
  String two(int x) => x.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} · ${two(d.hour)}:${two(d.minute)}';
}

class Timeline extends StatefulWidget {
  final Api api;
  final String? handle;
  final VoidCallback? onAccessChanged, onCompose;
  const Timeline(
    this.api, {
    super.key,
    this.handle,
    this.onAccessChanged,
    this.onCompose,
  });
  @override
  State<Timeline> createState() => _Timeline();
}

class _Timeline extends State<Timeline> {
  final rows = <RowData>[];
  bool friends = false, busy = false, more = true;
  int generation = 0;
  bool get other => profile && widget.handle != api.handle;
  RowData? relation;
  bool acting = false;
  String? failure;
  void markActing(bool value) => setState(() => acting = value);
  Api get api => widget.api;
  bool get profile => widget.handle != null;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool reset = false}) async {
    final n = ++generation;
    setState(() {
      busy = true;
      failure = null;
      if (reset) {
        relation = null;
        rows.clear();
        more = true;
        clearPhotos();
      }
    });
    try {
      if (other && relation == null) {
        final RowData data = await api.call('/relations/${widget.handle}');
        if (!mounted || n != generation) return;
        setState(() => relation = data);
      }
      final path = profile
          ? '/profiles/${widget.handle}?'
          : '/feed?scope=${friends ? "friends" : "discover"}&';
      final List result = await api.call(
        '${path}limit=10${rows.isEmpty ? "" : "&before=${rows.last["seq"]}"}',
      );
      if (mounted && n == generation)
        setState(() {
          rows.addAll(result.cast<RowData>());
          more = result.length == 10;
        });
    } catch (e) {
      if (mounted && n == generation)
        setState(
          () => failure = e is String
              ? e
              : 'Verifique sua conexão e tente novamente.',
        );
    } finally {
      if (mounted && n == generation) setState(() => busy = false);
    }
  }

  Future<void> edit(RowData r) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('Usar novamente'),
              onTap: () => Navigator.pop(c, 'reuse'),
            ),
            ListTile(
              title: const Text('Excluir memória'),
              onTap: () => Navigator.pop(c, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'reuse') {
      final ok = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (c) => Scaffold(
            appBar: AppBar(title: const Text('Usar novamente')),
            body: Compose(api, () => Navigator.pop(c, true), source: r['id']),
          ),
        ),
      );
      if (ok == true && mounted) load(reset: true);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Excluir esta troca?'),
        content: const Text(
          'Se for a atual, a anterior volta ao perfil. Outras trocas com esta foto continuam disponíveis.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await api.call('/swaps/${r["id"]}', remove: true);
      if (mounted) load(reset: true);
    } catch (e) {
      notice(context, e);
    }
  }

  Widget item(RowData r, int i) {
    final mine = api.handle == r['handle'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: profile
                    ? Text(
                        i == 0
                            ? (mine ? 'PFP atual' : 'Última PFP visível')
                            : 'Memória',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      )
                    : InkWell(
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => Scaffold(
                                appBar: AppBar(title: Text('@${r["handle"]}')),
                                body: Timeline(
                                  api,
                                  handle: r['handle'],
                                  onAccessChanged: () {
                                    if (mounted) load(reset: true);
                                  },
                                ),
                              ),
                            ),
                          );
                          if (mine && mounted) load(reset: true);
                        },
                        child: Text(
                          '@${r["handle"]}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
              ),
              if (profile && mine)
                IconButton(
                  onPressed: () => edit(r),
                  icon: const Icon(Icons.more_horiz),
                  tooltip: 'Reutilizar ou excluir',
                ),
            ],
          ),
          Text(
            '${date(r)}  ·  ${labels[r["visibility"]]}',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (c, b) {
              final size = _photoSize(b.maxWidth);
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  photo(c, api, r['id'], size),
                  if (!profile && r['previous'] != null) ...[
                    const SizedBox(width: 10),
                    Column(
                      children: [
                        photo(c, api, r['previous'], size * .23, thumb: true),
                        const Text(
                          'Antes',
                          style: TextStyle(fontSize: 12, color: Colors.white70),
                        ),
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
          if (r['caption'] != '')
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(r['caption'], style: const TextStyle(fontSize: 16)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (!profile)
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Descobrir')),
            ButtonSegment(value: true, label: Text('Amigos')),
          ],
          selected: {friends},
          onSelectionChanged: (s) {
            friends = s.first;
            load(reset: true);
          },
        ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: () async {
            if (!acting) await load(reset: true);
          },
          child: ListView.separated(
            key: ValueKey(friends),
            physics: const AlwaysScrollableScrollPhysics(),
            cacheExtent: 180,
            itemCount: rows.length + (other ? 2 : 1),
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, index) {
              if (other && index == 0) return profileActions();
              final i = index - (other ? 1 : 0);
              if (other && relation == null) return const SizedBox.shrink();
              if (i < rows.length) return item(rows[i], i);
              if (busy) return _TimelineSkeleton(profile);
              if (failure != null)
                return _TimelineMessage(
                  'Não foi possível carregar as trocas.',
                  failure!,
                  Icons.cloud_off_outlined,
                  action: 'Tentar novamente',
                  onTap: () => load(),
                );
              if (rows.isEmpty) {
                if (other)
                  return const _TimelineMessage(
                    'Nenhuma troca visível por aqui.',
                    'As fotos compartilhadas com você aparecem aqui.',
                    Icons.photo_outlined,
                  );
                if (friends && !profile)
                  return _TimelineMessage(
                    'Ainda não há trocas de amigos.',
                    'Quando seus amigos compartilharem uma foto com você, ela aparecerá aqui.',
                    Icons.people_outline,
                    action: 'Ver Descobrir',
                    onTap: () {
                      friends = false;
                      load(reset: true);
                    },
                  );
                return _TimelineMessage(
                  profile
                      ? 'Suas memórias começam aqui.'
                      : 'Ainda não há trocas por aqui.',
                  profile
                      ? 'Sua primeira foto de perfil vai aparecer aqui.'
                      : 'Troque sua PFP ou convide um amigo.',
                  Icons.add_photo_alternate_outlined,
                  action: 'Trocar PFP',
                  onTap: widget.onCompose,
                );
              }
              if (!more) return const SizedBox.shrink();
              return Center(
                child: TextButton(
                  onPressed: () => load(),
                  child: const Text('Carregar mais'),
                ),
              );
            },
          ),
        ),
      ),
    ],
  );
}
