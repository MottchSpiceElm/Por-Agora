part of 'api.dart';

/// One key per draft, retained after a lost response.
String newUploadKey() {
  final rng = Random.secure();
  return List.generate(
    16,
    (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

class UploadAttempt {
  UploadAttempt(this.key, this.progress);
  final String key;
  final ValueChanged<int> progress;
  String? measurement;
  int _streamMs = 0;

  // Counts the photo stream consumed by HTTP. This is not an acknowledgement
  // from the server. Leave completion to the HTTP response.
  Stream<List<int>> stream(Stream<List<int>> input, int total) async* {
    var sent = 0;
    var previous = -1;
    final totalClock = Stopwatch()..start();
    final clock = Stopwatch()..start();
    await for (final data in input) {
      yield data;
      sent += data.length;
      final percent = min(100, sent * 100 ~/ total);
      _streamMs = totalClock.elapsedMilliseconds;
      if (percent != previous &&
          (percent == 100 || clock.elapsedMilliseconds >= 75)) {
        previous = percent;
        clock.reset();
        progress(percent);
      }
    }
  }

  void finish(int elapsed, String? header) {
    if (header == null) return;
    final values = <String, double>{};
    for (final part in header.split(',')) {
      final entry = part.trim().split(';dur=');
      if (entry.length != 2) continue;
      final value = double.tryParse(entry.last);
      if (value != null && value.isFinite && value >= 0)
        values[entry.first] = value;
    }
    if (!['queue', 'receive', 'image', 'save'].every(values.containsKey))
      return;
    measurement =
        'HTTP ${elapsed}ms · fluxo local ${_streamMs}ms · fila ${values["queue"]}ms · leitura ${values["receive"]}ms · imagem ${values["image"]}ms · gravação ${values["save"]}ms';
  }
}
