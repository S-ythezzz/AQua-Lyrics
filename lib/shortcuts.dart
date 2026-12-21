import 'package:material_ui/material_ui.dart';

const _keys = [
  ('Space or K', 'Play or pause'),
  ('← →', 'Back or forward 5 seconds'),
  ('Ctrl + ← →', 'Previous or next song'),
  ('↑ ↓', 'Volume'),
  ('M', 'Mute'),
  ('S', 'Shuffle on or off'),
  ('R', 'Repeat: off, all, this song'),
  ('Ctrl + O', 'Add songs'),
  ('Ctrl + F', 'Search the library'),
  ('Esc', 'Leave the search box'),
  ('Ctrl + A, Delete, Esc', 'While selecting: all, remove, stop'),
  ('Media keys', 'Play, previous and next, while this window is active'),
  ('F11', 'Full screen on or off'),
  ('F1', 'This list'),
];

/// Whether the keyboard is busy writing text.
bool isTyping() =>
    FocusManager.instance.primaryFocus?.context
        ?.findAncestorStateOfType<EditableTextState>() !=
    null;

Future<void> showShortcuts(BuildContext context) => showDialog(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Keyboard controls'),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Table(
          columnWidths: const {0: IntrinsicColumnWidth()},
          children: [
            for (final (key, does) in _keys)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 4, 20, 4),
                    child: Text(
                      key,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(does),
                  ),
                ],
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  ),
);
