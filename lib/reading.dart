import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_quill/flutter_quill.dart' show tabbed;

import 'ark.dart';
import 'asked.dart';
import 'bubble.dart' show Refers;
import 'follow.dart';
import 'go.dart';
import 'inside.dart';
import 'look.dart';
import 'loose.dart';
import 'motion.dart';
import 'parts.dart' show Pill, holds;
import 'reader/article.dart';
import 'reader/quote.dart';
import 'reader/words.dart';
import 'rich.dart';
import 'scripture.dart';
import 'soft.dart';
import 'study.dart';
import 'options.dart';

/// Words on the screen: where they are, and which are chosen.
abstract interface class Worded {
  Count get count;

  /// Where on the screen these letters are.
  Rect? place(int from, int to);

  /// The whole words that are chosen: first and last word, and letters.
  ({int first, int last, int from, int to})? get chosen;

  /// The letters [m] is on, or null when it doesn't fit.
  (int, int)? letters(Mark m);
}

/// A verse or paragraph with its highlights on the words themselves. In a
/// selection area its words can be chosen, and a tap on a highlight tells.
class MarkedText extends StatefulWidget {
  const MarkedText({super.key, required this.block, required this.style, this.marks = const [], this.count = Count.usual, this.onLink, this.onMark, this.onLine, this.onMenu, this.registrar});
  final Block block;
  final TextStyle style;
  final List<Mark> marks;
  final Count count;
  final ValueChanged<String>? onLink;
  final ValueChanged<Mark>? onMark;

  /// A tap beside links and highlights, and where on the screen it was.
  final ValueChanged<Offset>? onLine;

  /// A right click: on which highlight, if any, and where on the screen.
  final void Function(Mark?, Offset)? onMenu;

  /// Where chosen words are kept track of. Null: they can't be chosen.
  final SelectionRegistrar? registrar;
  @override
  State<MarkedText> createState() => MarkedTextState();
}

/// Highlights that are drawn when they're new, and fade when they go.
mixin Inking<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  late final move = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  Set<String> _new = const {};
  List<Mark> _leaving = const [];
  Map<String, int> _was = const {};

  void inked(Iterable<Mark> old, Iterable<Mark> now) {
    if (still(context)) return;
    final had = {for (final m in old) m.id: m}, has = {for (final m in now) m.id: m};
    final fresh = {...has.keys}..removeAll(had.keys), gone = [for (final m in old) if (!has.containsKey(m.id)) m];
    final other = {for (final m in old) if (has[m.id] case final n? when n.colour != m.colour) m.id: m.colour};
    if (fresh.isEmpty && gone.isEmpty && other.isEmpty) return;
    _new = fresh;
    _leaving = gone;
    _was = other;
    move.forward(from: 0);
  }

  /// The strokes, and the marks that don't fit the text.
  (List<Stroke>, List<Mark>) strokes(Iterable<Mark> marks, (int, int)? Function(Mark) letters) {
    final placed = <Stroke>[], loose = <Mark>[];
    for (final m in marks) {
      final s = letters(m);
      s == null ? loose.add(m) : placed.add((from: s.$1, to: s.$2, colour: m.colour, was: _was[m.id], fresh: _new.contains(m.id), gone: false));
    }
    for (final m in _leaving) {
      if (letters(m) case (final a, final b)) placed.add((from: a, to: b, colour: m.colour, was: null, fresh: false, gone: true));
    }
    return (placed, loose);
  }

  @override
  void dispose() {
    move.dispose();
    super.dispose();
  }
}

class MarkedTextState extends State<MarkedText> with SingleTickerProviderStateMixin, Inking implements Worded {
  @override
  Count get count => widget.count;
  final _taps = <TapGestureRecognizer>[], _chosen = SelectionListenerNotifier(), _words = GlobalKey();
  ({Offset at, Duration when, bool menu})? _down;

