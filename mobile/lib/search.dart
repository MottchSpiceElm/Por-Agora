part of 'main.dart';

class PeopleSearch extends StatefulWidget {
  final Api api;
  final VoidCallback? onAccessChanged;
  const PeopleSearch(this.api, {super.key, this.onAccessChanged});
  @override
  State<PeopleSearch> createState() => _PeopleSearchState();
}

class _PeopleSearchState extends State<PeopleSearch> {
  final input = TextEditingController();
  final people = <RowData>[];
  Timer? delay;
  int generation = 0;
  String query = '';
  String? next;
  bool waiting = false, failed = false;
  bool get valid => RegExp(r'^[a-z0-9_]{2,24}$').hasMatch(query);

  @override
  void dispose() {
    delay?.cancel();
    input.dispose();
    super.dispose();
  }

  void changed(String raw) {
    delay?.cancel();
    generation++;
    setState(() {
      query = raw.trim().replaceFirst(RegExp('^@'), '').toLowerCase();
      people.clear();
      next = null;
      failed = false;
      waiting = valid;
    });
    if (valid) delay = Timer(const Duration(milliseconds: 350), fetch);
  }

  Future<void> fetch() async {
    final request = ++generation;
    setState(() {
      waiting = true;
      failed = false;
    });
    try {
      final path = Uri(
        path: '/users/search',
        queryParameters: {'q': query, if (next != null) 'after': next!},
      );
      final RowData response = await widget.api.call(path.toString());
      if (!mounted || request != generation) return;
      setState(() {
        people.addAll((response['items'] as List).cast<RowData>());
        next = response['next'];
      });
    } catch (_) {
      if (mounted && request == generation) setState(() => failed = true);
    } finally {
      if (mounted && request == generation) setState(() => waiting = false);
    }
  }

  Widget footer() {
    if (waiting) return const Center(child: CircularProgressIndicator());
    if (failed)
      return Column(
        children: [
          const Text('Não foi possível buscar.'),
          TextButton(onPressed: fetch, child: const Text('Tentar novamente')),
        ],
      );
    if (!valid)
      return Text(
        query.length < 2
            ? 'Digite pelo menos 2 caracteres.'
            : 'Use até 24 letras de a a z, números ou _.',
        textAlign: TextAlign.center,
      );
    if (people.isEmpty)
      return const Text(
        'Nenhuma pessoa encontrada.',
        textAlign: TextAlign.center,
      );
    if (next != null)
      return Center(
        child: TextButton(onPressed: fetch, child: const Text('Carregar mais')),
      );
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Buscar pessoas')),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: input,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: changed,
              decoration: InputDecoration(
                hintText: 'Usuário ou @usuário',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: input.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpar busca',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          input.clear();
                          changed('');
                        },
                      ),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              key: ValueKey(query),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: people.length + 1,
              itemBuilder: (context, i) {
                if (i == people.length)
                  return Padding(
                    padding: const EdgeInsets.all(20),
                    child: footer(),
                  );
                final person = people[i];
                final String handle = person['handle'];
                final String? id = person['photo'];
                return ListTile(
                  leading: id == null
                      ? const SizedBox.square(
                          dimension: 44,
                          child: Icon(Icons.person_outline),
                        )
                      : photo(context, widget.api, id, 44, thumb: true),
                  title: Text('@$handle', overflow: TextOverflow.ellipsis),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    FocusScope.of(context).unfocus();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => Scaffold(
                          appBar: AppBar(title: Text('@$handle')),
                          body: Timeline(
                            widget.api,
                            handle: handle,
                            onAccessChanged: () {
                              if (!mounted) return;
                              changed(input.text);
                              widget.onAccessChanged?.call();
                            },
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
