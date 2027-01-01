import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'look.dart';
import 'motion.dart';

/// What the keyboard does, wherever you are in Ark. Heard only after the page
/// itself had its turn, so writing keeps its own keys.
enum Press {
  search('Search', 'Ctrl+F'),
  note('New note', 'Ctrl+N'),
  scroll('New study', 'Ctrl+Shift+N'),
  quick('Quick note, from any program', 'Ctrl+Alt+A'),
  back('Back', 'Esc, or Alt+Left, or the mouse\'s back button'),
  tab('Home, Bible, Library, Notes, Audio, Browse, Settings', 'Alt+1 to Alt+7'),
  settings('Settings', 'Ctrl+,'),
  larger('Everything larger', 'Ctrl++'),
  smaller('Everything smaller', 'Ctrl+-'),
  plain('Usual size', 'Ctrl+0'),
  sync('Sync now', 'F5'),
  help('This list', 'F1');

  const Press(this.does, this.keys);
  final String does, keys;
}

const _digits = [LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2, LogicalKeyboardKey.digit3, LogicalKeyboardKey.digit4, LogicalKeyboardKey.digit5, LogicalKeyboardKey.digit6, LogicalKeyboardKey.digit7];

/// Which [Press] this is, and for [Press.tab] the tab.
(Press, int)? pressed(KeyEvent e) {
  if (e is! KeyDownEvent) return null;
  final k = e.logicalKey, h = HardwareKeyboard.instance, ctrl = h.isControlPressed || Platform.isMacOS && h.isMetaPressed, alt = h.isAltPressed, shift = h.isShiftPressed;
  // AltGr writes letters on many keyboards: Windows calls it Ctrl+Alt.
  if (ctrl && alt) return null;
  final Press? p;
  if (alt) {
    if (_digits.indexOf(k) case final i when i >= 0) return (Press.tab, i);
    p = k == LogicalKeyboardKey.arrowLeft ? Press.back : null;
  } else if (ctrl) {
    p = switch (k) {
      LogicalKeyboardKey.keyF || LogicalKeyboardKey.keyK when !shift => Press.search,
      LogicalKeyboardKey.keyN => shift ? Press.scroll : Press.note,
      LogicalKeyboardKey.comma => Press.settings,
      LogicalKeyboardKey.equal || LogicalKeyboardKey.add || LogicalKeyboardKey.numpadAdd => Press.larger,
      LogicalKeyboardKey.minus || LogicalKeyboardKey.numpadSubtract => Press.smaller,
      LogicalKeyboardKey.digit0 || LogicalKeyboardKey.numpad0 => Press.plain,
      _ => null,
    };
  } else {
    p = switch (k) { LogicalKeyboardKey.escape || LogicalKeyboardKey.goBack || LogicalKeyboardKey.browserBack => Press.back, LogicalKeyboardKey.f5 => Press.sync, LogicalKeyboardKey.f1 => Press.help, _ => null };
  }
  return p == null ? null : (p, 0);
}

Future<void> showKeys(BuildContext context) => pop<void>(
      context: context,
      builder: (context) {
        final look = Look.of(context);
        Widget line(String does, String keys) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(does, style: TextStyle(fontSize: 15, height: 1.35, color: look.ink))),
                const SizedBox(width: 16),
                Expanded(child: Text(keys, style: TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w700, color: look.ink))),
              ]),
            );
        return AlertDialog(
          scrollable: true,
          title: const Text('Keys'),
          content: SizedBox(
            width: 460,
            child: Column(children: [
              for (final p in Press.values) line(p.does, p.keys),
              const Divider(height: 22),
              for (final (does, keys) in const [('Bold, italic, underlined', 'Ctrl+B, I, U'), ('Headings', 'Ctrl+1 to Ctrl+6'), ('Undo, redo', 'Ctrl+Z, Ctrl+Y'), ('Find in what you write', 'Ctrl+F'), ('Link a scripture or publication', 'Ctrl+K')]) line(does, keys),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
        );
      },
    );
