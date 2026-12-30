import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'go.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart' show Pill, holds;
import 'reader/article.dart';
import 'reader/words.dart';
import 'rich.dart';
import 'scripture.dart';
import 'study.dart';

/// A verse or paragraph with its highlights on the words themselves. In a
/// selection area its words can be chosen, and a tap on a highlight tells.
class MarkedText extends StatefulWidget {
  const MarkedText({super.key, required this.block, required this.style, this.marks = const [], this.count = Count.usual, this.onLink, this.onMark, this.registrar});
  final Block block;
  final TextStyle style;
  final List<Mark> marks;
  final Count count;
  final ValueChanged<String>? onLink;
  final ValueChanged<Mark>? onMark;

  /// Where chosen words are kept track of. Null: they can't be chosen.
  final SelectionRegistrar? registrar;
  @override
  State<MarkedText> createState() => MarkedTextState();
}

class MarkedTextState extends State<MarkedText> with SingleTickerProviderStateMixin {
  final _taps = <TapGestureRecognizer>[], _chosen = SelectionListenerNotifier(), _words = GlobalKey();
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  Set<String> _new = const {};
  List<Mark> _leaving = const [];
  Map<String, int> _was = const {};
  ({Offset at, Duration when})? _down;

  void _clear() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void didUpdateWidget(MarkedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    if (still(context) || old.block.text != widget.block.text) return;
    final had = {for (final m in old.marks) m.id: m}, has = {for (final m in widget.marks) m.id: m};
    final fresh = {...has.keys}..removeAll(had.keys), gone = [for (final m in old.marks) if (!has.containsKey(m.id)) m];
    final other = {for (final m in old.marks) if (has[m.id] case final n? when n.colour != m.colour) m.id: m.colour};
    if (fresh.isEmpty && gone.isEmpty && other.isEmpty) return;
    _new = fresh;
    _leaving = gone;
    _was = other;
    _move.forward(from: 0);
  }

  @override
  void dispose() {
    _clear();
    _move.dispose();
    _chosen.dispose();
    super.dispose();
  }

  RenderParagraph? get _drawn => _words.currentContext?.findRenderObject() as RenderParagraph?;

  /// Where on the screen these letters are.
  Rect? place(int from, int to) {
    final p = _drawn, boxes = p?.getBoxesForSelection(TextSelection(baseOffset: from, extentOffset: to));
    if (p == null || boxes == null || boxes.isEmpty) return null;
    final all = boxes.map((b) => b.toRect()).reduce((a, b) => a.expandToInclude(b));
    return p.localToGlobal(all.topLeft) & all.size;
  }

  /// The whole words that are chosen here: first and last word, and letters.
  ({int first, int last, int from, int to})? get chosen {
    final r = _chosen.registered ? _chosen.selection.range : null;
    if (r == null || r.startOffset == r.endOffset) return null;
    return widget.count.touched(widget.block.text, min(r.startOffset, r.endOffset), max(r.startOffset, r.endOffset), skip: widget.block.skip);
  }

  /// The letters [m] is on, or null when it doesn't fit.
  (int, int)? letters(Mark m) => widget.count.span(widget.block.text, m.start, m.end, skip: widget.block.skip);

