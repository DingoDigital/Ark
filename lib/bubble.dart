import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show ChangeSource, Embed, QuillController;

import 'ark.dart';
import 'finder.dart' show editRef;
import 'flight.dart';
import 'go.dart';
import 'inside.dart';
import 'jw/place.dart' show isOwnPlace;
import 'look.dart';
import 'motion.dart';
import 'options.dart';
import 'parts.dart';
import 'reader/quote.dart';
import 'rich.dart';
import 'study.dart';
import 'twin.dart';
import 'writing.dart' show Sheet, openJot;

/// Says to the references in what's written which sheet they're on, so that they
/// can be changed there.
class Refers extends InheritedWidget {
  const Refers({super.key, required this.sheet, required super.child});
  final Sheet sheet;
  static Sheet? of(BuildContext context) => context.getInheritedWidgetOfExactType<Refers>()?.sheet;

  /// How [to] can be changed from a chip or while reading: the [nth] time it's
  /// written there, or stands there as a bubble. Null if it's only in the title.
  static VoidCallback? edit(BuildContext context, Ark ark, Object to, {String? word, int nth = 0}) {
    final sheet = of(context);
    if (sheet == null) return null;
    (int, int)? find() {
      final c = sheet.control, text = c.document.toPlainText();
      var from = 0, left = nth;
      for (final l in text.split('\n')) {
        for (final r in ark.refs(l)) {
          if ((word == null ? r.to == to : l.substring(r.start, r.end) == word) && left-- == 0) return (from + r.start, r.end - r.start);
        }
        from += l.length + 1;
      }
      if (word != null) return null;
      for (var i = text.indexOf(Embed.kObjectReplacementCharacter); i >= 0; i = text.indexOf(Embed.kObjectReplacementCharacter, i + 1)) {
        if (switch (partAt(c, i)) { Bubble(to: final t) || Placed(part: Bubble(to: final t)) => t == to, _ => false }) return (i, 1);
      }
      return null;
    }

    return find() == null ? null : () {
      if (find() case final at?) editRef(context, sheet, at.$1, at.$2, to).ignore();
    };
  }

  /// Where the [nth] bubble among the words stands.
  static int bubble(Sheet sheet, int nth) {
    var at = 0, left = nth;
    for (final o in sheet.control.document.toDelta().toList()) {
      if (o.data is Map && (o.data! as Map).containsKey('bubble') && left-- == 0) return at;
      at += o.length ?? 0;
    }
    return 0;
  }
  @override
  bool updateShouldNotify(Refers old) => old.sheet != sheet;
}

/// A scripture or a place in a publication that stands on its own among the
/// words. A tap opens the floating box.
class BubbleView extends StatelessWidget {
  const BubbleView(this.b, {super.key, required this.size, this.lifted = false, this.at});

  /// Where it stands in what's written.
  final int Function()? at;
  final Bubble b;
  final double size;
  final bool lifted;

  List<Object?> options(BuildContext context) {
    final go = Go.maybeOf(context), sheet = Refers.of(context), at = this.at;
    return go == null ? const [] : citeOptions(context, go.ark, b.to, edit: sheet == null || at == null ? null : () => editRef(context, sheet, at(), 1, b.to));
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), go = Go.maybeOf(context), pub = b.to is PubCite, tall = size * 1.9;
    final name = switch (b.to) { final PubCite c when isOwnPlace(c.publication) => c.shown, _ => b.name };
    return Lands(b, child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      child: Semantics(
        button: true,
        child: Held(
          // While it's written, holding picks it up.
          hold: Refers.of(context)?.reading.value ?? true,
          title: () => name,
          all: () => options(context),
          child: Material(
          color: pub ? Color.alphaBlend(look.accent.withValues(alpha: .07), look.card) : look.some,
          elevation: lifted ? 10 : 0,
          shadowColor: Colors.black.withValues(alpha: .4),
          shape: StadiumBorder(side: BorderSide(color: lifted ? look.accent : look.much, width: lifted ? 2 : 1.2)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: go == null ? null : () => go.open(b.to),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: tall),
              child: Padding(
                padding: EdgeInsets.fromLTRB(size * .6, 2, size * .8, 2),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(pub ? Icons.auto_stories_rounded : Icons.menu_book_rounded, size: size * .95, color: look.accent),
                  SizedBox(width: size * .4),
                  Flexible(child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: round, fontSize: size * .88, height: 1.2, fontWeight: FontWeight.w800, color: look.ink))),
                ]),
              ),
            ),
          ),
        ),
        ),
      ),
    ));
  }
}

