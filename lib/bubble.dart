import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show ChangeSource, Embed, QuillController;

import 'ark.dart';
import 'go.dart';
import 'inside.dart';
import 'look.dart';
import 'motion.dart';
import 'options.dart';
import 'parts.dart';
import 'reader/quote.dart';
import 'rich.dart';
import 'study.dart';
import 'writing.dart' show openJot;

/// A scripture or a place in a publication that stands on its own among the
/// words. A tap opens the floating box.
class BubbleView extends StatelessWidget {
  const BubbleView(this.b, {super.key, required this.size, this.lifted = false});
  final Bubble b;
  final double size;
  final bool lifted;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), go = Go.maybeOf(context), pub = b.to is PubCite, tall = size * 1.9;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      child: Semantics(
        button: true,
        child: Held(
          hold: false,
          title: () => b.name,
          all: () => go == null ? const [] : citeOptions(context, go.ark, b.to),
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
                  Flexible(child: Text(b.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: round, fontSize: size * .88, height: 1.2, fontWeight: FontWeight.w800, color: look.ink))),
                ]),
              ),
            ),
          ),
        ),
        ),
      ),
    );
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

/// Makes bubbles of the scriptures and publications that are chosen, or that
/// the cursor is on. False if there are none.
bool makeBubbles(QuillController c, Ark ark) {
  final s = c.selection, text = c.document.toPlainText();
  if (!s.isValid) return false;
  final from = text.lastIndexOf('\n', s.start == 0 ? 0 : s.start - 1) + 1, end = text.indexOf('\n', s.end), to = end < 0 ? text.length : end;
  final start = from > s.start ? 0 : from;
  final on = [for (final r in ark.refs(text.substring(start, to))) if (start + r.start <= s.end && start + r.end >= s.start) r];
  if (on.isEmpty) return false;
  for (final r in on.reversed) {
    c.document.delete(start + r.start, r.end - r.start);
    c.document.insert(start + r.start, blockOf(Bubble(plain(r.to))));
  }
  c.updateSelection(TextSelection.collapsed(offset: start + on.first.start + 1), ChangeSource.local);
  return true;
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

/// Asks what the bubble is of. What's typed shows as it will look.
Future<List<Bubble>?> askBubbles(BuildContext context, Ark ark) => pop<List<Bubble>>(context: context, builder: (_) => Go.pass(context, _Ask(ark)));

class _Ask extends StatefulWidget {
  const _Ask(this.ark);
  final Ark ark;
  @override
  State<_Ask> createState() => _AskState();
}

class _AskState extends State<_Ask> {
  final _words = TextEditingController();
  List<Bubble> get _all => [for (final r in widget.ark.refs(_words.text)) Bubble(plain(r.to))];

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), all = _all;
    void done() => all.isEmpty ? null : Navigator.pop(context, all);
    return AlertDialog(
      scrollable: true,
      title: const Text('Bubble'),
      content: SizedBox(
        width: 400,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(contextMenuBuilder: wordMenu, controller: _words, autofocus: true, onChanged: (_) => setState(() {}), onSubmitted: (_) => done(), decoration: InputDecoration(hintText: 'Romans 12:1-3', border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)))),
          const SizedBox(height: 12),
          if (all.isEmpty) Text('A verse, several, or a publication, such as w18.06 7 ¶16, lff lesson 5 or Song 138.', style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)) else Wrap(children: [for (final b in all) BubbleView(b, size: 16)]),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), FilledButton(onPressed: all.isEmpty ? null : done, child: const Text('Put it in'))],
    );
  }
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

