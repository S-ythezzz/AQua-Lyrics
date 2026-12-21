import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'settings.dart';

/// What the whole window is painted on: nothing special, a soft glow of the
/// accent colour, or the cover of the song, blurred.
class BackdropView extends StatelessWidget {
  const BackdropView({super.key, required this.app, required this.child});

  final AppController app;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([app, app.settings]),
      builder: (context, _) {
        final colors = Theme.of(context).colorScheme;
        final art = app.artwork;
        final mode = app.settings.backdrop;
        final Widget back;
        if (mode == Backdrop.cover && art != null) {
          back = Stack(
            fit: StackFit.expand,
            children: [
              ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
                child: Image.memory(art, fit: BoxFit.cover, gaplessPlayback: true),
              ),
              ColoredBox(color: colors.surface.withValues(alpha: 0.78)),
            ],
          );
        } else if (mode == Backdrop.plain) {
          back = ColoredBox(color: colors.surface);
        } else {
          back = DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(
                    colors.primary.withValues(alpha: 0.26),
                    colors.surface,
                  ),
                  colors.surface,
                  Color.alphaBlend(
                    colors.tertiary.withValues(alpha: 0.16),
                    colors.surface,
                  ),
                ],
              ),
            ),
          );
        }
        return Stack(
          fit: StackFit.expand,
          children: [RepaintBoundary(child: back), child],
        );
      },
    );
  }
}
