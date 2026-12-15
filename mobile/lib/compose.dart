part of 'main.dart';

const labels = {'private': 'Só eu', 'friends': 'Amigos', 'public': 'Público'};

class Compose extends StatefulWidget {
  final Api api;
  final VoidCallback done;
  final String? source;
  const Compose(this.api, this.done, {this.source, super.key});
  @override
  State<Compose> createState() => _Compose();
}

class _Compose extends State<Compose> {
  XFile? file;
  Uint8List? previewBytes;
  String caption = '', visibility = 'private';
  double offset = 0;
  bool busy = false;
  Future<void> pick() async {
    setState(() => busy = true);
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 92,
        requestFullMetadata: false,
      );
      if (x == null) return;
      if (await x.length() > 8 * 1024 * 1024)
        throw 'Selecione uma foto menor que 8 MB.';
      final bytes = await x.readAsBytes();
      if (mounted)
        setState(() {
          file = x;
          previewBytes = bytes;
          offset = 0;
        });
    } catch (e) {
      notice(context, e is String ? e : 'Não consegui abrir a galeria.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> publish() async {
    setState(() => busy = true);
    try {
      await widget.api.call(
        widget.source == null ? '/swaps' : '/swaps/${widget.source}/reuse',
        body: {
          'caption': caption.trim(),
          'visibility': visibility,
          'offset': offset,
        },
        photo: file,
      );
      clearPhotos();
      if (mounted) widget.done();
    } catch (e) {
      notice(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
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
            onChanged: busy ? null : (v) => setState(() => offset = v),
          ),
        ],
      ],
      const SizedBox(height: 12),
      TextField(
        enabled: !busy,
        maxLength: 280,
        maxLines: 2,
        decoration: const InputDecoration(labelText: 'Legenda opcional'),
        onChanged: (v) => setState(() => caption = v),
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
        onChanged: busy ? null : (v) => setState(() => visibility = v!),
      ),
      FilledButton(
        onPressed:
            busy ||
                caption.runes.length > 280 ||
                (file == null && widget.source == null)
            ? null
            : publish,
        child: Text(busy ? 'Aguarde…' : 'Confirmar troca'),
      ),
    ],
  );
}
