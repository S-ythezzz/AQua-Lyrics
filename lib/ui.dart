import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'settings.dart';

ThemeData appTheme(Brightness brightness, Color seed) {
  final colors = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: colors.surface,
    sliderTheme: SliderThemeData(
      trackHeight: 4,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerHighest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: colors.surfaceContainer,
      margin: EdgeInsets.zero,
    ),
  );
}

String clock(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// A colour for a song that has no cover. The same name always gives the same.
Color songColor(String seed) {
  var hash = 0x811c9dc5;
  for (final unit in seed.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
  }
  return HSLColor.fromAHSL(1, (hash % 360).toDouble(), 0.62, 0.52).toColor();
}

/// Square cover picture, or a coloured tile when the song has none.
class Cover extends StatelessWidget {
  const Cover({
    super.key,
    required this.seed,
    this.image,
    this.size = 44,
    this.shape = CoverShape.rounded,
    this.mascot = false,
  });

  final String seed;
  final ImageProvider? image;
  final double size;
  final CoverShape shape;

  /// Shows the app's character when the song has no cover.
  final bool mascot;

  Widget _picture() {
    if (image != null) {
      return Image(image: image!, fit: BoxFit.cover, gaplessPlayback: true);
    }
    final base = songColor(seed);
    final other = HSLColor.fromColor(base).withHue(
      (HSLColor.fromColor(base).hue + 50) % 360,
    ).withLightness(0.34).toColor();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base, other],
        ),
      ),
      child: mascot
          ? Padding(
              padding: EdgeInsets.all(size * 0.06),
              child: Image.asset(
                'assets/icon.png',
                fit: BoxFit.contain,
                cacheWidth: max(48, (size * 2).round()),
                errorBuilder: (_, _, _) =>
                    Icon(Icons.music_note, color: Colors.white, size: size * .5),
              ),
            )
          : Icon(Icons.music_note, color: Colors.white, size: size * 0.5),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (shape == CoverShape.vinyl) return _vinyl();
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        // Behind a picture with see-through parts, and under its shadow.
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(
          shape == CoverShape.square ? size * 0.03 : size * 0.22,
        ),
        boxShadow: size < 120
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: size * 0.12,
                  offset: Offset(0, size * 0.05),
                ),
              ],
      ),
      child: _picture(),
    );
  }

  Widget _vinyl() {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(
                colors: [Color(0xff26262b), Color(0xff0a0a0c)],
              ),
              boxShadow: size < 120
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: size * 0.1,
                        offset: Offset(0, size * 0.04),
                      ),
                    ],
            ),
          ),
          CustomPaint(size: Size.square(size), painter: _Grooves()),
          ClipOval(
            child: SizedBox(
              width: size * 0.42,
              height: size * 0.42,
              child: _picture(),
            ),
          ),
          Container(
            width: size * 0.05,
            height: size * 0.05,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xff0a0a0c),
            ),
          ),
        ],
      ),
    );
  }
}

class _Grooves extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = Colors.white.withValues(alpha: 0.07);
    final middle = size.center(Offset.zero);
    for (var r = size.width * 0.25; r < size.width * 0.49; r += size.width * 0.018) {
      canvas.drawCircle(middle, r, paint);
    }
  }

  @override
  bool shouldRepaint(_Grooves old) => false;
}

/// A cover that turns while music plays, if it is a record.
class SpinningCover extends StatefulWidget {
  const SpinningCover({super.key, required this.cover, required this.spinning});

  final Cover cover;
  final bool spinning;

  @override
  State<SpinningCover> createState() => _SpinningCoverState();
}

class _SpinningCoverState extends State<SpinningCover>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );

  bool get _on => widget.spinning && widget.cover.shape == CoverShape.vinyl;

  @override
  void initState() {
    super.initState();
    if (_on) _turn.repeat();
  }

  @override
  void didUpdateWidget(SpinningCover old) {
    super.didUpdateWidget(old);
    if (_on && !_turn.isAnimating) {
      _turn.repeat();
    } else if (!_on && _turn.isAnimating) {
      // Stays where it stopped.
      _turn.stop(canceled: false);
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RotationTransition(turns: _turn, child: widget.cover);
}

/// Centred icon, message and optional button for empty screens.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            if (detail != null) ...[
              const SizedBox(height: 6),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

/// Asks for one or more lines of text. Returns null when cancelled.
Future<List<String>?> askFields(
  BuildContext context, {
  required String title,
  required List<({String label, String value})> fields,
  String confirm = 'Save',
  int maxLines = 1,
}) {
  final values = [for (final f in fields) f.value];
  return showDialog<List<String>>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < fields.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextFormField(
                    initialValue: fields[i].value,
                    autofocus: i == 0,
                    maxLines: maxLines,
                    decoration: InputDecoration(labelText: fields[i].label),
                    onChanged: (v) => values[i] = v,
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, values),
          child: Text(confirm),
        ),
      ],
    ),
  );
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String detail,
  required String action,
}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(detail),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return answer ?? false;
}
