import 'session.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;

typedef RowData = Map<String, dynamic>;
final base = apiBase();
String apiBase() {
  const configured = String.fromEnvironment('API');
  if (configured.isNotEmpty) return configured.replaceFirst(RegExp(r'/+$'), '');
  if (kIsWeb) return '${Uri.base.origin}/api';
  if (kReleaseMode) return 'https://api.poragora.com.br';
  return 'http://${defaultTargetPlatform == TargetPlatform.android ? "10.0.2.2" : "127.0.0.1"}:3000';
}

class Api {
  Api({http.Client? httpClient, SessionStore? store})
    : client = httpClient ?? http.Client(),
      _store = store ?? DeviceStore(base);
  final http.Client client;
  final SessionStore _store;
  String? _refresh;
  Future<bool>? _pending;
  bool _closing = false;
  final _age = Stopwatch();
  int _validFor = 0;
  VoidCallback? onExpired;

  Future<void> _accept(RowData result) async {
    final next = result['refresh_token'] as String;
    await _store.save(next);
    _refresh = next;
    token = result['token'];
    handle = result['handle'];
    _validFor = result['expires_in'] as int;
    _age
      ..reset()
      ..start();
  }

  Future<void> authenticate(
    bool register,
    String username,
    String password,
  ) async {
    final result = await _request(
      register ? '/register' : '/login',
      body: {'handle': username, 'password': password},
      anonymous: true,
    );
    await _accept(result);
  }

  Future<bool> restore() async {
    _refresh = await _store.read();
    return _refresh != null && await _renew();
  }

  Future<bool> _renew() {
    if (_closing || _refresh == null) return Future.value(false);
    return _pending ??= _rotate().whenComplete(() => _pending = null);
  }

  Future<bool> _rotate() async {
    try {
      final result = await _request(
        '/refresh',
        body: {'refresh_token': _refresh},
        anonymous: true,
      );
      await _accept(result);
      return true;
    } on _Unauthorized {
      await _forget();
      return false;
    }
  }

  Future<void> _forget() async {
    token = '';
    _refresh = null;
    await _store.save(null);
    if (!_closing) onExpired?.call();
  }

  Future<bool> logout() async {
    _closing = true;
    try {
      try {
        await _pending;
      } catch (_) {}
      final current = _refresh;
      await _forget();
      if (current == null) return true;
      try {
        await _request(
          '/logout',
          body: {'refresh_token': current},
          anonymous: true,
        ).timeout(const Duration(seconds: 6));
        return true;
      } catch (_) {
        return false;
      }
    } finally {
      _closing = false;
    }
  }

  bool get needsRefresh =>
      _age.elapsed.inSeconds >= _validFor - 60 || _pending != null;
  Future<void> ensureAccess() async {
    if (_closing || _refresh == null) throw 'Entre novamente.';
    if (needsRefresh) {
      if (!await _renew()) throw 'Entre novamente.';
    }
  }

  Future<dynamic> call(
    String path, {
    RowData? body,
    XFile? photo,
    bool remove = false,
  }) async {
    await ensureAccess();
    final sent = token;
    try {
      return await _request(path, body: body, photo: photo, remove: remove);
    } on _Unauthorized {
      if (_closing || _refresh == null || (sent == token && !await _renew())) {
        throw 'Entre novamente.';
      }
      // Só repete após 401. O servidor autentica antes de executar a operação.
      try {
        return await _request(path, body: body, photo: photo, remove: remove);
      } on _Unauthorized {
        await _forget();
        throw 'Entre novamente.';
      }
    }
  }

  final session = DateTime.now().microsecondsSinceEpoch;
  String handle = '', token = '';
  Map<String, String> get headers => {'Authorization': 'Bearer $token'};
  Future<dynamic> _request(
    String path, {
    RowData? body,
    XFile? photo,
    bool remove = false,
    bool anonymous = false,
  }) async {
    final uri = Uri.parse('$base$path');
    final http.BaseRequest req;
    if (photo != null) {
      req = http.MultipartRequest('POST', uri)
        ..fields['details'] = jsonEncode(body)
        ..files.add(
          http.MultipartFile(
            'photo',
            photo.openRead(),
            await photo.length(),
            filename: 'pfp',
          ),
        );
    } else {
      final r = http.Request(
        remove
            ? 'DELETE'
            : body == null
            ? 'GET'
            : 'POST',
        uri,
      );
      if (body != null) {
        r.headers['Content-Type'] = 'application/json';
        r.bodyBytes = utf8.encode(jsonEncode(body));
      }
      req = r;
    }
    req.followRedirects = false;
    if (!anonymous) req.headers.addAll(headers);
    final res = await client
        .send(req)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 45));
    if (res.statusCode == 401 && path != '/login' && path != '/register')
      throw _Unauthorized();
    if (res.statusCode >= 300) {
      throw switch (res.statusCode) {
        400 =>
          'Confira os dados ou escolha uma imagem JPEG, PNG ou WebP válida.',
        401 => 'Confira o login ou entre novamente.',
        404 => 'Registro ou solicitação indisponível.',
        409 => 'Nome já usado ou relação já existente.',
        413 => 'Imagem acima de 8 MB.',
        _ => 'Falha no servidor. Atualize antes de tentar novamente.',
      };
    }
    return res.bodyBytes.isEmpty
        ? null
        : jsonDecode(utf8.decode(res.bodyBytes));
  }
}

class _Unauthorized implements Exception {}
