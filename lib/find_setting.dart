import 'dart:io';

import 'package:flutter/material.dart';

import 'look.dart';
import 'motion.dart';
import 'parts.dart';

/// The pages of Settings, as they're listed.
enum Room {
  jw(Icons.sync_rounded, 1, 'JW Library', 'Bring in backups, restore'),
  devices(Icons.devices_rounded, 4, 'Devices', 'Keep them in step, add another'),
  safety(Icons.shield_outlined, 5, 'Safety', 'Undo, backups, lock, recovery key'),
  look(Icons.palette_outlined, 0, 'Appearance', 'Dark mode, colours, size'),
  reading(Icons.menu_book_rounded, 3, 'Reading', 'Letters, Bible, verse boxes'),
  notes(Icons.edit_note_rounded, 2, 'Notes and writing', 'Colours, buttons, spelling'),
  downloads(Icons.download_rounded, 5, 'Downloads', 'Bibles and publications'),
  updates(Icons.system_update_rounded, 1, 'Updates', ''),
  about(Icons.info_outline_rounded, 2, 'About', 'Licences and sources');

  const Room(this.icon, this.tone, this.title, this.under);
  final IconData icon;
  final int tone;
  final String title, under;
}

/// A setting as it's written on its page, and other words someone may look for.
/// `test/settings_test.dart` checks that each one is really there.
typedef Setting = ({Room room, String title, String also});

final List<Setting> settings = [
  for (final (room, title, also) in [
    (Room.jw, 'Bring in a backup', 'import jwlibrary restore file notes from'),
    if (Platform.isWindows) (Room.jw, 'JW Library on this PC', 'folder automatic watch'),
    (Room.devices, 'Keep them in step', 'sync synchronise cloud mailbox phone computer'),
    (Room.devices, 'Add a device', 'phone tablet computer qr code scan join pair'),
    (Room.devices, 'This device\'s name', 'rename call'),
    (Room.devices, 'Main device', 'primary bookmarks'),
    (Room.safety, 'Is everything safe?', 'check health backup sync devices last ok status'),
    (Room.safety, 'Are highlights in place?', 'check wrong words off shifted position marks'),
    (Room.safety, 'What was done lately', 'undo history deleted earlier versions restore bring back'),
    (Room.safety, 'Go back to a day', 'undo history restore time earlier'),
    (Room.safety, 'A backup every day', 'automatic copy daily'),
    if (Platform.isWindows) (Room.safety, 'Also in a folder of yours', 'usb cloud drive copy backup'),
    (Room.safety, 'Save a backup somewhere', 'export copy file'),
    (Room.safety, 'Take everything out', 'export html web pages zip files folder leave download'),
    (Room.safety, 'Lock Ark', 'password pin fingerprint face security private'),
    (Room.safety, 'Recovery key', 'password code lost security'),
    (Room.reading, 'Daily reading', 'plan schedule bible every day calendar pace remind reminder notification midweek meeting workbook'),
    (Room.look, 'Light or dark', 'theme night mode black sunset automatic'),
    (Room.look, 'Evening light', 'blue light filter dark warm red night shift eyes sunset'),
    (Room.look, 'Size of the app', 'zoom scale bigger smaller larger font text'),
    (Room.look, 'Colour', 'theme tint accent purple blue green'),
    (Room.look, 'Style', 'theme dark lilac plum dusk paper night corners'),
    (Room.look, 'Movement', 'animation motion still battery'),
    if (Platform.isAndroid) (Room.look, 'Smoothness', '120 hz refresh rate battery screen fast'),
    if (Platform.isIOS) (Room.look, 'Measure the smoothness', '120 hz refresh rate screen fast'),
    (Room.reading, 'Size of the text', 'font letters bigger smaller larger zoom'),
    (Room.reading, 'When a book is opened', 'bible chapters full screen page layout view grid'),
    (Room.reading, 'Books by their full names', 'bible list names short'),
    (Room.reading, 'Colours on the books', 'bible highlight strip indicator marks'),
    (Room.reading, 'Colours on the chapters', 'bible highlight strip indicator marks'),
    (Room.reading, 'Space between lines', 'spacing height'),
    (Room.reading, 'Letters', 'font typeface gentium noto nunito'),
    (Room.reading, 'Keep the screen on', 'awake sleep timeout stay dim display off'),
    (Room.reading, 'Read the Bible in', 'language translation version'),
    (Room.reading, 'Size of the box', 'verse popup window scale scripture publication'),
    (Room.reading, 'Bible in the box', 'language translation popup verse second'),
    (Room.notes, 'Colour of a new note', 'default highlight background'),
    (Room.notes, 'Colour of a new sticky note', 'default background yellow'),
    (Room.notes, 'Order of the buttons', 'formatting toolbar ribbon bold list move arrange'),
    (Room.notes, 'Formatting buttons', 'toolbar ribbon above below top bottom'),
    (Room.notes, 'Letters of notes', 'font typeface'),
    (Room.notes, 'Size of notes', 'font bigger smaller larger text'),
    (Room.notes, 'Notes on a verse', 'beside under margin study pane'),
    (Room.notes, 'Width of a study', 'narrow full page margin'),
    (Room.notes, 'References under a note', 'bubbles chips scriptures list links'),
    if (Platform.isWindows) (Room.notes, 'Quick note from anywhere', 'hotkey shortcut ctrl alt inbox capture thought'),
    (Room.notes, 'Check spelling', 'spell correct red line typing'),
    (Room.notes, 'Check grammar', 'correct blue line typing'),
    (Room.notes, 'My dictionary', 'words spelling personal'),
    (Room.downloads, 'Bibles', 'language offline remove delete get'),
    (Room.downloads, 'My files', 'pdf epub jwpub word own add'),
    (Room.downloads, 'Room for it', 'storage space cache limit mb clear publications'),
    (Room.updates, 'Newer versions', 'update upgrade look new release'),
    (Room.about, 'Licences', 'open source fonts'),
  ])
    (room: room, title: title, also: also),
];