/// Its title, or failing that its first words.
String noteName(Note n) => n.title.isNotEmpty ? n.title : n.text.trim().isEmpty ? n.place : glance(n.text.trim().split('\n').first);

/// A sticky note that's pinned to a place in a study: a small slip in the
/// note's own colour. A tap brings the note up.
class PinView extends StatelessWidget {
  const PinView(this.pin, {super.key, required this.size, this.writing = false});
  final Pin pin;
  final double size;

  /// Then the pin of a deleted note stays to be seen, so it can be taken out.
  final bool writing;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), go = Go.maybeOf(context);
    if (go == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: go.ark,
      builder: (context, _) {
        final ark = go.ark, p = ark.study.page(pin.id), n = p == null ? ark.study.notes.where((n) => n.id == pin.id).firstOrNull : null;
        if (n != null) return _note(context, look, ark, n);
        final was = ark.records['note/${pin.id}'], kind = was == null ? 'page' : 'note', gone = (was ?? ark.records['page/${pin.id}'])?.gone ?? false, what = was == null ? 'sticky note' : 'note';
        if (p == null && !writing) return const SizedBox.shrink();
        final name = p?.name ?? (gone ? 'A deleted $what. Tap to bring it back' : 'This $what isn\'t on this device yet'), side = size * 1.45, c = p?.colour ?? 0;
        return Tooltip(
          message: name,
          // Holding it picks it up.
          triggerMode: TooltipTriggerMode.manual,
          excludeFromSemantics: true,
          child: Semantics(
            button: true,
            label: p == null ? name : 'Sticky note: $name',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: p != null ? () => go.sticky(p) : gone ? () => ark.restore(kind, pin.id) : () => say(context, '$name.'),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  child: Opacity(
                    opacity: p == null ? .45 : 1,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(color: c == 0 ? look.much : look.dot(c), shape: Look.bend(side * .32)),
                      child: SizedBox.square(dimension: side, child: Icon(p == null ? Icons.push_pin_outlined : Icons.push_pin_rounded, size: side * .64, color: look.dark && c > 0 ? Colors.black87 : look.ink.withValues(alpha: .85))),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// An ordinary note says its name, on its own colour.
  Widget _note(BuildContext context, Look look, Ark ark, Note n) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
        child: Semantics(
          button: true,
          label: 'Note: ${noteName(n)}',
          excludeSemantics: true,
          child: Material(
            color: Color.alphaBlend(look.paper(n.colour), look.card),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(size * .55), side: BorderSide(color: n.colour == 0 ? look.much : look.dot(n.colour).withValues(alpha: .55), width: 1.2)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => openJot(context, ark, note: n),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: size * 1.9),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(size * .5, 2, size * .7, 2),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.edit_note_rounded, size: size * 1.1, color: look.accent),
                    SizedBox(width: size * .35),
                    Flexible(child: Text(noteName(n), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: round, fontSize: size * .88, height: 1.2, fontWeight: FontWeight.w800, color: look.ink))),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Something in a study that's being dragged: where it stands now.
typedef Moving = ({QuillController from, int Function() at});

/// Lets a bubble or any other part be picked up: with the mouse at once, with
/// a finger by holding it a moment.
class Movable extends StatelessWidget {
  const Movable({super.key, required this.what, required this.feedback, required this.child});
  final Moving what;
  final Widget feedback, child;

  @override
  Widget build(BuildContext context) {
    // Above the finger, so that it can be seen where it goes.
    final go = Go.maybeOf(context), wide = MediaQuery.sizeOf(context).width;
    final over = Transform.translate(offset: Offset(-24, Platform.isWindows ? -14 : -62), child: Material(type: MaterialType.transparency, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: wide * .8), child: Opacity(opacity: .94, child: go == null ? feedback : IgnorePointer(child: Theme(data: Theme.of(context), child: feedback))))));
    final faint = Opacity(opacity: .3, child: child);
    return Platform.isWindows
        ? Draggable<Moving>(data: what, dragAnchorStrategy: pointerDragAnchorStrategy, feedback: over, childWhenDragging: faint, rootOverlay: true, child: MouseRegion(cursor: SystemMouseCursors.grab, child: child))
        : LongPressDraggable<Moving>(data: what, delay: const Duration(milliseconds: 260), dragAnchorStrategy: pointerDragAnchorStrategy, feedback: over, childWhenDragging: faint, rootOverlay: true, child: child);
  }
}

/// The button of a bar that puts something in a study: with a study open beside
/// it, it can be dragged to its place there too.
class Carried extends StatelessWidget {
  const Carried({super.key, required this.what, required this.onDone, required this.child});
  final Bubble? what;
  final VoidCallback onDone;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final w = what;
    if (w == null || !writesNear(context)) return child;
    final go = Go.maybeOf(context);
    return Draggable<Small>(
      data: w,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      rootOverlay: true,
      onDragCompleted: onDone,
      feedback: Transform.translate(offset: Offset(-24, Platform.isWindows ? -14 : -62), child: Material(type: MaterialType.transparency, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 300), child: go == null ? BubbleView(w, size: 17, lifted: true) : Go.pass(context, BubbleView(w, size: 17, lifted: true))))),
      child: child,
    );
  }
}

