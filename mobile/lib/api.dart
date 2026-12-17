import 'dart:async';
import 'dart:math';
import 'session.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;

part 'upload.dart';

typedef RowData = Map<String, dynamic>;
final base = apiBase();
String apiBase() {
  const configured = String.fromEnvironment('API');
  if (configured.isNotEmpty) return configured.replaceFirst(RegExp(r'/+$'), '');
  if (kIsWeb) return '${Uri.base.origin}/api';
  if (kReleaseMode) return 'https://api.poragora.com.br';
  return 'http://${defaultTargetPlatform == TargetPlatform.android ? "10.0.2.2" : "127.0.0.1"}:3000';
}

class LegalNotice {
  final String privacy, terms, privacyVersion, termsVersion;
  const LegalNotice(
    this.privacy,
    this.terms,
    this.privacyVersion,
    this.termsVersion,
  );
  factory LegalNotice.parse(RowData data) {
    final docs = LegalNotice(
      data['privacy'],
      data['terms'],
      data['privacy_version'],
      data['terms_version'],
    );
    final hash = RegExp(r'^[a-f0-9]{64}$');
    if (docs.privacy.trim().isEmpty ||
        docs.terms.trim().isEmpty ||
        !hash.hasMatch(docs.privacyVersion) ||
        !hash.hasMatch(docs.termsVersion)) {
      throw const FormatException('Documentos indisponíveis');
    }
    return docs;
  }
}

class ReviewRequired implements Exception {}