  void _clear() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void didUpdateWidget(MarkedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.block.text == widget.block.text) inked(oldWidget.marks, widget.marks);
  }

  @override
  void dispose() {
    _clear();
    _chosen.dispose();
    super.dispose();
  }

  RenderParagraph? get _drawn => _words.currentContext?.findRenderObject() as RenderParagraph?;

  @override
  Rect? place(int from, int to) {
    final p = _drawn, boxes = p?.getBoxesForSelection(TextSelection(baseOffset: from, extentOffset: to));
    if (p == null || boxes == null || boxes.isEmpty) return null;
    final all = boxes.map((b) => b.toRect()).reduce((a, b) => a.expandToInclude(b));
    return p.localToGlobal(all.topLeft) & all.size;
  }

  @override
  ({int first, int last, int from, int to})? get chosen {
    final r = _chosen.registered ? _chosen.selection.range : null;
    if (r == null || r.startOffset == r.endOffset) return null;
    return widget.count.touched(widget.block.text, min(r.startOffset, r.endOffset), max(r.startOffset, r.endOffset), skip: widget.block.skip);
  }

  @override
  (int, int)? letters(Mark m) => widget.count.span(widget.block.text, m.start, m.end, skip: widget.block.skip);

  void _up(PointerUpEvent e) {
    final d = _down, p = _drawn;
    _down = null;
    if (d == null || p == null || (e.position - d.at).distance > 8 || !d.menu && e.timeStamp - d.when > const Duration(milliseconds: 400)) return;
    final here = p.globalToLocal(e.position), i = p.getPositionForOffset(here).offset;
    bool on(int from, int to) => p.getBoxesForSelection(TextSelection(baseOffset: from, extentOffset: to)).any((b) => b.toRect().inflate(3).contains(here));
    if (d.menu) {
      final m = [for (final m in widget.marks.reversed) if (letters(m) case (final a, final b) when on(a, b)) m].firstOrNull;
      return widget.onMenu?.call(m, e.position);
    }
    // A link stays a link, also in a highlight.
    var at = 0;
    for (final r in widget.block.runs) {
      if (r.link != null && i >= at && i <= at + r.text.length && on(at, at + r.text.length)) return;
      at += r.text.length;
    }
    for (final m in widget.marks.reversed) {
      if (letters(m) case (final a, final b) when on(a, b)) return widget.onMark?.call(m);
    }
    widget.onLine?.call(e.position);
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
    final (placed, loose) = strokes(widget.marks, letters);
    final scale = MediaQuery.textScalerOf(context), way = Directionality.of(context);
    Widget text(BuildContext context) => CustomPaint(
          painter: placed.isEmpty ? null : Strokes(() => _drawn, span, placed, look, scale, way, move),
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
                onPointerDown: (e) => _down = e.buttons == kPrimaryButton || e.buttons == kSecondaryButton ? (at: e.position, when: e.timeStamp, menu: e.buttons == kSecondaryButton) : null,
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

typedef Stroke = ({int from, int to, int colour, int? was, bool fresh, bool gone});

/// Soft strokes behind words, round where a highlight starts and ends. A new
/// one is drawn from its first word to its last, like a real marker; another
/// colour goes over it the same way, and one that's taken off is wiped away.
class Strokes extends CustomPainter {
  Strokes(this.drawn, this.span, this.marks, this.look, this.scale, this.way, this.move) : super(repaint: move);

  /// The words as they're laid out: measured once, not again for each frame.
  final RenderParagraph? Function() drawn;
  final TextSpan span;
  final List<Stroke> marks;
  final Look look;
  final TextScaler scale;
  final TextDirection way;
  final Animation<double> move;

  @override
  void paint(Canvas canvas, Size size) {
    final p = drawn(), t = Curves.easeInOut.transform(move.value);
    if (p == null) return;
    for (final m in marks) {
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
      // How far along its words the pen is.
      final all = lines.fold(0.0, (n, r) => n + r.width), pen = t == 1 ? double.infinity : all * t;
      if (m.gone) {
        _ink(canvas, lines, pen, double.infinity, look.mark(m.colour));
      } else {
        if (m.was != null) _ink(canvas, lines, pen, double.infinity, look.mark(m.was!));
        _ink(canvas, lines, 0, m.fresh || m.was != null ? pen : double.infinity, look.mark(m.colour));
      }
    }
  }

  /// The part of a stroke between two places along it.
  static void _ink(Canvas canvas, List<Rect> lines, double from, double to, Color colour) {
    final paint = Paint()..color = colour;
    for (final (i, r) in lines.indexed) {
      if (to <= 0) break;
      if (from < r.width) {
        final h = r.height * .06, first = i == 0 || from > 0, last = i == lines.length - 1 || to < r.width;
        final box = Rect.fromLTRB(r.left + max(0, from) - (first ? 3 : 1), r.top + h, r.left + min(r.width, to) + (last ? 3 : 1), r.bottom - h);
        Radius c(bool on) => Radius.circular(on ? 7 : 2);
        canvas.drawRRect(RRect.fromRectAndCorners(box, topLeft: c(first), bottomLeft: c(first), topRight: c(last), bottomRight: c(last)), paint);
      }
      from -= r.width;
      to -= r.width;
    }
  }

  @override
  bool shouldRepaint(Strokes old) => old.span != span || old.marks != marks || old.look != look || old.scale != scale;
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

EdgeInsets headRoom(Object? level) => switch (level) { 1 => const EdgeInsets.only(top: 10, bottom: 2), 2 => const EdgeInsets.only(top: 8, bottom: 2), _ => const EdgeInsets.only(top: 6) };
double headSize(Object? level, double size) => size * switch (level) { 1 => 1.5, 2 => 1.28, _ => 1.12 };

/// Words of one's own have the letters they were given. A phone that's set to
/// bold letters made them heavy here and not in the editor nor in the Bible, so
/// all of it moved when the writing started.
class Regular extends StatelessWidget {
  const Regular({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => MediaQuery.boldTextOf(context) ? MediaQuery(data: MediaQuery.of(context).copyWith(boldText: false), child: child) : child;
}

/// What stands before a line of a list, read or written: a dot, a number or a
/// circle to tick. Deeper numbers are letters, and then i, ii, iii.
class ListSign extends StatelessWidget {
  const ListSign(this.list, {super.key, this.number = 1, this.deep = 0, required this.style, this.id, this.onTick});
  final Object? list;

  /// Which line this is, for its tick.
  final Object? id;
  final int number, deep;
  final TextStyle style;
  final VoidCallback? onTick;

  static String numbered(int n, int deep) {
    if (deep % 3 == 0) return '$n.';
    var s = '';
    if (deep % 3 == 1) {
      for (; n > 0; n = (n - 1) ~/ 26) {
        s = String.fromCharCode(97 + (n - 1) % 26) + s;
      }
      return '$s.';
    }
    for (final (v, r) in const [(1000, 'm'), (900, 'cm'), (500, 'd'), (400, 'cd'), (100, 'c'), (90, 'xc'), (50, 'l'), (40, 'xl'), (10, 'x'), (9, 'ix'), (5, 'v'), (4, 'iv'), (1, 'i')]) {
      for (; n >= v; n -= v) {
        s += r;
      }
    }
    return '$s.';
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), size = style.fontSize!, done = list == 'checked', room = size * 1.5;
    if (list == 'bullet' || list == 'ordered') {
      return SizedBox(width: room, child: list == 'bullet' ? Bullet(deep, style.copyWith(color: look.accent, fontWeight: FontWeight.w700)) : Text(_said, maxLines: 1, softWrap: false, overflow: TextOverflow.visible, style: style.copyWith(color: look.accent, fontWeight: FontWeight.w700)));
    }
    // In the middle of the first line, as large as the words are shown.
    final large = MediaQuery.textScalerOf(context).scale(size), sign = Padding(padding: EdgeInsets.only(top: (large * (style.height ?? 1.4) - size) / 2), child: Align(alignment: Alignment.topLeft, heightFactor: 1, child: Ask.isAsk(list) ? AskSign(list == 'asked', size: size * 1.08) : Tick(done, id: id, size: size, colour: look.accent, label: done ? 'Done' : 'To do')));
    return SizedBox(width: room, child: onTick == null ? sign : InkResponse(onTap: () => Tick.by(onTick!, id), radius: 18, child: sign));
  }

  String get _said => numbered(number, deep);
}

/// A bullet: a dot, further in a ring, further in again a square. Drawn, so
/// they belong together: Ark's letters have only the dot, each in its own size.
class Bullet extends StatelessWidget {
  const Bullet(this.deep, this.style, {super.key});
  final int deep;
  final TextStyle style;
  @override
  Widget build(BuildContext context) {
    // As high as a line, and as wide as the dot.
    final scaler = MediaQuery.textScalerOf(context), dot = TextPainter(text: TextSpan(text: '•', style: DefaultTextStyle.of(context).style.merge(style)), textDirection: TextDirection.ltr, textScaler: scaler)..layout();
    final up = dot.computeDistanceToActualBaseline(TextBaseline.alphabetic), box = dot.size;
    dot.dispose();
    return Align(alignment: Alignment.topLeft, widthFactor: 1, heightFactor: 1, child: CustomPaint(size: box, painter: _Bullet(deep % 3, style.color!, scaler.scale(style.fontSize!), up)));
  }
}

class _Bullet extends CustomPainter {
  const _Bullet(this.kind, this.colour, this.size, this.up);
  final int kind;
  final Color colour;

  /// How large the letters are, and how far down they stand.
  final double size, up;
  @override
  void paint(Canvas canvas, Size box) {
    final at = Offset(box.width / 2, up - size * .3);
    switch (kind) {
      case 0:
        canvas.drawCircle(at, size * .15, Paint()..color = colour);
      case 1:
        canvas.drawCircle(at, size * .15, Paint()..color = colour..style = PaintingStyle.stroke..strokeWidth = size * .085);
      default:
        canvas.drawRect(Rect.fromCenter(center: at, width: size * .27, height: size * .27), Paint()..color = colour);
    }
  }
  @override
  bool shouldRepaint(_Bullet old) => old.kind != kind || old.colour != colour || old.size != size || old.up != up;
}

/// A formatted note, to read. Scriptures in it open the floating verse box.
class RichView extends StatefulWidget {
  const RichView(this.rich, {super.key, required this.style, this.home = '', this.onTick});
  final Rich rich;

  /// The study it is, if it's one.
  final String home;
  final TextStyle style;

  /// Ticks a line off, or not any more, without the writing starting.
  final ValueChanged<int>? onTick;
  @override
  State<RichView> createState() => _RichViewState();
}

class _RichViewState extends State<RichView> {
  Loose? _loose;
  final _taps = <TapGestureRecognizer>[];

  /// How often a reference was written so far, and the bubbles among the words.
  final _seen = <String, int>{};
  int _bubbles = 0;

  void _clear() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clear();
    _loose?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Regular(child: Builder(builder: _build));

  Widget _build(BuildContext context) {
    _clear();
    // What lies free, by the line it belongs to.
    final own = [for (final l in widget.rich.lines) [for (final p in l.pieces) if (p.part case final Placed p) p]], flows = own.any((o) => o.isNotEmpty);
    // Regular, as it's written: the theme's own letters are a little heavier.
    final look = Look.of(context), style = widget.style.copyWith(fontWeight: widget.style.fontWeight ?? FontWeight.w400), size = style.fontSize!, go = Go.maybeOf(context);
    Widget hung(Widget sign, Widget words) => flows
        ? FlowHung(room: size * 1.5, sign: sign, words: words)
        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: size * 1.5, child: sign), Expanded(child: words)]);
    final numbers = Numbers();
    _seen.clear();
    _bubbles = 0;
    final lines = [
      for (final (i, l) in widget.rich.lines.indexed)
        () {
          final head = l.block['header'], list = l.block['list'], done = list == 'checked';
          final deep = (l.block['indent'] as int?) ?? 0, number = numbers.next(l.block);
          if (l.part case final p?) {
            final view = PartView(p, style: style, home: widget.home);
            return flows ? FlowBelow(child: view) : view;
          }
          final base = head != null ? style.copyWith(fontSize: headSize(head, size), fontWeight: FontWeight.w700, height: 1.3) : done ? style.copyWith(color: look.quiet, decoration: TextDecoration.lineThrough) : style;
          final cites = go == null ? const <({int start, int end, Object to})>[] : go.ark.refs(l.words);
          final spans = [for (final s in _pieces(context, l, cites, look, size, go)) tabbed(s, base.fontSize ?? size), if (l.pieces.isEmpty) const TextSpan(text: '')], align = switch (l.block['align']) { 'center' => TextAlign.center, 'right' => TextAlign.right, 'justify' => TextAlign.justify, _ => null };
          // As the editor has it, so not a hair moves when the writing starts.
          final strut = StrutStyle.fromTextStyle(base), full = DefaultTextStyle.of(context).style.merge(base);
          Widget words = flows
              ? FlowText(text: TextSpan(style: full, children: spans), style: full, textAlign: align ?? TextAlign.start, textDirection: TextDirection.ltr, strutStyle: strut, textScaler: MediaQuery.textScalerOf(context), locale: Localizations.maybeLocaleOf(context))
              : Text.rich(TextSpan(children: spans), style: base, strutStyle: strut, textAlign: align);
          words = Soft.behind(context, [for (final c in cites) ?_drawnAt(l, c.start, c.end)], words);
          if (head != null) words = Padding(padding: headRoom(head), child: words);
          final indent = size * ((l.block['indent'] as int?) ?? 0);
          if (l.block['blockquote'] == true) {
            return Container(padding: const EdgeInsets.only(left: 12), decoration: BoxDecoration(border: Border(left: BorderSide(width: 3, color: look.much))), child: words);
          }
          if (list == null) return Padding(padding: EdgeInsets.only(left: indent), child: words);
          return Padding(
            padding: EdgeInsets.only(left: indent),
            child: hung(
              ListSign(list, number: number, deep: deep, style: style, id: (widget.home, i), onTick: widget.onTick == null || ticked(list) == null ? null : () => widget.onTick!(i)),
              words,
            ),
          );
        }(),
    ];
    if (!flows) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: lines);
    final loose = (_loose ??= Loose())..hold = null;
    loose.take([for (final o in own) ...o]);
    return FlowPage(loose: loose, style: style, home: widget.home, child: FlowColumn(loose: loose, own: own, children: lines));
  }

  /// Where that stands in what's drawn, in which a bubble is one letter long.
  /// Null for the name in a bubble: that has its own colour.
  static (int, int)? _drawnAt(RichLine l, int start, int end) {
    var at = 0, less = 0;
    for (final p in l.pieces) {
      final to = at + p.text.length;
      if (p.part != null) {
        if (start < to && end > at) return null;
        if (to <= start) less += p.text.length - 1;
      }
      at = to;
    }
    return (start - less, end - less);
  }

  /// The line's pieces, cut where a scripture starts and ends.
  List<InlineSpan> _pieces(BuildContext context, RichLine l, List<({int start, int end, Object to})> cites, Look look, double size, Go? go) {
    final out = <InlineSpan>[];
    var at = 0;
    for (final p in l.pieces) {
      if (p.part case final b?) {
        final nth = b is Bubble ? _bubbles++ : 0, sheet = Refers.of(context);
        out.add(WidgetSpan(alignment: PlaceholderAlignment.middle, child: PartView(b, style: TextStyle(fontSize: size), home: widget.home, at: sheet == null ? null : () => Refers.bubble(sheet, nth))));
        at += p.text.length;
        continue;
      }
      final style = p.style.entries.map((e) => richStyle(e.key, e.value, look, size)).nonNulls.fold<TextStyle>(const TextStyle(), (a, b) => a.merge(b)), end = at + p.text.length;
      for (var i = at; i < end;) {
        final c = cites.where((c) => c.end > i && c.start < end).firstOrNull, to = c == null ? end : c.start > i ? c.start : c.end < end ? c.end : end;
        final text = p.text.substring(i - at, to - at);
        if (c == null || c.start > i) {
          out.add(TextSpan(text: text, style: style));
        } else {
          final word = l.words.substring(c.start, c.end), nth = c.start >= i ? _seen[word] = (_seen[word] ?? -1) + 1 : _seen[word] ?? 0;
          _taps.add(_RefTap((at) => showOptions(context, at, citeOptions(context, go!.ark, c.to, edit: Refers.edit(context, go.ark, c.to, word: word, nth: nth)), title: word).ignore())..onTap = () => go!.open(c.to));
          out.add(TextSpan(text: text, style: style.merge(referred(look)), recognizer: _taps.last, mouseCursor: SystemMouseCursors.click));
        }
        i = to;
      }
      at = end;
    }
    return out;
  }
}