/// Takes the part at [from] and puts it at [to], both as they are now. One
/// step for Undo.
void movePart(QuillController c, int from, int to) {
  final part = partAt(c, from);
  if (part == null || to == from || to == from + 1) return;
  final text = c.document.toPlainText();
  if (part is Small) {
    c.document.delete(from, 1);
    final at = _among(c, to > from ? to - 1 : to);
    c.document.insert(at, blockOf(part));
    c.updateSelection(TextSelection.collapsed(offset: at + 1), ChangeSource.local);
    return;
  }
  // It takes its line along, and goes between two others.
  final line = from + 1 < text.length && text[from + 1] == '\n' && from + 2 < text.length ? 2 : 1;
  var at = to == 0 ? 0 : text.lastIndexOf('\n', to - 1) + 1;
  // Past the middle of a line means under it.
  final end = text.indexOf('\n', to);
  if (end > at && to - at > (end - at) / 2) at = end + 1;
  if (at >= from && at <= from + line) return;
  c.document.delete(from, line);
  if (at >= text.length) {
    final last = c.document.length - 1;
    c.document.insert(last, '\n');
    c.document.insert(last + 1, blockOf(part));
    c.updateSelection(TextSelection.collapsed(offset: last + 2), ChangeSource.local);
    return;
  }
  if (at > from) at -= line;
  c.document.insert(at, blockOf(part));
  c.document.insert(at + 1, '\n');
  c.updateSelection(TextSelection.collapsed(offset: at + 1), ChangeSource.local);
}

/// A place among words by [at]: beside a picture or a recording, which has its
/// line to itself, that's a new line.
int _among(QuillController c, int at) {
  final text = c.document.toPlainText(), from = at == 0 ? 0 : text.lastIndexOf('\n', at - 1) + 1, end = text.indexOf('\n', at);
  for (var i = from; i < (end < 0 ? text.length : end); i++) {
    if (text[i] != Embed.kObjectReplacementCharacter || partAt(c, i) is Small) continue;
    final to = at > i ? i + 1 : i;
    c.document.insert(to, '\n');
    return at > i ? to + 1 : to;
  }
  return at;
}

Part? partAt(QuillController c, int at) {
  var i = 0;
  for (final o in c.document.toDelta().toList()) {
    final n = o.length ?? 0;
    if (at < i + n) return o.data is String ? null : Part.from(o.data);
    i += n;
  }
  return null;
}

/// The reference in [text] that a cursor at [at] is on.
TextSelection? refAt(Ark ark, String text, int at) => refOn(ark, text, at)?.at;

/// The same, and what it refers to.
({TextSelection at, Object to})? refOn(Ark ark, String text, int at) {
  final from = at == 0 ? 0 : text.lastIndexOf('\n', at - 1) + 1, end = text.indexOf('\n', at);
  for (final r in ark.refs(text.substring(from, end < 0 ? text.length : end))) {
    if (from + r.start < at && at < from + r.end) return (at: TextSelection(baseOffset: from + r.start, extentOffset: from + r.end), to: r.to);
  }
  return null;
}

/// A reference without what it said, which is never kept.
Object plain(Object to) => to is PubCite && to.words.isNotEmpty ? to.named(to.name) : to;

/// Puts bubbles or a pin where the cursor is, with a space between.
void insertBubbles(QuillController c, List<Small> all) {
  var at = c.selection.isValid ? c.selection.end.clamp(0, c.document.length - 1) : c.document.length - 1;
  at = _among(c, at);
  for (final b in all) {
    c.document.insert(at, blockOf(b));
    at++;
    // One space, not two, and none after a pin at the end of a line.
    if (b is Pin && c.document.toPlainText()[at].trim().isEmpty) continue;
    c.document.insert(at++, ' ');
  }
  c.updateSelection(TextSelection.collapsed(offset: at), ChangeSource.local);
}