Iterable<String> _words(String t) => t.toLowerCase().split(RegExp('[^\\p{L}\\p{N}]+', unicode: true)).where((w) => w.isNotEmpty);

/// The settings that have all of what was typed, those with it in their name first.
List<Setting> findSettings(String typed) {
  final asked = _words(typed).toList();
  if (asked.isEmpty) return const [];
  bool has(Iterable<String> all, String w) => all.any((x) => x.startsWith(w));
  final out = <(int, Setting)>[];
  for (final s in settings) {
    final name = _words(s.title).toList(), more = [..._words(s.also), ..._words(s.room.title)];
    if (!asked.every((w) => has(name, w) || has(more, w))) continue;
    out.add((asked.where((w) => !has(name, w)).length, s));
  }
  final order = {for (final (i, s) in settings.indexed) s: i};
  out.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : order[a.$2]!.compareTo(order[b.$2]!));
  return [for (final (_, s) in out) s];
}

/// What was found: its name with the typed letters standing out, and the page
/// it's on.
class FoundSettings extends StatelessWidget {
  const FoundSettings({super.key, required this.typed, required this.onOpen, this.margin = EdgeInsets.zero});
  final String typed;
  final ValueChanged<Setting> onOpen;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), all = findSettings(typed), asked = _words(typed).toList();
    if (all.isEmpty) return Padding(padding: const EdgeInsets.fromLTRB(32, 28, 32, 0), child: Text('No setting for "${typed.trim()}". Try another word, such as dark, size or backup.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet)));
    TextSpan name(String t) {
      final out = <TextSpan>[];
      for (final m in RegExp('[\\p{L}\\p{N}]+|[^\\p{L}\\p{N}]+', unicode: true).allMatches(t)) {
        final w = m[0]!, hit = asked.where(w.toLowerCase().startsWith).fold(0, (n, a) => a.length > n ? a.length : n);
        if (hit > 0) out.add(TextSpan(text: w.substring(0, hit), style: TextStyle(color: look.accent, fontWeight: FontWeight.w800)));
        out.add(TextSpan(text: w.substring(hit)));
      }
      return TextSpan(style: TextStyle(fontFamily: round, fontSize: 16, fontWeight: FontWeight.w600, color: look.ink), children: out);
    }

    return Group(indent: 64, margin: margin, children: [
      for (final s in all)
        InkWell(
          onTap: () => onOpen(s),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            child: Row(children: [
              Icon(s.room.icon, size: 23, color: look.quiet),
              const SizedBox(width: 23),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(name(s.title)),
                  Text(s.room.title, style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)),
                ]),
              ),
            ]),
          ),
        ),
    ]);
  }
}

/// A page of Settings that goes to [title] on it, and lights that up for a
/// moment, so the eye finds it.
class Spot extends StatefulWidget {
  const Spot({super.key, required this.title, required this.child});
  final String? title;
  final Widget child;
  @override
  State<Spot> createState() => _SpotState();
}

class _SpotState extends State<Spot> with SingleTickerProviderStateMixin {
  late final _light = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
  RenderBox? _row;

  @override
  void initState() {
    super.initState();
    if (widget.title != null) WidgetsBinding.instance.addPostFrameCallback((_) => _find());
  }

  @override
  void dispose() {
    _light.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    if (!mounted) return;
    Element? at;
    void look(Element e) {
      if (at != null) return;
      if (e.widget case final Text t when t.data == widget.title) {
        at = e;
      } else {
        e.visitChildren(look);
      }
    }

    context.visitChildElements(look);
    final found = at;
    if (found == null) return;
    // As much around the name as belongs to it, and no more than its card.
    RenderBox? row;
    found.visitAncestorElements((e) {
      if (e.widget is Panel || e.widget is Scrollable) return false;
      if (e.renderObject case final RenderBox b when b.hasSize) {
        if (b.size.height > 230) return false;
        row = b;
      }
      return true;
    });
    await Scrollable.ensureVisible(found, alignment: .3, duration: takes(context, 260), curve: Curves.easeOutCubic);
    if (!mounted || row == null) return;
    setState(() => _row = row);
    await _light.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => CustomPaint(foregroundPainter: _row == null ? null : _Glow(_row!, () => mounted ? context.findRenderObject() : null, _light, Look.of(context).accent), child: widget.child);
}

class _Glow extends CustomPainter {
  _Glow(this.row, this.page, this.light, this.colour) : super(repaint: light);
  final RenderBox row;
  final RenderObject? Function() page;
  final AnimationController light;
  final Color colour;
  @override
  void paint(Canvas canvas, Size size) {
    if (!light.isAnimating || !row.attached) return;
    final t = light.value, strong = (t < .12 ? t / .12 : t < .5 ? 1 : 1 - (t - .5) / .5) * .2;
    canvas.clipRect(Offset.zero & size);
    canvas.drawRRect(RRect.fromRectAndRadius(row.localToGlobal(Offset.zero, ancestor: page()) & row.size, const Radius.circular(16)), Paint()..color = colour.withValues(alpha: strong));
  }

  @override
  bool shouldRepaint(_Glow old) => old.row != row;
}