/// A tap on a reference; held, or with the right button, what else there is.
class _RefTap extends TapGestureRecognizer {
  _RefTap(void Function(Offset) more) {
    onSecondaryTapUp = (d) => more(d.globalPosition);
    _hold.onLongPressStart = (d) {
      HapticFeedback.mediumImpact().ignore();
      more(d.globalPosition);
    };
  }
  final _hold = LongPressGestureRecognizer(supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus});
  @override
  void addPointer(PointerDownEvent event) {
    super.addPointer(event);
    _hold.addPointer(event);
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }
}

/// Plain words in a list, in which a reference can be tapped all the same.
class Cited extends StatefulWidget {
  const Cited(this.text, {super.key, required this.style, this.most});
  final String text;
  final TextStyle style;
  final int? most;
  @override
  State<Cited> createState() => _CitedState();
}

class _CitedState extends State<Cited> {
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
    final go = Go.maybeOf(context), look = Look.of(context), out = <InlineSpan>[], soft = <(int, int)>[];
    var at = 0;
    for (final r in go == null ? const <({int start, int end, Object to})>[] : go.ark.refs(widget.text)) {
      if (r.start < at) continue;
      _taps.add(TapGestureRecognizer()..onTap = () => go!.open(r.to));
      out
        ..add(TextSpan(text: widget.text.substring(at, r.start)))
        ..add(TextSpan(text: widget.text.substring(r.start, r.end), recognizer: _taps.last, mouseCursor: SystemMouseCursors.click, style: referred(look)));
      soft.add((r.start, r.end));
      at = r.end;
    }
    out.add(TextSpan(text: widget.text.substring(at)));
    return Soft.behind(context, soft, Text.rich(TextSpan(children: out), style: widget.style, maxLines: widget.most, overflow: widget.most == null ? null : TextOverflow.ellipsis));
  }
}