  void _up(PointerUpEvent e) {
    final d = _down, p = _drawn;
    _down = null;
    if (d == null || p == null || widget.onMark == null || (e.position - d.at).distance > 8 || e.timeStamp - d.when > const Duration(milliseconds: 400)) return;
    final here = p.globalToLocal(e.position);
    for (final m in widget.marks.reversed) {
      final s = letters(m);
      if (s == null || !p.getBoxesForSelection(TextSelection(baseOffset: s.$1, extentOffset: s.$2)).any((b) => b.toRect().inflate(3).contains(here))) continue;
      // A link in a highlight stays a link.
      var at = 0;
      final i = p.getPositionForOffset(here).offset;
      for (final r in widget.block.runs) {
        if (r.link != null && i >= at && i < at + r.text.length) return;
        at += r.text.length;
      }
      return widget.onMark!(m);
    }
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final look = Look.of(context), reg = widget.registrar;
    final span = TextSpan(style: widget.style, children: [
      for (final r in widget.block.runs)
        TextSpan(
          text: r.text,
          style: TextStyle(fontWeight: r.bold ? FontWeight.w700 : null, fontStyle: r.italic ? FontStyle.italic : null, color: r.link == null ? null : look.accent, fontFeatures: r.raised ? const [FontFeature.superscripts()] : null),
          recognizer: r.link == null || widget.onLink == null ? null : (_taps..add(TapGestureRecognizer()..onTap = () => widget.onLink!(r.link!))).last,
        ),
    ]);
    // What doesn't fit the text is shown under it: never on a guess.
    final placed = <_Stroke>[], loose = <Mark>[];
    for (final m in widget.marks) {
      final s = letters(m);
      s == null ? loose.add(m) : placed.add((from: s.$1, to: s.$2, colour: m.colour, was: _was[m.id], fresh: _new.contains(m.id), gone: false));
    }
    for (final m in _leaving) {
      if (letters(m) case (final a, final b)) placed.add((from: a, to: b, colour: m.colour, was: null, fresh: false, gone: true));
    }
    final scale = MediaQuery.textScalerOf(context), way = Directionality.of(context);
    Widget text(BuildContext context) => CustomPaint(
          painter: placed.isEmpty ? null : _Strokes(span, placed, look, scale, way, _move),
          child: RichText(key: _words, text: span, textScaler: scale, selectionRegistrar: reg == null ? null : SelectionContainer.maybeOf(context), selectionColor: look.accent.withValues(alpha: .28)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (reg == null)
        text(context)
      else
        SelectionRegistrarScope(
          registrar: reg,
          child: SelectionListener(
            selectionNotifier: _chosen,
            child: MouseRegion(
              cursor: SystemMouseCursors.text,
              child: Listener(
                onPointerDown: (e) => _down = e.buttons == kPrimaryButton ? (at: e.position, when: e.timeStamp) : null,
                onPointerUp: _up,
                child: Builder(builder: text),
              ),
            ),
          ),
        ),
      if (loose.isNotEmpty)
        Semantics(
          label: holds(0, loose.length),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final m in loose) Container(width: 26, height: 6, margin: const EdgeInsets.only(right: 4, top: 6), decoration: BoxDecoration(color: look.dot(m.colour), borderRadius: BorderRadius.circular(3))),
          ]),
        ),
    ]);
  }
}

typedef _Stroke = ({int from, int to, int colour, int? was, bool fresh, bool gone});

/// Soft strokes behind words, round where a highlight starts and ends. A new
/// one is drawn from its first word to its last, like a real marker.
class _Strokes extends CustomPainter {
  _Strokes(this.span, this.marks, this.look, this.scale, this.way, this.move) : super(repaint: move);
  final TextSpan span;
  final List<_Stroke> marks;
  final Look look;
  final TextScaler scale;
  final TextDirection way;
  final Animation<double> move;