String _waitMessage(http.BaseResponse response) {
  final delay = int.tryParse(response.headers['retry-after'] ?? '') ?? 60;
  final seconds = delay.clamp(1, 3600);
  return 'Muitas tentativas. Aguarde $seconds s antes de tentar novamente.';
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
    _attempt = null;
    token = result['token'];
    handle = result['handle'];
    _validFor = result['expires_in'] as int;
    _age
      ..reset()
      ..start();
  }

  Future<LegalNotice> legalNotice() async => LegalNotice.parse(
    await _request(
      '/legal/notice',
      anonymous: true,
    ).timeout(const Duration(seconds: 10)),
  );

  Future<void> authenticate(
    bool register,
    String username,
    String password, {
    String? invite,
    LegalNotice? documents,
    bool adultConfirmed = false,
    bool accepted = false,
  }) async {
    final code = (invite ?? '').trim().toLowerCase();
    if (register && !RegExp(r'^[a-f0-9]{32}$').hasMatch(code)) {
      throw 'Informe o código de convite de 32 caracteres.';
    }
    if (register && (!adultConfirmed || !accepted || documents == null))
      throw ReviewRequired();
    final result = await _request(
      register ? '/auth/register' : '/login',
      body: {
        'handle': username,
        'password': password,
        if (register) ...{
          'invite': code,
          'adult_confirmed': adultConfirmed,
          'privacy_accepted': accepted,
          'terms_accepted': accepted,
          'privacy_version': documents!.privacyVersion,
          'terms_version': documents.termsVersion,
        },
      },
      anonymous: true,
    );
    await _accept(result);
  }

  // Uma única escrita no cofre associa a tentativa à credencial original.
  // O formato simples continua válido para instalações anteriores.
  String? _attempt;
  int _started = 0;
  bool get _inWindow {
    final elapsed = DateTime.now().millisecondsSinceEpoch - _started;
    return elapsed >= 0 && elapsed < 8000;
  }

  Future<bool> restore() async {
    final saved = await _store.read();
    if (saved == null) return false;
    if (saved.startsWith('{')) {
      final entry = jsonDecode(saved) as RowData;
      _refresh = entry['refresh_token'] as String;
      _attempt = entry['attempt_id'] as String;
      _started = entry['started'] as int;
    } else {
      _refresh = saved;
      _attempt = null;
    }
    return _renew();
  }

  Future<bool> _renew() {
    if (_closing || _refresh == null) return Future.value(false);
    return _pending ??= _rotate().whenComplete(() => _pending = null);
  }

  Future<bool> _rotate() async {
    final firstAttempt = _attempt == null;
    if (_attempt == null) {
      final random = Random.secure();
      final id = List.generate(
        32,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      _started = DateTime.now().millisecondsSinceEpoch;
      await _store.save(
        jsonEncode({
          'refresh_token': _refresh,
          'attempt_id': id,
          'started': _started,
        }),
      );
      _attempt = id;
    }
    final body = {'refresh_token': _refresh, 'attempt_id': _attempt};
    for (var i = 0; i < 2; i++) {
      if (!_inWindow) {
        await _forget();
        return false;
      }
      try {
        final result = await _request('/refresh', body: body, anonymous: true);
        await _accept(result);
        return true;
      } on _RateLimited catch (e) {
        // Só descarte o identificador se nenhuma resposta anterior se perdeu.
        if (firstAttempt && i == 0) {
          await _store.save(_refresh);
          _attempt = null;
        }
        throw e.message;
      } on _Unauthorized {
        await _forget();
        return false;
      } catch (error) {
        if (i > 0 ||
            _closing ||
            (error is! TimeoutException && error is! http.ClientException)) {
          rethrow;
        }
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }
    return false;
  }

  Future<void> _forget() async {
    token = '';
    _refresh = null;
    _attempt = null;
    await _store.save(null);
    if (!_closing) onExpired?.call();
  }

  Future<http.StreamedResponse> exportData() async {
    await ensureAccess();
    final req = http.Request('GET', Uri.parse('$base/account/export'))
      ..followRedirects = false
      ..headers.addAll(headers);
    final res = await client.send(req).timeout(const Duration(minutes: 2));
    if (res.statusCode != 200 ||
        res.headers['content-type'] != 'application/zip' ||
        res.contentLength == null) {
      await res.stream.drain<void>();
      if (res.statusCode == 429) throw _waitMessage(res);
      throw 'Não foi possível exportar agora. Tente novamente.';
    }
    return res;
  }

  Future<void> deleteAccount(String password) async {
    await call('/account/delete', body: {'password': password});
    _closing = true;
    try {
      try {
        await _pending;
      } catch (_) {}
      await _forget();
    } finally {
      handle = '';
      onExpired?.call();
    }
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
      _attempt != null ||
      _age.elapsed.inSeconds >= _validFor - 60 ||
      _pending != null;
  Future<void> ensureAccess() async {
    if (_closing || _refresh == null) throw 'Entre novamente.';
    if (needsRefresh) {
      if (!await _renew()) throw 'Entre novamente.';
    }
  }

  static const _privacy = '/account/privacy';

  Future<bool> searchVisibility({bool? searchable}) async {
    final result = await call(
      _privacy,
      body: searchable == null ? null : {'searchable': searchable},
    );
    return result['searchable'] as bool;
  }

  Future<dynamic> call(
    String path, {
    RowData? body,
    XFile? photo,
    bool remove = false,
  }) => _authorized(
    () => _request(path, body: body, photo: photo, remove: remove),
  );

  Future<void> upload(XFile photo, RowData body, UploadAttempt attempt) async {
    await _authorized(
      () => _request('/swaps', body: body, photo: photo, attempt: attempt),
    );
  }

  Future<dynamic> _authorized(Future<dynamic> Function() send) async {
    await ensureAccess();
    final sent = token;
    try {
      return await send();
    } on _Unauthorized {
      if (_closing || _refresh == null || (sent == token && !await _renew())) {
        throw 'Entre novamente.';
      }
      // A rejeição ocorre antes de executar a operação.
      try {
        return await send();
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
    UploadAttempt? attempt,
  }) async {
    final uri = Uri.parse('$base$path');
    final http.BaseRequest req;
    final abort = Completer<void>();
    if (photo != null) {
      final length = await photo.length();
      if (length < 1 || length > 8 * 1024 * 1024) {
        throw 'Escolha uma imagem válida de até 8 MB.';
      }
      req =
          http.AbortableMultipartRequest(
              'POST',
              uri,
              abortTrigger: abort.future,
            )
            ..fields['details'] = jsonEncode(body)
            ..files.add(
              http.MultipartFile(
                'photo',
                attempt?.stream(photo.openRead(), length) ?? photo.openRead(),
                length,
                filename: 'pfp',
              ),
            );
    } else {
      final r = http.Request(
        remove
            ? 'DELETE'
            : body == null
            ? 'GET'
            : path == _privacy
            ? 'PATCH'
            : 'POST',
        uri,
      );
      if (body != null) {
        r.headers['Content-Type'] = 'application/json';
        r.bodyBytes = utf8.encode(jsonEncode(body));
      }
      req = r;
    }
    if (attempt != null) req.headers['Idempotency-Key'] = attempt.key;
    req.followRedirects = false;
    if (!anonymous) req.headers.addAll(headers);
    final clock = Stopwatch()..start();
    final res = await client
        .send(req)
        .then(http.Response.fromStream)
        .timeout(
          Duration(seconds: path == '/refresh' ? 4 : 45),
          onTimeout: () {
            if (photo != null) abort.complete();
            throw TimeoutException('Tempo esgotado');
          },
        );
    if (res.statusCode == 200) {
      attempt?.finish(clock.elapsedMilliseconds, res.headers['server-timing']);
    }
    if (res.statusCode == 401 && path != '/login' && path != '/auth/register')
      throw _Unauthorized();
    if (res.statusCode == 429) {
      final message = _waitMessage(res);
      if (path == '/refresh') throw _RateLimited(message);
      throw message;
    }
    if (res.statusCode >= 300) {
      if (path == '/auth/register' && res.statusCode == 422)
        throw ReviewRequired();
      throw switch (res.statusCode) {
        400 =>
          'Confira os dados ou escolha uma imagem JPEG, PNG ou WebP válida.',
        401 => 'Confira o login ou entre novamente.',
        403 =>
          path == '/account/delete'
              ? 'Senha atual incorreta.'
              : path == '/auth/register'
              ? 'Cadastros fechados no momento.'
              : 'Você não tem permissão para esta ação.',
        410 => 'Convite inválido, expirado ou já utilizado.',
        404 => 'Este conteúdo ou pedido não está disponível.',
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

class _RateLimited implements Exception {
  final String message;
  const _RateLimited(this.message);
}