/// The scriptures a text cites, to tap.
class Cites extends StatefulWidget {
  const Cites(this.text, {super.key, this.top});
  final String text;

  /// The room above: a line of the text, if nothing is said.
  final double? top;
  @override
  State<Cites> createState() => _CitesState();
}

class _CitesState extends State<Cites> {
  /// Opened or closed here, it's the same in every note from then on. What was
  /// tapped stays where it is, whatever changes further up.
  Future<void> _turn(Ark ark, bool open) async {
    await ark.openCites(open);
    if (!mounted) return;
    double? top() => switch (mounted ? context.findRenderObject() : null) { final RenderBox b when b.attached && b.hasSize => b.localToGlobal(Offset.zero).dy, _ => null };
    final was = top(), at = Scrollable.maybeOf(context)?.position;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final now = top();
      if (was == null || now == null || at == null || !at.hasPixels || (now - was).abs() < 1) return;
      at.jumpTo((at.pixels + now - was).clamp(at.minScrollExtent, at.maxScrollExtent));
    });
  }

  @override
  Widget build(BuildContext context) {
    final ark = Go.maybeOf(context)?.ark;
    return ark == null ? const SizedBox.shrink() : Follow(to: ark, of: () => (ark.citesOpen, ark.bubbles), builder: (context, _) => _show(context, ark));
  }

  Widget _show(BuildContext context, Ark ark) {
    if (!ark.bubbles) return const SizedBox.shrink();
    // Line by line: only one that changed is gone through again.
    final go = Go.of(context), all = {for (final l in widget.text.split('\n')) for (final r in ark.refs(l)) r.to}, open = ark.citesOpen ?? all.length <= 12, look = Look.of(context);
    if (all.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: widget.top ?? go.ark.letters * 1.3),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (all.length > 3 || ark.citesOpen != null)
          Semantics(
            button: true,
            expanded: open,
            label: open ? 'Hide the references' : 'Show the references',
            excludeSemantics: true,
            onTap: () => _turn(ark, !open),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _turn(ark, !open),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 5, 6, 5),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 22, color: look.ink.withValues(alpha: .75)),
                  const SizedBox(width: 4),
                  Text(all.length == 1 ? '1 reference' : '${all.length} references', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: look.ink.withValues(alpha: .78))),
                ]),
              ),
            ),
          ),
        if (open)
          Padding(
            padding: EdgeInsets.only(top: all.length > 3 || ark.citesOpen != null ? 4 : 0),
            child: Wrap(spacing: 6, runSpacing: 6, children: [for (final c in all) Held(all: () => citeOptions(context, ark, c, edit: Refers.edit(context, ark, c)), title: () => c is PubCite ? c.name : (c as Cite).name, child: Pill(c is PubCite ? c.name : (c as Cite).name, icon: c is PubCite ? Icons.auto_stories_rounded : Icons.menu_book_rounded, onTap: () => go.open(c)))]),
          ),
      ]),
    );
  }
}