  @override
  void paint(Canvas canvas, Size size) {
    final p = TextPainter(text: span, textDirection: way, textScaler: scale)..layout(maxWidth: size.width), t = Curves.easeInOut.transform(move.value);
    for (final m in marks) {
      if (m.gone && t == 1) continue;
      final lines = <Rect>[];
      for (final b in p.getBoxesForSelection(TextSelection(baseOffset: m.from, extentOffset: m.to))) {
        final r = b.toRect();
        if (r.width <= 0) continue;
        if (lines.isNotEmpty && (lines.last.center.dy - r.center.dy).abs() < r.height / 2) {
          lines.last = lines.last.expandToInclude(r);
        } else {
          lines.add(r);
        }
      }
      var colour = look.mark(m.colour);
      if (m.was != null) colour = Color.lerp(look.mark(m.was!), colour, t)!;
      if (m.gone) colour = colour.withValues(alpha: colour.a * (1 - t));
      final paint = Paint()..color = colour;
      var ink = m.fresh ? lines.fold(0.0, (n, r) => n + r.width) * t : double.infinity;
      for (final (i, r) in lines.indexed) {
        if (ink <= 0) break;
        final h = r.height * .06, first = i == 0, last = i == lines.length - 1 || ink < r.width;
        final box = Rect.fromLTRB(r.left - (first ? 3 : 1), r.top + h, r.left + min(r.width, ink) + (last ? 3 : 1), r.bottom - h);
        Radius c(bool on) => Radius.circular(on ? 7 : 2);
        canvas.drawRRect(RRect.fromRectAndCorners(box, topLeft: c(first), bottomLeft: c(first), topRight: c(last), bottomRight: c(last)), paint);
        ink -= r.width;
      }
    }
    p.dispose();
  }

  @override
  bool shouldRepaint(_Strokes old) => old.span != span || old.marks != marks || old.look != look || old.scale != scale;
}

/// Colours for words. Kept as the light one, shown to suit light or dark.
const inks = ['#68519A', '#2F6B9A', '#2E7547', '#A3472F', '#A33A66', '#645A78'];
const paints = ['#F4D35E', '#9BCF86', '#8EC1EC', '#F3A3BC', '#F5B673', '#BBA3E6'];
const faces = [serif, sans, round];
const sizes = {'small': .82, 'large': 1.25, 'huge': 1.6};

Color? _hex(Object? v) => v is String && RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(v) ? Color(0xFF000000 | int.parse(v.substring(1), radix: 16)) : null;

/// How one bit of formatting looks, in the editor and when reading.
TextStyle? richStyle(String name, Object? v, Look look, double size) => switch (name) {
      'bold' when v == true => const TextStyle(fontWeight: FontWeight.w700),
      'italic' when v == true => const TextStyle(fontStyle: FontStyle.italic),
      'underline' when v == true => const TextStyle(decoration: TextDecoration.underline),
      'strike' when v == true => const TextStyle(decoration: TextDecoration.lineThrough),
      'color' => switch (_hex(v)) { null => null, final c => TextStyle(color: look.dark ? Color.lerp(c, Colors.white, .5) : c) },
      'background' => switch (paints.indexOf('$v'.toUpperCase())) { -1 => TextStyle(backgroundColor: _hex(v)), final i => TextStyle(backgroundColor: look.mark(i + 1)) },
      'font' when faces.contains(v) => TextStyle(fontFamily: v! as String),
      'size' => sizes[v] == null ? null : TextStyle(fontSize: size * sizes[v]!),
      'link' => TextStyle(color: look.accent),
      _ => null,
    };

double headSize(Object? level, double size) => size * switch (level) { 1 => 1.5, 2 => 1.28, _ => 1.12 };

/// A formatted note, to read. Scriptures in it open the floating verse box.
class RichView extends StatefulWidget {
  const RichView(this.rich, {super.key, required this.style});
  final Rich rich;
  final TextStyle style;
  @override
  State<RichView> createState() => _RichViewState();
}

class _RichViewState extends State<RichView> {
  final _taps = <TapGestureRecognizer>[];

