part of 'main.dart';

double _photoSize(double width) => math.min(310.0, width * .73);

Widget _placeholder(double width, double height, double radius) => Container(
  width: width,
  height: height,
  decoration: BoxDecoration(
    color: const Color(0xff242426),
    borderRadius: BorderRadius.circular(radius),
  ),
);

Widget _waitingPhoto(double size) => Semantics(
  label: 'Carregando foto',
  image: true,
  child: _placeholder(size, size, size * .18),
);

// Static shapes avoid a ticker for each item in the scrolling list.
class _TimelineSkeleton extends StatelessWidget {
  final bool profile;
  const _TimelineSkeleton(this.profile);
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: profile ? 'Carregando perfil' : 'Carregando trocas',
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
      child: LayoutBuilder(
        builder: (context, b) {
          final side = _photoSize(b.maxWidth);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: profile ? 48 : 26,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _placeholder(b.maxWidth * .36, 15, 8),
                ),
              ),
              const SizedBox(height: 4),
              _placeholder(b.maxWidth * .56, 11, 6),
              const SizedBox(height: 16),
              Center(child: _placeholder(side, side, side * .18)),
              const SizedBox(height: 14),
              _placeholder(b.maxWidth * .46, 13, 7),
            ],
          );
        },
      ),
    ),
  );
}

class _TimelineMessage extends StatelessWidget {
  final String title;
  final String detail;
  final IconData icon;
  final String? action;
  final VoidCallback? onTap;
  const _TimelineMessage(
    this.title,
    this.detail,
    this.icon, {
    this.action,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 42),
    child: Column(
      children: [
        Icon(icon, size: 38, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          detail,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, height: 1.45),
        ),
        if (onTap != null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: onTap,
              child: Text(action!, textAlign: TextAlign.center),
            ),
          ),
      ],
    ),
  );
}
