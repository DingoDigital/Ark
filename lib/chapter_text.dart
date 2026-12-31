import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'look.dart';
import 'picking.dart';
import 'reader/words.dart';
import 'reading.dart';
import 'study.dart';

/// A chapter as running text, one verse after the other, with its highlights
/// on the words. What's chosen is told verse by verse.
class ChapterText extends StatefulWidget {
  const ChapterText({super.key, required this.verses, required this.starts, required this.span, required this.count, required this.way, required this.scale, this.light, this.onMark, this.onLine, this.onMenu});
  final List<Passage> verses;

  /// Where each verse's own words begin in the whole text.
  final Map<int, int> starts;

  /// All of the text; [light] draws it again.
  final TextSpan Function() span;
  final Listenable? light;
  final Count count;
  final TextDirection way;
  final TextScaler scale;
  final void Function(Passage, Mark)? onMark;
  final void Function(Passage, Offset)? onLine;
  final void Function(Passage, Mark?, Offset)? onMenu;
  @override
  State<ChapterText> createState() => ChapterTextState();
}

class ChapterTextState extends State<ChapterText> with SingleTickerProviderStateMixin, Inking {
  final _chosen = SelectionListenerNotifier(), _words = GlobalKey();
  ({Offset at, Duration when, bool menu})? _down;

  RenderParagraph? get _drawn => _words.currentContext?.findRenderObject() as RenderParagraph?;
  Worded? verse(Passage p) => p.block == null || !widget.starts.containsKey(p.id) ? null : _Verse(this, p);

  @override
  void didUpdateWidget(ChapterText old) {
    super.didUpdateWidget(old);
    if (old.verses.firstOrNull?.put?.place == widget.verses.firstOrNull?.put?.place) inked(old.verses.expand((v) => v.marks), widget.verses.expand((v) => v.marks));
  }

  @override
  void dispose() {
    _chosen.dispose();
    super.dispose();
  }

  void _up(PointerUpEvent e) {
    final d = _down, p = _drawn;
    _down = null;
    if (d == null || p == null || (e.position - d.at).distance > 8 || !d.menu && e.timeStamp - d.when > const Duration(milliseconds: 400)) return;
    final here = p.globalToLocal(e.position), i = p.getPositionForOffset(here).offset;
    final on = widget.verses.where((v) => v.block != null && (widget.starts[v.id] ?? i + 1) <= i).lastOrNull ?? widget.verses.where((v) => widget.starts.containsKey(v.id)).firstOrNull;
    if (on == null) return;
    Mark? mark;
    for (final v in {on, ...widget.verses}) {
      for (final m in v.marks.reversed) {
        if (mark == null && _of(v, m) != null && p.getBoxesForSelection(TextSelection(baseOffset: _of(v, m)!.$1, extentOffset: _of(v, m)!.$2)).any((b) => b.toRect().inflate(3).contains(here))) {
          mark = m;
          if (d.menu) return widget.onMenu?.call(v, m, e.position);
          return widget.onMark?.call(v, m);
        }
      }
    }
    d.menu ? widget.onMenu?.call(on, null, e.position) : widget.onLine?.call(on, e.position);
  }

  /// The letters of a highlight, in the whole text.
  (int, int)? _of(Passage v, Mark m) {
    final at = widget.starts[v.id], b = v.block, s = at == null || b == null ? null : widget.count.span(b.text, m.start, m.end, skip: b.skip);
    return s == null ? null : (at! + s.$1, at + s.$2);
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), of = {for (final v in widget.verses) for (final m in v.marks) m: v};
    final (placed, _) = strokes(of.keys, (m) => switch (of[m] ?? widget.verses.where((v) => v.id == m.verse).firstOrNull) { null => null, final v => _of(v, m) });
    Widget text(BuildContext context) => CustomPaint(
          painter: placed.isEmpty ? null : Strokes(() => _drawn, widget.span(), placed, look, widget.scale, widget.way, move),
          child: ListenableBuilder(
            listenable: widget.light ?? kAlwaysCompleteAnimation,
            builder: (context, _) => RichText(key: _words, selectionRegistrar: SelectionContainer.maybeOf(context), selectionColor: look.accent.withValues(alpha: .3), textScaler: widget.scale, textDirection: widget.way, text: widget.span()),
          ),
        );
    return SelectionListener(
      selectionNotifier: _chosen,
      child: MouseRegion(
        cursor: SystemMouseCursors.text,
        child: Listener(
          onPointerDown: (e) => _down = e.buttons == kPrimaryButton || e.buttons == kSecondaryButton ? (at: e.position, when: e.timeStamp, menu: e.buttons == kSecondaryButton) : null,
          onPointerUp: _up,
          child: Builder(builder: text),
        ),
      ),
    );
  }
}

/// One verse of it.
class _Verse implements Worded {
  _Verse(this.all, this.p);
  final ChapterTextState all;
  final Passage p;
  int get _at => all.widget.starts[p.id]!;
  @override
  Count get count => all.widget.count;

  @override
  ({int first, int last, int from, int to})? get chosen {
    final r = all._chosen.registered ? all._chosen.selection.range : null;
    if (r == null || r.startOffset == r.endOffset) return null;
    final b = p.block!, from = max(0, min(r.startOffset, r.endOffset) - _at), to = min(b.text.length, max(r.startOffset, r.endOffset) - _at);
    return from >= to ? null : count.touched(b.text, from, to, skip: b.skip);
  }

  @override
  Rect? place(int from, int to) {
    final d = all._drawn, boxes = d?.getBoxesForSelection(TextSelection(baseOffset: _at + from, extentOffset: _at + to));
    if (d == null || boxes == null || boxes.isEmpty) return null;
    final r = boxes.map((b) => b.toRect()).reduce((a, b) => a.expandToInclude(b));
    return d.localToGlobal(r.topLeft) & r.size;
  }

  @override
  (int, int)? letters(Mark m) => count.span(p.block!.text, m.start, m.end, skip: p.block!.skip);
}