/// A reference in the words of a note, read or written.
/// It lies on a bubble (soft.dart).
TextStyle referred(Look look) => TextStyle(color: look.accent);

TextStyle noteTitle(String face, double size, Look look) => TextStyle(fontFamily: face, fontSize: size * 1.12, height: 1.3, fontWeight: FontWeight.w700, color: look.ink, letterSpacing: 0);
TextStyle noteWords(String face, double size, Look look) => TextStyle(fontFamily: face, fontSize: size, height: 1.42, fontWeight: FontWeight.w400, color: look.ink, letterSpacing: 0);

/// What a note's title is to the highlighted words it's on.
enum Echo {
  /// Says something else: both are shown.
  own,

  /// Only those words, as JW Library fills in by itself: they're shown once.
  same,

  /// Those words and more: the title says it all.
  more;

  static final _word = RegExp(r'[\p{L}\p{M}\p{N}]+', unicode: true);
  static List<String> _words(String s) => [for (final m in _word.allMatches(s.length > 1500 ? s.substring(0, 1500) : s)) m[0]!.toLowerCase()];

  /// Quotation marks, capitals, spaces and full stops make no difference, nor
  /// does a title that was cut short.
  static Echo of(String title, String quote) {
    final t = _words(title), q = _words(quote);
    if (t.isEmpty || q.isEmpty) return own;
    // The most words in a row that both have.
    var most = 0, had = List.filled(q.length + 1, 0);
    for (var i = 0; i < t.length; i++) {
      final now = List.filled(q.length + 1, 0);
      for (var j = 0; j < q.length; j++) {
        final last = i == t.length - 1 && i > 2 && q[j].startsWith(t[i]);
        if (t[i] == q[j] || last) most = max(most, now[j + 1] = had[j] + 1);
      }
      had = now;
    }
    // One word out of many can well be a title of one's own.
    if (most == t.length && (most > 3 || most * 10 >= q.length * 6)) return same;
    if (most * 10 >= q.length * 8 && (most > 2 || most * 10 >= t.length * 6)) return more;
    return own;
  }
}

