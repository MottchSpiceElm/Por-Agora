import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class SessionStore {
  Future<String?> read();
  Future<void> save(String? refresh);
}

class DeviceStore implements SessionStore {
  DeviceStore(String origin)
    : key = 'pa.session.' + base64Url.encode(utf8.encode(origin));
  final String key;
  static const storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  // No navegador, as credenciais vivem somente na memória da aba.
  @override
  Future<String?> read() async => kIsWeb ? null : storage.read(key: key);
  @override
  Future<void> save(String? refresh) async {
    if (kIsWeb) return;
    if (refresh == null) {
      await storage.delete(key: key);
    } else {
      await storage.write(key: key, value: refresh);
    }
  }
}
