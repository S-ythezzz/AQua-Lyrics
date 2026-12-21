import 'package:material_ui/material_ui.dart';

import 'lyrics.dart';
import 'settings.dart';

/// How lyric lines are drawn, from the player's settings.
class LyricLook {
  const LyricLook({
    this.scale = 1,
    this.left = false,
    this.original = true,
    this.roman = true,
    this.highlight = true,
  });

  factory LyricLook.of(Settings s) => LyricLook(
    scale: s.lyricsScale,
    left: s.lyricsLeft,
    original: s.showOriginal,
    roman: s.showRoman,
    highlight: s.highlight,
  );

  final double scale;
  final bool left;
  final bool original;
  final bool roman;
  final bool highlight;
}

/// One lyric line with its pronunciation underneath.
class LyricTile extends StatelessWidget {
  const LyricTile({
    super.key,
    required this.line,
    required this.roman,
    this.look = const LyricLook(),
    this.active = false,
    this.dim = false,
    this.onTap,
    this.onMenu,
  });

  final LyricLine line;
  final String? roman;
  final LyricLook look;
  final bool active;
  final bool dim;
  final VoidCallback? onTap;

  /// Asked for by a right click or a long press, at this point on the screen.
  final void Function(Offset where)? onMenu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final roman = this.roman;
    final marked = active && look.highlight;
    final hasRoman = look.roman && roman != null && roman.isNotEmpty;
    // Without a pronunciation the original is shown whatever the setting.
    final hasOriginal = look.original || !hasRoman;
    final align = look.left ? TextAlign.left : TextAlign.center;
    final tile = InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: marked ? colors.primaryContainer : null,
        ),
        child: Opacity(
          opacity: dim ? 0.55 : 1,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: look.left
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              if (hasOriginal)
                Text(
                  line.text,
                  textAlign: align,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontSize: (theme.textTheme.headlineSmall?.fontSize ?? 24) *
                        look.scale,
                    color: marked
                        ? colors.onPrimaryContainer
                        : (active ? colors.primary : null),
                    fontWeight: active ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              if (hasRoman) ...[
                if (hasOriginal) const SizedBox(height: 4),
                Text(
                  roman,
                  textAlign: align,
                  style: hasOriginal
                      ? theme.textTheme.bodyLarge?.copyWith(
                          fontSize:
                              (theme.textTheme.bodyLarge?.fontSize ?? 16) *
                              look.scale,
                          color: marked
                              ? colors.onPrimaryContainer
                              : colors.primary,
                        )
                      : theme.textTheme.headlineSmall?.copyWith(
                          fontSize:
                              (theme.textTheme.headlineSmall?.fontSize ?? 24) *
                              look.scale,
                          color: marked
                              ? colors.onPrimaryContainer
                              : (active ? colors.primary : null),
                          fontWeight: active ? FontWeight.bold : FontWeight.w500,
                        ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    final menu = onMenu;
    if (menu == null) return tile;
    return GestureDetector(
      onLongPressStart: (d) => menu(d.globalPosition),
      onSecondaryTapUp: (d) => menu(d.globalPosition),
      child: tile,
    );
  }
}
