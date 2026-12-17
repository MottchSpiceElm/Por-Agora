part of 'main.dart';

const labels = {'private': 'Só eu', 'friends': 'Amigos', 'public': 'Público'};

class Compose extends StatefulWidget {
  final Api api;
  final VoidCallback done;
  final String? source;
  final Future<XFile?> Function()? selectPhoto;
  const Compose(
    this.api,
    this.done, {
    this.source,
    this.selectPhoto,
    super.key,
  });
  @override
  State<Compose> createState() => _Compose();
}

class _Compose extends State<Compose> {
  XFile? file;
  Uint8List? previewBytes;
  String caption = '', visibility = 'private';
  double offset = 0;
  bool busy = false;
  bool picking = false;
  int? progress;
  String? failure;
  String? draft;
  UploadAttempt? active;
  static const baseline = !kReleaseMode && bool.fromEnvironment('PFP_BASELINE');

  void edited() {
    draft = null;
    failure = null;
  }

  Future<void> pick() async {
    if (busy) return;
    setState(() {
      busy = true;
      picking = true;
    });
    try {
      final x =
          await (widget.selectPhoto?.call() ??
              ImagePicker().pickImage(
                source: ImageSource.gallery,
                maxWidth: baseline ? 1280 : 1024,
                maxHeight: baseline ? 1280 : 1024,
                imageQuality: baseline ? 92 : 82,
                requestFullMetadata: false,
              ));
      if (x == null) return;
      if (await x.length() > 8 * 1024 * 1024)
        throw 'Selecione uma foto menor que 8 MB.';
      final bytes = await x.readAsBytes();
      if (mounted)
        setState(() {
          edited();
          file = x;
          previewBytes = bytes;
          offset = 0;
        });
    } catch (e) {
      if (mounted)
        notice(context, e is String ? e : 'Não consegui abrir a galeria.');
    } finally {
      if (mounted)
        setState(() {
          busy = false;
          picking = false;
        });
    }
  }

  Future<void> publish() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      failure = null;
      progress = file == null ? null : 0;
    });
    final body = <String, dynamic>{
      'caption': caption.trim(),
      'visibility': visibility,
      'offset': offset,
    };
    try {
      if (widget.source == null) {
        late final UploadAttempt attempt;
        attempt = UploadAttempt(draft ??= newUploadKey(), (value) {
          if (mounted && active == attempt) setState(() => progress = value);
        });
        active = attempt;
        await widget.api.upload(file!, body, attempt);
        if (mounted &&
            !kReleaseMode &&
            const bool.fromEnvironment('PFP_METRICS') &&
            attempt.measurement != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 15),
              content: Text(
                '${previewBytes!.length} bytes · ${attempt.measurement}',
              ),
            ),
          );
        }
      } else {
        await widget.api.call('/swaps/${widget.source}/reuse', body: body);
      }
      clearPhotos();
      if (mounted) widget.done();
    } catch (e) {
      if (mounted) {
        failure = e is String
            ? e
            : e is TimeoutException
            ? 'A confirmação demorou demais. Confira seu perfil antes de reenviar.'
            : 'Envio sem confirmação. Confira a conexão e tente de novo.';
      }
    } finally {
      active = null;
      if (mounted)
        setState(() {
          busy = false;
          progress = null;
        });
    }
  }

  Widget preview(BuildContext context) {
    final pixels = math.min(
      1280,
      (240 * MediaQuery.devicePixelRatioOf(context)).ceil(),
    );
    return Image(
      image: ResizeImage(
        MemoryImage(previewBytes!),
        width: pixels,
        height: pixels,
        policy: ResizeImagePolicy.fit,
      ),
      alignment: Alignment(offset, offset),
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) =>
          const Center(child: Text('Escolha outra imagem')),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      const Text(
        'O que tem feito parte da sua vida ultimamente?',
        style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 16),
      Center(
        child: SizedBox.square(
          dimension: 240,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: widget.source != null
                ? photo(context, widget.api, widget.source!, 240)
                : file == null
                ? Material(
                    color: const Color(0xff19191c),
                    child: InkWell(
                      onTap: busy ? null : pick,
                      child: const Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 56,
                      ),
                    ),
                  )
                : preview(context),
          ),
        ),
      ),
      if (widget.source == null) ...[
        TextButton(
          onPressed: busy ? null : pick,
          child: Text(file == null ? 'Escolher na galeria' : 'Escolher outra'),
        ),
        if (file != null) ...[
          const Text('Enquadramento 1:1', textAlign: TextAlign.center),
          Slider(
            min: -1,
            max: 1,
            value: offset,
            onChanged: busy
                ? null
                : (v) => setState(() {
                    edited();
                    offset = v;
                  }),
          ),
        ],
      ],
      const SizedBox(height: 12),
      TextField(
        enabled: !busy,
        maxLength: 280,
        maxLines: 2,
        decoration: const InputDecoration(labelText: 'Legenda opcional'),
        onChanged: (v) => setState(() {
          edited();
          caption = v;
        }),
      ),
      if (caption.runes.length > 280)
        const Text('Reduza a legenda para até 280 caracteres Unicode.'),
      DropdownButton<String>(
        value: visibility,
        isExpanded: true,
        items: [
          for (final e in labels.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
        onChanged: busy
            ? null
            : (v) => setState(() {
                edited();
                visibility = v!;
              }),
      ),
      if (busy) ...[
        const SizedBox(height: 12),
        if (!(MediaQuery.disableAnimationsOf(context) &&
            (progress == null || progress == 100)))
          LinearProgressIndicator(
            value: progress == null || progress == 100 ? null : progress! / 100,
            semanticsLabel: picking ? 'Preparando imagem' : 'Enviando troca',
          ),
        const SizedBox(height: 12),
      ],
      if (failure != null)
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              failure!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
        onPressed:
            busy ||
                caption.runes.length > 280 ||
                (file == null && widget.source == null)
            ? null
            : publish,
        child: Text(
          !busy
              ? (failure == null ? 'Confirmar troca' : 'Tentar de novo')
              : picking
              ? 'Preparando foto…'
              : progress == null || progress == 100
              ? 'Aguardando confirmação…'
              : 'Enviando · $progress%',
        ),
      ),
    ],
  );
}
