part of 'main.dart';

const _adultLabel = 'Declaro ter 18 anos ou mais';
const _agreementLabel =
    'Li e concordo com o Aviso de Privacidade e os Termos da Beta';
const _readLabel = 'Ler aviso e termos completos';
const _lime = Color(0xffdbff72);

class _LegalReader extends StatelessWidget {
  const _LegalReader(this.docs);
  final LegalNotice docs;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      title: const Text('Documentos da beta'),
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
        children: [
          for (final doc in [
            (docs.privacy, docs.privacyVersion),
            (docs.terms, docs.termsVersion),
          ]) ...[
            Semantics(
              header: true,
              child: Text(
                doc.$1.split('\n').first,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Text(
              doc.$1.split('\n').skip(1).join('\n').trim(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              'Versão SHA-256 · ${doc.$2}',
              style: const TextStyle(color: _lime, fontSize: 14),
            ),
            const Divider(height: 40),
          ],
        ],
      ),
    ),
  );
}

class ConsentFields extends StatelessWidget {
  const ConsentFields({
    super.key,
    required this.docs,
    required this.adult,
    required this.agreed,
    required this.busy,
    required this.loading,
    required this.retry,
    required this.onAdult,
    required this.onAgree,
  });
  final LegalNotice? docs;
  final bool adult, agreed, busy, loading;
  final VoidCallback retry;
  final ValueChanged<bool> onAdult, onAgree;

  void read(BuildContext context) {
    FocusScope.of(context).unfocus();
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    Navigator.push<void>(
      context,
      PageRouteBuilder<void>(
        transitionDuration: duration,
        reverseTransitionDuration: duration,
        pageBuilder: (_, _, _) => _LegalReader(docs!),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget check(String label, bool value, ValueChanged<bool> update) =>
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          materialTapTargetSize: MaterialTapTargetSize.padded,
          activeColor: _lime,
          checkColor: Colors.black,
          title: Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 16),
          ),
          value: value,
          onChanged: busy || docs == null ? null : (v) => update(v == true),
        );
    return Material(
      color: Colors.black,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          check(_adultLabel, adult, onAdult),
          check(_agreementLabel, agreed, onAgree),
          if (loading || docs == null)
            Semantics(
              liveRegion: true,
              child: Text(
                loading
                    ? 'Carregando documentos…'
                    : 'Documentos indisponíveis. O cadastro exige a versão vigente.',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          if (!loading)
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: _lime,
                minimumSize: const Size(48, 48),
              ),
              onPressed: busy
                  ? null
                  : docs == null
                  ? retry
                  : () => read(context),
              child: Text(
                docs == null ? 'Tentar carregar novamente' : _readLabel,
              ),
            ),
        ],
      ),
    );
  }
}
