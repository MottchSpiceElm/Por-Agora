import 'dart:async';
import 'package:flutter/foundation.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'api.dart';
import 'save_web.dart' if (dart.library.io) 'save_zip.dart';
part 'account.dart';
part 'search_visibility.dart';
part 'compose.dart';
part 'legal.dart';
part 'timeline.dart';
part 'timeline_states.dart';
part 'profile_actions.dart';
part 'search.dart';
part 'friendships.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes = 40 * 1024 * 1024;
  PaintingBinding.instance.imageCache.maximumSize = 40;
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Por Agora',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.lime,
          brightness: Brightness.dark,
          primary: const Color(0xffdbff72),
          surface: const Color(0xff101011),
        ),
        inputDecorationTheme: const InputDecorationTheme(
          filled: true,
          border: OutlineInputBorder(),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.black,
          centerTitle: false,
        ),
      ),
      home: const Login(),
    ),
  );
}

void notice(BuildContext c, Object e) {
  if (c.mounted)
    ScaffoldMessenger.of(c)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            e is String ? e : 'Verifique a conexão e atualize a tela.',
          ),
        ),
      );
}

void clearPhotos() {
  final cache = PaintingBinding.instance.imageCache;
  cache.clear();
  cache.clearLiveImages();
}

class Login extends StatefulWidget {
  final Future<LegalNotice> Function()? loadNotice;
  const Login({super.key, this.loadNotice});
  @override
  State<Login> createState() => _Login();
}

class _Login extends State<Login> {
  bool register = false, busy = false, restoring = true, failed = false;
  @override
  void initState() {
    super.initState();
    resume();
  }

  Future<void> resume() async {
    final api = Api();
    try {
      if (await api.restore() && mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => Home(api)),
        );
        return;
      }
    } catch (_) {
      failed = true;
    }
    api.client.close();
    if (mounted) setState(() => restoring = false);
  }

  String handle = '', password = '', invite = '';
  LegalNotice? documents;
  bool adult = false, agreed = false, loading = false;
  int generation = 0;
  bool get allowed =>
      !busy && (!register || (adult && agreed && documents != null));

  void toggle() {
    generation++;
    setState(() {
      register = !register;
      invite = '';
      documents = null;
      loading = adult = agreed = false;
    });
    if (register) loadDocuments();
  }

  Future<void> loadDocuments() async {
    final turn = ++generation;
    setState(() {
      loading = true;
      documents = null;
      adult = agreed = false;
    });
    final api = Api();
    try {
      final result = await (widget.loadNotice?.call() ?? api.legalNotice());
      if (mounted && turn == generation) setState(() => documents = result);
    } catch (_) {
      // O formulário continua bloqueado até uma nova leitura bem-sucedida.
    } finally {
      api.client.close();
      if (mounted && turn == generation) setState(() => loading = false);
    }
  }

  Future<void> submit() async {
    if (!allowed) return;
    setState(() => busy = true);
    final api = Api();
    try {
      await api.authenticate(
        register,
        handle,
        password,
        invite: invite,
        documents: documents,
        adultConfirmed: adult,
        accepted: agreed,
      );
      if (mounted)
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => Home(api)),
        );
    } on ReviewRequired {
      api.client.close();
      if (mounted) {
        notice(context, 'Confira os documentos vigentes e confirme novamente.');
        await loadDocuments();
      }
    } catch (e) {
      api.client.close();
      notice(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: restoring
        ? const Center(child: CircularProgressIndicator())
        : SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Por Agora',
                      style: TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -2,
                      ),
                    ),
                    const Text('Por agora essa é minha vibe'),
                    if (failed) ...[
                      const Text(
                        'Não foi possível retomar sua sessão. Confira a conexão.',
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () {
                                setState(() {
                                  restoring = true;
                                  failed = false;
                                });
                                resume();
                              },
                        child: const Text('Tentar novamente'),
                      ),
                    ] else
                      const SizedBox(height: 48),
                    TextField(
                      autocorrect: false,
                      onChanged: (v) => handle = v.trim().toLowerCase(),
                      decoration: const InputDecoration(
                        labelText: 'Usuário',
                        helperText: '3 a 24 letras de a–z, números ou _',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      obscureText: true,
                      onChanged: (v) => password = v,
                      decoration: const InputDecoration(
                        labelText: 'Senha',
                        helperText: 'Use pelo menos 8 caracteres',
                      ),
                    ),
                    if (register) ...[
                      const SizedBox(height: 12),
                      TextField(
                        enabled: !busy,
                        autocorrect: false,
                        enableSuggestions: false,
                        obscureText: true,
                        onChanged: (v) => invite = v,
                        decoration: const InputDecoration(
                          labelText: 'Código de convite',
                          helperText: 'Beta por convite · uso único',
                        ),
                      ),
                      ConsentFields(
                        docs: documents,
                        adult: adult,
                        agreed: agreed,
                        busy: busy,
                        loading: loading,
                        retry: loadDocuments,
                        onAdult: (v) => setState(() => adult = v),
                        onAgree: (v) => setState(() => agreed = v),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: allowed ? submit : null,
                      child: Text(register ? 'Criar conta' : 'Entrar'),
                    ),
                    TextButton(
                      onPressed: busy ? null : toggle,
                      child: Text(register ? 'Já tenho conta' : 'Criar conta'),
                    ),
                  ],
                ),
              ),
            ),
          ),
  );
}