/// Which study something goes in: one of them, or '' for a new one.
Future<String?> pickScroll(BuildContext context, Ark ark) => pop<String>(context: context, builder: (_) => _Scrolls(ark));

/// Which sticky note is pinned here, in the same way.
Future<String?> pickSticky(BuildContext context, Ark ark) => pop<String>(context: context, builder: (_) => _Scrolls(ark, sticky: true));
Future<String?> pickNote(BuildContext context, Ark ark) => pop<String>(context: context, builder: (_) => _Scrolls(ark, note: true));

class _Scrolls extends StatefulWidget {
  const _Scrolls(this.ark, {this.sticky = false, this.note = false});
  final Ark ark;
  final bool sticky, note;
  @override
  State<_Scrolls> createState() => _ScrollsState();
}

class _ScrollsState extends State<_Scrolls> {
  final _words = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  /// The newest first; what's asked for as the main search finds it.
  List<({String id, String name, String from, int colour})> get _all {
    final study = widget.ark.study;
    bool fits(Object x) => widget.note ? x is Note : x is Leaf && x.sticky == widget.sticky;
    final all = _q.isEmpty
        ? (widget.note ? ([...study.notes]..sort((a, b) => b.changed.compareTo(a.changed))) : study.pages.where(fits).toList())
        : [for (final h in study.find(_q, most: 40, where: fits)) h.item];
    return [for (final x in all.take(40)) if (x is Note) (id: x.id, name: noteName(x), from: x.place, colour: x.colour) else if (x is Leaf) (id: x.id, name: x.name, from: '', colour: x.sticky ? x.colour : 0)];
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), sticky = widget.sticky, note = widget.note, what = note ? 'note' : sticky ? 'sticky note' : 'study', all = _all;
    return AlertDialog(
      title: Text(note ? 'Put a note here' : sticky ? 'Pin a sticky note here' : 'Put it in a study'),
      contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      content: SizedBox(
        width: 400,
        height: 360,
        child: Column(children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: SearchPill(inset: true, controller: _words, hint: 'Find a $what', onChanged: (v) => setState(() => _q = v.trim().toLowerCase()))),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(children: [
              Line(icon: Icons.add_rounded, title: 'A new $what', onTap: () => Navigator.pop(context, '')),
              for (final p in all) Line(icon: note ? Icons.edit_note_rounded : sticky ? Icons.push_pin_rounded : Icons.history_edu_rounded, title: p.name, under: p.from.isEmpty ? null : p.from, end: p.colour > 0 ? Container(width: 16, height: 16, decoration: BoxDecoration(color: look.dot(p.colour), shape: BoxShape.circle)) : null, onTap: () => Navigator.pop(context, p.id)),
              if (all.isEmpty && _q.isNotEmpty) Padding(padding: const EdgeInsets.all(18), child: Text('No $what has that in it.', style: TextStyle(color: look.quiet))),
            ]),
          ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
    );
  }
}

/// Scrolls that are open to write in, and how to add to one.
final openScrolls = <String, void Function(Part)>{};

/// Asks for a study and puts [part] at its end.
Future<void> putInScroll(BuildContext context, Ark ark, Part part) async {
  // The one that's open beside it, without asking.
  if (putBeside(context, part)) return HapticFeedback.selectionClick().ignore();
  final go = Go.of(context), to = await pickScroll(context, ark);
  if (to == null) return;
  final id = to.isEmpty ? Ark.newId() : to;
  if (openScrolls[id] case final add?) {
    add(part);
  } else {
    final had = ark.study.page(id)?.rich ?? Rich([]);
    final last = had.lines.isEmpty || had.lines.last.part != null || had.lines.last.pieces.any((p) => p.part == null && p.text.trim().isNotEmpty) || part is! Small;
    final now = Rich([
      if (last) ...had.lines else ...had.lines.take(had.lines.length - 1),
      if (part is Small) RichLine([if (!last) ...had.lines.last.pieces, Piece(part.words, const {}, part: part), const Piece(' ', {})], const {}) else RichLine([], const {}, part: part),
    ]);
    await ark.savePage(id, title: to.isEmpty ? '' : null, text: now.text, rich: now.kept, section: to.isEmpty ? '' : null);
  }
  final name = ark.study.page(id)?.name ?? '';
  HapticFeedback.selectionClick().ignore();
  if (context.mounted) say(context, to.isEmpty ? 'It\'s in a new study.' : 'It\'s in $name.', action: 'Open', onAction: () async => go.page(ark.study.page(id), id: id));
}

