import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

Future<bool> saveZip(Future<http.StreamedResponse> Function() fetch) async {
  const channel = MethodChannel('br.com.por_agora/export');
  final file = File((await channel.invokeMethod<String>('prepare'))!);
  try {
    final response = await fetch();
    await response.stream
        .timeout(const Duration(seconds: 45))
        .pipe(file.openWrite());
    if (await file.length() != response.contentLength) {
      throw 'Download incompleto. Tente novamente.';
    }
    return await channel.invokeMethod<bool>('save') ?? false;
  } finally {
    if (await file.exists()) await file.delete();
  }
}