class Home extends StatefulWidget {
  final Api api;
  const Home(this.api, {super.key});
  @override
  State<Home> createState() => _Home();
}

class _Home extends State<Home> {
  int tab = 0, version = 0;
  final feed = GlobalKey<_Timeline>();
  Api get api => widget.api;
  @override
  void initState() {
    super.initState();
    api.onExpired = () {
      if (!mounted) return;
      clearPhotos();
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const Login()),
        (_) => false,
      );
    };
  }

  void profile() {
    clearPhotos();
    setState(() {
      tab = 2;
      version++;
    });
  }

  @override
  void dispose() {
    api.onExpired = null;
    api.client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: [
        if (tab == 0)
          IconButton(
            tooltip: "Buscar pessoas",
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PeopleSearch(
                  api,
                  onAccessChanged: () => feed.currentState?.load(reset: true),
                ),
              ),
            ),
          ),
      ],
      title: Text(
        ['Por Agora', 'Trocar PFP', '@${api.handle}', 'Configurações'][tab],
        style: const TextStyle(fontWeight: FontWeight.w900),
      ),
    ),
    body: SafeArea(
      child: switch (tab) {
        0 => Timeline(api, key: feed, onCompose: () => setState(() => tab = 1)),
        1 => Compose(api, profile),
        2 => Timeline(
          api,
          handle: api.handle,
          key: ValueKey(version),
          onCompose: () => setState(() => tab = 1),
        ),
        _ => Settings(api),
      },
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: (v) => setState(() => tab = v),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.dynamic_feed), label: 'Feed'),
        NavigationDestination(
          icon: Icon(Icons.add_box_outlined),
          label: 'Trocar',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          label: 'Perfil',
        ),
        NavigationDestination(icon: Icon(Icons.tune), label: 'Ajustes'),
      ],
    ),
  );
}

class Settings extends StatefulWidget {
  final Api api;
  const Settings(this.api, {super.key});
  @override
  State<Settings> createState() => _Settings();
}

class _Settings extends State<Settings> {
  void setBusy(bool value) => setState(() => busy = value);
  String handle = '';
  bool busy = false;
  Future<void> act(String action) async {
    if (!RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(handle)) {
      notice(context, 'Informe o usuário sem @.');
      return;
    }
    setState(() => busy = true);
    try {
      await widget.api.call('/relations/$handle/$action', body: {});
      clearPhotos();
      notice(context, 'Relação atualizada.');
    } catch (e) {
      notice(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text(
        'Relações',
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.people_outline),
        title: const Text('Pedidos e amizades'),
        trailing: const Icon(Icons.chevron_right),
        onTap: busy
            ? null
            : () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => Friendships(widget.api)),
              ),
      ),
      const Text(
        'Bloquear desfaz a amizade e remove os dois vínculos de seguir.',
      ),
      const SizedBox(height: 16),
      TextField(
        decoration: const InputDecoration(labelText: 'Usuário sem @'),
        onChanged: (v) => handle = v.trim().toLowerCase(),
      ),
      Wrap(
        spacing: 8,
        children: [
          for (final e in const {
            'request': 'Pedir amizade',
            'follow': 'Seguir',
            'unfollow': 'Deixar de seguir',
            'block': 'Bloquear',
            'unblock': 'Desbloquear',
          }.entries)
            OutlinedButton(
              onPressed: busy ? null : () => act(e.key),
              child: Text(e.value),
            ),
        ],
      ),
      const Divider(),
      const Text(
        'Seus dados e privacidade',
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
      ),
      _SearchVisibility(widget.api, enabled: !busy),
      for (final deleting in [false, true])
        ListTile(
          minTileHeight: 56,
          leading: Icon(
            deleting ? Icons.delete_outline : Icons.download_outlined,
          ),
          title: Text(
            deleting ? 'Excluir minha conta' : 'Exportar meus dados (ZIP)',
            style: TextStyle(
              color: deleting ? const Color(0xffffb4ab) : Colors.white,
            ),
          ),
          onTap: busy ? null : () => accountAction(deleting),
        ),
      const Divider(),
      TextButton(
        onPressed: busy
            ? null
            : () async {
                setState(() => busy = true);
                try {
                  final revoked = await widget.api.logout();
                  if (!context.mounted) return;
                  if (!revoked)
                    notice(
                      context,
                      'Você saiu neste aparelho. Não foi possível confirmar a revogação no servidor.',
                    );
                  clearPhotos();
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const Login()),
                    (_) => false,
                  );
                } catch (_) {
                  if (mounted) setState(() => busy = false);
                  notice(
                    context,
                    'Falha ao apagar a sessão. Tente sair novamente.',
                  );
                }
              },
        child: const Text('Sair'),
      ),
    ],
  );
}