/// The highlighted words a note is about.
class Quoted extends StatelessWidget {
  const Quoted(this.words, {super.key, required this.colour, required this.size, required this.face});
  final String words, face;
  final int colour;
  final double size;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.only(left: 9),
      decoration: BoxDecoration(border: Border(left: BorderSide(width: 3, color: look.dot(colour)))),
      child: Text(words.replaceAll('\n', ' '), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: face, fontSize: size * .84, height: 1.35, fontStyle: FontStyle.italic, color: look.ink.withValues(alpha: .78))),
    );
  }
}

/// A note as it reads everywhere: title, words, tags.
class NoteText extends StatelessWidget {
  const NoteText({super.key, required this.note, this.lines, this.size = 17, this.face = serif, this.from = true, this.quote = ''});
  final Note note;
  final int? lines;
  final double size;
  final String face, quote;
  final bool from;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), words = noteWords(face, size, look), heading = quote.isEmpty ? Echo.own : Echo.of(note.title, quote);
    final foot = [for (final t in note.tags) '#$t', if (from) 'from ${note.device}'].join('  ');
    return Regular(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (quote.isNotEmpty && heading != Echo.more) Quoted(quote, colour: note.colour, size: size, face: face),
      if (note.title.isNotEmpty && heading != Echo.same) Text(note.title, style: noteTitle(face, size, look), strutStyle: StrutStyle.fromTextStyle(noteTitle(face, size, look), forceStrutHeight: true)),
      if (note.text.isNotEmpty) lines == null ? RichView(note.rich.rich, style: words) : Text(note.text.replaceAll(RegExp('[☐☑] '), ''), maxLines: lines, overflow: TextOverflow.ellipsis, style: words),
      if (lines == null) Cites('${note.title}\n${note.text}'),
      if (foot.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 5), child: Text(foot, style: TextStyle(fontSize: 13, color: look.dark || note.colour > 0 ? look.ink.withValues(alpha: .78) : look.quiet))),
    ]));
  }
}
