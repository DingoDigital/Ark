import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show ChangeSource, Embed, QuillController;

import 'ark.dart';
import 'go.dart';
import 'inside.dart';
import 'look.dart';
import 'parts.dart';
import 'reader/quote.dart';
import 'rich.dart';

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
    );
  }
}

/// Something in a scroll that's being dragged: where it stands now.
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
  if (part is Bubble) {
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
    if (text[i] != Embed.kObjectReplacementCharacter || partAt(c, i) is Bubble) continue;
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

/// Puts bubbles where the cursor is, with a space between.
void insertBubbles(QuillController c, List<Bubble> all) {
  var at = c.selection.isValid ? c.selection.end.clamp(0, c.document.length - 1) : c.document.length - 1;
  at = _among(c, at);
  for (final b in all) {
    c.document.insert(at, blockOf(b));
    c.document.insert(at + 1, ' ');
    at += 2;
  }
  c.updateSelection(TextSelection.collapsed(offset: at), ChangeSource.local);
}

/// Asks what the bubble is of. What's typed shows as it will look.
Future<List<Bubble>?> askBubbles(BuildContext context, Ark ark) => showDialog<List<Bubble>>(context: context, builder: (_) => Go.pass(context, _Ask(ark)));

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
          TextField(controller: _words, autofocus: true, onChanged: (_) => setState(() {}), onSubmitted: (_) => done(), decoration: InputDecoration(hintText: 'Romans 12:1-3', border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)))),
          const SizedBox(height: 12),
          if (all.isEmpty) Text('A verse, several, or a publication, such as w18.06 7 ¶16, lff lesson 5 or Song 138.', style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)) else Wrap(children: [for (final b in all) BubbleView(b, size: 16)]),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), FilledButton(onPressed: all.isEmpty ? null : done, child: const Text('Put it in'))],
    );
  }
}

/// Which scroll something goes in: one of them, or '' for a new one.
Future<String?> pickScroll(BuildContext context, Ark ark) => showDialog<String>(context: context, builder: (_) => _Scrolls(ark));

class _Scrolls extends StatefulWidget {
  const _Scrolls(this.ark);
  final Ark ark;
  @override
  State<_Scrolls> createState() => _ScrollsState();
}

class _ScrollsState extends State<_Scrolls> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), all = widget.ark.study.pages.where((p) => !p.sticky && p.name.toLowerCase().contains(_q)).take(40).toList();
    return AlertDialog(
      title: const Text('Put it in a scroll'),
      contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      content: SizedBox(
        width: 400,
        height: 360,
        child: Column(children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: SearchPill(hint: 'Find a scroll', onChanged: (v) => setState(() => _q = v.trim().toLowerCase()))),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(children: [
              Line(icon: Icons.add_rounded, title: 'A new scroll', onTap: () => Navigator.pop(context, '')),
              for (final p in all) Line(icon: Icons.history_edu_rounded, title: p.name, onTap: () => Navigator.pop(context, p.id)),
              if (all.isEmpty && _q.isNotEmpty) Padding(padding: const EdgeInsets.all(18), child: Text('No scroll is called that.', style: TextStyle(color: look.quiet))),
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

/// Asks for a scroll and puts [part] at its end.
Future<void> putInScroll(BuildContext context, Ark ark, Part part) async {
  final go = Go.of(context), to = await pickScroll(context, ark);
  if (to == null) return;
  final id = to.isEmpty ? Ark.newId() : to;
  if (openScrolls[id] case final add?) {
    add(part);
  } else {
    final had = ark.study.page(id)?.rich ?? Rich([]);
    final last = had.lines.isEmpty || had.lines.last.part != null || had.lines.last.pieces.any((p) => p.part == null && p.text.trim().isNotEmpty) || part is! Bubble;
    final now = Rich([
      if (last) ...had.lines else ...had.lines.take(had.lines.length - 1),
      if (part is Bubble) RichLine([if (!last) ...had.lines.last.pieces, Piece(part.name, const {}, part: part), const Piece(' ', {})], const {}) else RichLine([], const {}, part: part),
    ]);
    await ark.savePage(id, title: to.isEmpty ? '' : null, text: now.text, rich: now.kept, section: to.isEmpty ? '' : null);
  }
  final name = ark.study.page(id)?.name ?? '';
  HapticFeedback.selectionClick().ignore();
  if (context.mounted) say(context, to.isEmpty ? 'It\'s in a new scroll.' : 'It\'s in $name.', action: 'Open', onAction: () async => go.page(ark.study.page(id), id: id));
}