  void _clear() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final look = Look.of(context), style = widget.style, size = style.fontSize!, go = Go.maybeOf(context);
    var n = 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final l in widget.rich.lines)
        () {
          final head = l.block['header'], list = l.block['list'], done = list == 'checked';
          n = list == 'ordered' ? n + 1 : 0;
          final base = head != null ? style.copyWith(fontSize: headSize(head, size), fontWeight: FontWeight.w700, height: 1.3) : done ? style.copyWith(color: look.quiet, decoration: TextDecoration.lineThrough) : style;
          final cites = go == null ? const <Cite>[] : go.ark.cites(l.words), bubbles = go?.ark.bubbles ?? false;
          Widget words = Text.rich(
            TextSpan(children: [..._pieces(l, bubbles ? const [] : cites, look, size, go), if (l.pieces.isEmpty) const TextSpan(text: ' ')]),
            style: base,
            textAlign: switch (l.block['align']) { 'center' => TextAlign.center, 'right' => TextAlign.right, 'justify' => TextAlign.justify, _ => null },
          );
          if (bubbles && cites.isNotEmpty) {
            words = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              words,
              Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Wrap(spacing: 6, runSpacing: 6, children: [for (final c in cites) Pill(c.name, icon: Icons.menu_book_rounded, onTap: () => go!.cite(c))])),
            ]);
          }
          final indent = 18.0 * ((l.block['indent'] as int?) ?? 0);
          if (l.block['blockquote'] == true) {
            return Container(padding: const EdgeInsets.only(left: 12), decoration: BoxDecoration(border: Border(left: BorderSide(width: 3, color: look.much))), child: words);
          }
          if (list == null) return Padding(padding: EdgeInsets.only(left: indent), child: words);
          return Padding(
            padding: EdgeInsets.only(left: indent),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: size * 1.5, child: list == 'checked' || list == 'unchecked'
                      ? Align(alignment: Alignment.centerLeft, heightFactor: 1, child: Padding(padding: EdgeInsets.only(top: size * .26), child: Icon(done ? Icons.check_circle_rounded : Icons.circle_outlined, size: size, color: look.accent)))
                      : Text(l.sign(n).trim(), style: style.copyWith(color: look.accent, fontWeight: FontWeight.w700))),
              Expanded(child: words),
            ]),
          );
        }(),
    ]);
  }

  /// The line's pieces, cut where a scripture starts and ends.
  List<TextSpan> _pieces(RichLine l, List<Cite> cites, Look look, double size, Go? go) {
    final out = <TextSpan>[];
    var at = 0;
    for (final p in l.pieces) {
      final style = p.style.entries.map((e) => richStyle(e.key, e.value, look, size)).nonNulls.fold<TextStyle>(const TextStyle(), (a, b) => a.merge(b)), end = at + p.text.length;
      for (var i = at; i < end;) {
        final c = cites.where((c) => c.end > i && c.start < end).firstOrNull, to = c == null ? end : c.start > i ? c.start : c.end < end ? c.end : end;
        final text = p.text.substring(i - at, to - at);
        if (c == null || c.start > i) {
          out.add(TextSpan(text: text, style: style));
        } else {
          _taps.add(TapGestureRecognizer()..onTap = () => go!.cite(c));
          out.add(TextSpan(text: text, style: style.merge(TextStyle(color: look.accent, decoration: TextDecoration.underline, decorationColor: look.accent.withValues(alpha: .45))), recognizer: _taps.last, mouseCursor: SystemMouseCursors.click));
        }
        i = to;
      }
      at = end;
    }
    return out;
  }
}

/// A note as it reads everywhere: title, words, tags.
class NoteText extends StatelessWidget {
  const NoteText({super.key, required this.note, this.lines, this.size = 17, this.face = serif, this.from = true});
  final Note note;
  final int? lines;
  final double size;
  final String face;
  final bool from;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), words = TextStyle(fontFamily: face, fontSize: size, height: 1.42, color: look.ink);
    final foot = [...note.tags, if (from) 'from ${note.device}'].join(', ');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (note.title.isNotEmpty) Text(note.title, style: TextStyle(fontFamily: face, fontSize: size * 1.12, height: 1.3, fontWeight: FontWeight.w700, color: look.ink)),
      if (note.text.isNotEmpty) lines == null ? RichView(note.rich.rich, style: words) : Text(note.text, maxLines: lines, overflow: TextOverflow.ellipsis, style: words),
      if (foot.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 5), child: Text(foot, style: TextStyle(fontSize: 13, color: look.dark || note.colour > 0 ? look.ink.withValues(alpha: .78) : look.quiet))),
    ]);
  }
}
