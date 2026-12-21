import 'package:material_ui/material_ui.dart';

import 'collection.dart';
import 'controller.dart';
import 'play_queue.dart';
import 'settings.dart';
import 'shortcuts.dart';
import 'ui.dart';

/// What is playing, the transport buttons and the seek bar, shared by every
/// layout. Wide windows get the three-part bar of a desktop player; phones get
/// the buttons under the seek bar.
class PlayerBar extends StatefulWidget {
  const PlayerBar({
    super.key,
    required this.app,
    this.showInfo = true,
    this.onOpen,
    this.onCustomize,
    this.onFullScreen,
  });

  final AppController app;

  /// Whether a phone-sized bar names the song above the seek bar.
  final bool showInfo;

  /// Asked for by a tap on the song's name.
  final VoidCallback? onOpen;
  final VoidCallback? onCustomize;
  final VoidCallback? onFullScreen;

  @override
  State<PlayerBar> createState() => _PlayerBarState();
}

class _PlayerBarState extends State<PlayerBar> {
  double? _dragging;

  AppController get app => widget.app;

  Widget _info(Song? song, {double cover = 56}) {
    final theme = Theme.of(context);
    final art = app.artwork;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: song == null ? null : widget.onOpen,
      child: Row(
        children: [
          Cover(
            seed: song?.title ?? '',
            size: cover,
            shape: app.settings.coverShape == CoverShape.vinyl
                ? CoverShape.rounded
                : app.settings.coverShape,
            mascot: app.settings.mascot,
            image: art == null ? null : MemoryImage(art),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  song?.title ?? 'Not playing',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  song == null
                      ? 'Choose a song'
                      : (song.artist.isEmpty ? 'Unknown artist' : song.artist),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// A button that is lit, with a dot under it, while its mode is on.
  Widget _mode(IconData icon, bool on, String tooltip, VoidCallback pressed) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        IconButton(
          tooltip: tooltip,
          onPressed: pressed,
          color: on ? colors.primary : colors.onSurfaceVariant,
          icon: Icon(icon),
        ),
        if (on)
          Positioned(
            bottom: 3,
            child: Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(
                color: colors.primary,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
  }

  Widget _transport(bool loaded) {
    final repeat = app.repeat;
    final canStart = loaded || app.collection.songs.isNotEmpty;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _mode(
          Icons.shuffle_rounded,
          app.shuffle,
          app.shuffle ? 'Shuffle on' : 'Shuffle off',
          app.toggleShuffle,
        ),
        IconButton(
          tooltip: 'Previous',
          iconSize: 30,
          onPressed: !loaded ? null : app.previous,
          icon: const Icon(Icons.skip_previous_rounded),
        ),
        const SizedBox(width: 4),
        IconButton.filled(
          tooltip: app.playing ? 'Pause' : 'Play',
          iconSize: 32,
          style: IconButton.styleFrom(fixedSize: const Size.square(54)),
          onPressed: !canStart ? null : app.playOrPause,
          icon: Icon(
            app.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'Next',
          iconSize: 30,
          onPressed: app.hasNext ? app.next : null,
          icon: const Icon(Icons.skip_next_rounded),
        ),
        _mode(
          repeat == Repeat.one
              ? Icons.repeat_one_rounded
              : Icons.repeat_rounded,
          repeat != Repeat.off,
          switch (repeat) {
            Repeat.off => 'Repeat off',
            Repeat.all => 'Repeat all',
            Repeat.one => 'Repeat this song',
          },
          app.cycleRepeat,
        ),
      ],
    );
  }

  Widget _seek(bool loaded) {
    final theme = Theme.of(context);
    final length = app.duration.value.inMilliseconds.toDouble();
    final max = length > 0 ? length : 1.0;
    final value =
        _dragging ?? app.position.value.inMilliseconds.toDouble().clamp(0, max);
    final small = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Row(
      children: [
        SizedBox(
          width: 44,
          child: Text(
            clock(Duration(milliseconds: value.round())),
            textAlign: TextAlign.right,
            style: small,
          ),
        ),
        Expanded(
          child: Slider(
            max: max,
            value: value.clamp(0, max),
            // Seek once, when the finger lifts.
            onChanged: !loaded ? null : (v) => setState(() => _dragging = v),
            onChangeEnd: (v) async {
              await app.engine.seek(Duration(milliseconds: v.round()));
              if (mounted) setState(() => _dragging = null);
            },
          ),
        ),
        SizedBox(
          width: 44,
          child: Text(clock(app.duration.value), style: small),
        ),
      ],
    );
  }

  Widget _tools(BuildContext context) {
    const compact = VisualDensity.compact;
    final settings = app.settings;
    return ValueListenableBuilder(
      valueListenable: app.volume,
      builder: (context, volume, _) => Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          IconButton(
            tooltip: settings.showLibrary ? 'Hide library' : 'Show library',
            visualDensity: compact,
            onPressed: () => settings.update(
              () => settings.showLibrary = !settings.showLibrary,
            ),
            icon: Icon(
              settings.showLibrary
                  ? Icons.view_sidebar
                  : Icons.view_sidebar_outlined,
            ),
          ),
          IconButton(
            tooltip: volume == 0 ? 'Unmute' : 'Mute',
            visualDensity: compact,
            onPressed: app.toggleMute,
            icon: Icon(
              volume == 0
                  ? Icons.volume_off
                  : volume < 50
                  ? Icons.volume_down
                  : Icons.volume_up,
            ),
          ),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 130),
              child: Slider(max: 100, value: volume, onChanged: app.setVolume),
            ),
          ),
          IconButton(
            tooltip: 'Customize',
            visualDensity: compact,
            onPressed: widget.onCustomize,
            icon: const Icon(Icons.tune),
          ),
          if (widget.onFullScreen != null)
            IconButton(
              tooltip: settings.fullScreen
                  ? 'Leave full screen (F11)'
                  : 'Full screen (F11)',
              visualDensity: compact,
              onPressed: widget.onFullScreen,
              icon: Icon(
                settings.fullScreen
                    ? Icons.fullscreen_exit
                    : Icons.fullscreen,
              ),
            ),
          IconButton(
            tooltip: 'Keyboard controls (F1)',
            visualDensity: compact,
            onPressed: () => showShortcuts(context),
            icon: const Icon(Icons.keyboard),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainer.withValues(alpha: 0.86),
      child: ListenableBuilder(
        listenable: Listenable.merge([
          app,
          app.settings,
          app.position,
          app.duration,
        ]),
        builder: (context, _) {
          final song = app.current;
          final loaded = song != null;
          return LayoutBuilder(
            builder: (context, size) {
              if (size.maxWidth >= 720) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  child: Row(
                    children: [
                      Expanded(flex: 3, child: _info(song)),
                      Expanded(
                        flex: 5,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 620),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [_transport(loaded), _seek(loaded)],
                            ),
                          ),
                        ),
                      ),
                      Expanded(flex: 3, child: _tools(context)),
                    ],
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.showInfo && loaded)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: _info(song, cover: 44),
                      ),
                    _seek(loaded),
                    _transport(loaded),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
