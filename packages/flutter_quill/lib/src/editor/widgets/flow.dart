// Ark: words that flow around things lying on the page.
//
// Each line of the document gets the holes that are in its way along with its
// constraints. A paragraph is then laid out in stretches between them; every
// stretch is a text of its own to the painter, and one text to everything else.
import 'dart:math' as math;
import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show HitTestTarget;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../document/nodes/line.dart';
import 'box.dart';

/// Something that lies on the page. [rect] is in the column, with the top of
/// the line it belongs to as zero; [room] is what the words leave around it.
class FlowSpot {
  const FlowSpot(this.id, this.rect, [this.room = EdgeInsets.zero]);
  final String id;
  final Rect rect;
  final EdgeInsets room;
  Rect get hole => room.inflateRect(rect);
  FlowSpot shift(Offset by) => FlowSpot(id, rect.shift(by), room);
}

/// What lies on the page, for the one who lays out the words.
abstract class FlowPieces {
  /// What belongs to [line].
  List<FlowSpot> of(Line line);

  /// What's being dragged: it's where it is, whatever the words do.
  Rect? get held;

  /// Goes up when anything about the pieces changes.
  int get version;

  /// Told where everything came to lie, each time the words were laid out.
  void placed(Map<String, Rect> all);
}

class FlowScope extends InheritedWidget {
  const FlowScope({super.key, required this.pieces, required super.child});
  final FlowPieces pieces;
  static FlowPieces? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FlowScope>()?.pieces;
  @override
  bool updateShouldNotify(FlowScope old) => old.pieces != pieces;
}

/// Constraints that also say where there can't be any words. The holes are
/// where they are for the box itself.
class FlowConstraints extends BoxConstraints {
  const FlowConstraints({
    super.minWidth,
    super.maxWidth,
    super.minHeight,
    super.maxHeight,
    this.holes = const [],
    this.left = 0,
    this.pieces,
    this.version = 0,
  });

  FlowConstraints.from(
    BoxConstraints c, {
    this.holes = const [],
    this.left = 0,
    this.pieces,
    this.version = 0,
  }) : super(
         minWidth: c.minWidth,
         maxWidth: c.maxWidth,
         minHeight: c.minHeight,
         maxHeight: c.maxHeight,
       );

  final List<Rect> holes;

  /// How far from the column's edge the box is.
  final double left;
  final FlowPieces? pieces;
  final int version;

  @override
  FlowConstraints deflate(EdgeInsetsGeometry edges) {
    final e = edges.resolve(TextDirection.ltr);
    return FlowConstraints.from(
      super.deflate(e),
      holes: [for (final h in holes) h.shift(Offset(-e.left, -e.top))],
      left: left + e.left,
      pieces: pieces,
      version: version,
    );
  }

  /// The same with a bullet in front of the words, which needs room too.
  FlowConstraints before(double bullet) => FlowConstraints.from(
    this,
    holes: [
      for (final h in holes)
        Rect.fromLTRB(h.left, h.top, h.right + bullet, h.bottom),
    ],
    left: left,
    pieces: pieces,
    version: version,
  );

  @override
  bool operator ==(Object other) =>
      other is FlowConstraints &&
      super == other &&
      other.left == left &&
      other.version == version &&
      listEquals(other.holes, holes);

  @override
  int get hashCode =>
      Object.hash(super.hashCode, left, version, Object.hashAll(holes));
}

/// A block of several lines, that knows where what belongs to them came to lie.
abstract interface class FlowHolder {
  List<FlowSpot> get flowSpots;
}

final _tall = Expando<double>();

/// Lays out lines one under the other, and hands each the holes it meets.
class FlowRun {
  FlowRun({
    required this.pieces,
    List<Rect> holes = const [],
    this.left = 0,
    this.version = 0,
  }) : _holes = [...holes];

  final FlowPieces? pieces;
  final List<Rect> _holes;
  final double left;
  final int version;

  /// Where everything is that belongs to a line of this run.
  final spots = <FlowSpot>[];

  /// [own] is what belongs to [child] itself, in the column.
  void layout(
    RenderBox child,
    BoxConstraints plain,
    Offset at, [
    List<FlowSpot> own = const [],
  ]) {
    for (final s in own) {
      final here = s.shift(Offset(-left, at.dy));
      spots.add(here);
      _holes.add(here.hole);
    }
    // Only what it meets: a hole far below moves with every letter, and the
    // line needn't know.
    var end = at.dy + (_tall[child] ?? 0), known = -1;
    for (var i = 0; i < 6; i++) {
      final near = [
        for (final h in _holes)
          if (h.bottom > at.dy + .01 && h.top < end - .01) h,
      ];
      if (near.length == known) break;
      known = near.length;
      child.layout(
        FlowConstraints.from(
          plain,
          holes: [for (final h in near) h.shift(-at)],
          left: left + at.dx,
          pieces: pieces,
          version: version,
        ),
        parentUsesSize: true,
      );
      _tall[child] = child.size.height;
      end = math.max(end, at.dy + child.size.height);
    }
    if (child case final FlowHolder h) {
      for (final s in h.flowSpots) {
        final here = s.shift(at);
        spots.add(here);
        _holes.add(here.hole);
      }
    }
  }
}

/// How far something of [size] has to go down to be clear of all [holes].
double flowClear(List<Rect> holes, Size size) {
  var top = 0.0;
  if (size.height < 1) return 0;
  for (var again = true; again;) {
    again = false;
    for (final h in holes) {
      if (h.top < top + size.height - .5 &&
          h.bottom > top + .5 &&
          h.left < size.width - 1 &&
          h.right > 1) {
        top = h.bottom;
        again = true;
      }
    }
  }
  return top;
}

/// A paragraph that makes way for what's lying on it. Without holes it's laid
/// out as [RichText] would.
class FlowText extends MultiChildRenderObjectWidget {
  FlowText({
    super.key,
    required this.text,
    required this.style,
    required this.textAlign,
    required this.textDirection,
    required this.strutStyle,
    required this.textScaler,
    this.locale,
  }) : super(children: WidgetSpan.extractFromInlineSpan(text, textScaler));

  final InlineSpan text;
  final TextStyle style;
  final TextAlign textAlign;
  final TextDirection textDirection;
  final StrutStyle strutStyle;
  final TextScaler textScaler;
  final Locale? locale;

  @override
  RenderFlowText createRenderObject(BuildContext context) => RenderFlowText(
    text,
    style,
    textAlign,
    textDirection,
    strutStyle,
    textScaler,
    locale,
  );

  @override
  void updateRenderObject(BuildContext context, RenderFlowText renderObject) =>
      renderObject.renew(
        text,
        style,
        textAlign,
        textDirection,
        strutStyle,
        textScaler,
        locale,
      );
}

/// A stretch of the paragraph that's painted in one go.
class _Stretch {
  _Stretch(this.start, this.end, this.painter);
  final int start, end;
  final TextPainter painter;
  Offset at = Offset.zero;
  Rect get rect => at & Size(painter.width, painter.height);
}

typedef _Leaf = ({int start, int end, InlineSpan span, int? child});
typedef _Row = ({_Stretch of, double top, double bottom, double left, double right});

class RenderFlowText extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, TextParentData>,
        RenderInlineChildrenContainerDefaults,
        RelayoutWhenSystemFontsChangeMixin
    implements RenderContentProxyBox {
  RenderFlowText(
    this._text,
    this._style,
    this._align,
    this._direction,
    this._strut,
    this._scaler,
    this._locale,
  );

  InlineSpan _text;
  InlineSpan get text => _text;
  TextStyle _style;
  TextAlign _align;
  TextDirection _direction;
  StrutStyle _strut;
  TextScaler _scaler;
  Locale? _locale;

  void renew(
    InlineSpan text,
    TextStyle style,
    TextAlign align,
    TextDirection direction,
    StrutStyle strut,
    TextScaler scaler,
    Locale? locale,
  ) {
    if (identical(text, _text) &&
        style == _style &&
        align == _align &&
        direction == _direction &&
        strut == _strut &&
        scaler == _scaler &&
        locale == _locale) {
      return;
    }
    _text = text;
    _style = style;
    _align = align;
    _direction = direction;
    _strut = strut;
    _scaler = scaler;
    _locale = locale;
    _leaves = null;
    _lineHeight = null;
    markNeedsLayout();
    markNeedsSemanticsUpdate();
  }

  @override
  void systemFontsDidChange() {
    super.systemFontsDidChange();
    _lineHeight = null;
    for (final s in _all) {
      s.painter.markNeedsLayout();
    }
  }

  TextPainter _painter(InlineSpan? text) => TextPainter(
    text: text,
    textAlign: _align,
    textDirection: _direction,
    textScaler: _scaler,
    strutStyle: _strut,
    locale: _locale,
  );

  double? _lineHeight;
  @override
  double get preferredLineHeight {
    if (_lineHeight != null) return _lineHeight!;
    final p = _painter(TextSpan(text: ' ', style: _style));
    _lineHeight = p.preferredLineHeight;
    p.dispose();
    return _lineHeight!;
  }

  // The text cut into the pieces that have one look, to make a stretch of.
  List<_Leaf>? _leaves;
  late String _plain;
  List<_Leaf> _flat() {
    if (_leaves case final l?) return l;
    final out = <_Leaf>[], words = StringBuffer();
    var child = 0;
    void visit(InlineSpan s, TextStyle? from) {
      final start = words.length, style = from?.merge(s.style) ?? s.style;
      if (s is TextSpan) {
        if (s.text case final String t when t.isNotEmpty) {
          words.write(t);
          out.add((
            start: start,
            end: words.length,
            span: TextSpan(
              text: t,
              style: style,
              recognizer: s.recognizer,
              mouseCursor: s.mouseCursor,
              onEnter: s.onEnter,
              onExit: s.onExit,
              semanticsLabel: s.semanticsLabel,
              locale: s.locale,
            ),
            child: null,
          ));
        }
        for (final c in s.children ?? const <InlineSpan>[]) {
          visit(c, style);
        }
      } else {
        words.write('\uFFFC');
        out.add((
          start: start,
          end: words.length,
          span: TextSpan(style: from, children: [s]),
          child: child++,
        ));
      }
    }

    visit(_text, null);
    _plain = words.toString();
    return _leaves = out;
  }

  InlineSpan _slice(int from, int to) {
    if (from == 0 && to >= _plain.length) return _text;
    return TextSpan(
      style: _text.style,
      children: [
        for (final l in _flat())
          if (l.end > from && l.start < to)
            if (l.span case TextSpan(text: final String t))
              TextSpan(
                text: t.substring(
                  math.max(0, from - l.start),
                  math.min(t.length, to - l.start),
                ),
                style: l.span.style,
                recognizer: (l.span as TextSpan).recognizer,
                mouseCursor: (l.span as TextSpan).mouseCursor,
                onEnter: (l.span as TextSpan).onEnter,
                onExit: (l.span as TextSpan).onExit,
                locale: (l.span as TextSpan).locale,
              )
            else
              l.span,
      ],
    );
  }

  List<PlaceholderDimensions> _sizes = const [];
  _Stretch _lay(int from, int to, double width) {
    final p = _painter(_slice(from, to))
      ..setPlaceholderDimensions([
        for (final l in _flat())
          if (l.child != null && l.start >= from && l.end <= to)
            _sizes[l.child!],
      ])
      ..layout(minWidth: width, maxWidth: width);
    return _Stretch(from, to, p);
  }

  /// Goes up each time the words were laid out: they may stand elsewhere
  /// without the whole having another size.
  int turn = 0;
  List<_Stretch> _all = [];
  List<_Row> _rows = [];

  void _clear() {
    for (final s in _all) {
      s.painter.dispose();
    }
    _all = [];
    _rows = [];
  }

  /// Where the first line starts: a bullet goes along with it.
  Offset get first => _all.isEmpty ? Offset.zero : _all.first.at;

  @override
  void performLayout() {
    turn++;
    final c = constraints, wide = c.maxWidth;
    _sizes = layoutInlineChildren(
      wide,
      ChildLayoutHelper.layoutChild,
      ChildLayoutHelper.getBaseline,
    );
    _clear();
    _flat();
    final holes = c is FlowConstraints
        ? [
            for (final h in c.holes)
              if (h.bottom > 0 && h.left < wide && h.right > 0) h,
          ]
        : const <Rect>[];
    if (holes.isEmpty) {
      _all = [_lay(0, _plain.length, wide)];
    } else {
      _flow(holes, wide);
    }
    var low = 0.0;
    for (final s in _all) {
      var top = s.at.dy;
      for (final m in s.painter.computeLineMetrics()) {
        _rows.add((
          of: s,
          top: top,
          bottom: top + m.height,
          left: s.at.dx,
          right: s.at.dx + s.painter.width,
        ));
        top += m.height;
      }
      low = math.max(low, s.at.dy + s.painter.height);
    }
    positionInlineChildren([
      for (final s in _all)
        for (final b in s.painter.inlinePlaceholderBoxes ?? const <TextBox>[])
          _shift(b, s.at),
    ]);
    size = c.constrain(Size(wide, low));
  }

  static TextBox _shift(TextBox b, Offset by) => TextBox.fromLTRBD(
    b.left + by.dx,
    b.top + by.dy,
    b.right + by.dx,
    b.bottom + by.dy,
    b.direction,
  );

  /// The gaps between [holes] that are wide enough for words.
  List<(double, double)> _free(
    double top,
    double bottom,
    List<Rect> holes,
    double wide,
  ) {
    var gaps = [(0.0, wide)];
    for (final h in holes) {
      if (h.top >= bottom - .5 || h.bottom <= top + .5) continue;
      gaps = [
        for (final (a, b) in gaps)
          if (h.right <= a || h.left >= b)
            (a, b)
          else ...[
            if (h.left > a) (a, h.left),
            if (h.right < b) (h.right, b),
          ],
      ];
    }
    final least = math.min(preferredLineHeight * 4.4, wide * .9);
    return [
      for (final g in gaps)
        if (g.$2 - g.$1 >= least) g,
    ];
  }

  static bool _same(List<(double, double)> a, List<(double, double)> b) =>
      listEquals(a, b);

  // A word is never cut in two just because it's next to a picture.
  static final _cuts = RegExp(r'[\s\-–—/\uFFFC\u2E80-\uFFFF]');
  bool _torn(int at) =>
      at > 0 &&
      at < _plain.length &&
      !_cuts.hasMatch(_plain[at - 1]) &&
      !_cuts.hasMatch(_plain[at]);

  /// Up to where the first lines of [s] go, one after the other.
  List<int> _ends(_Stretch s, int count) {
    final out = <int>[], all = s.end - s.start;
    var at = 0;
    for (var i = 0; i < count && at < all; i++) {
      var end = s.painter.getLineBoundary(TextPosition(offset: at)).end;
      if (end <= at) end = at + 1;
      while (end < all && _plain[s.start + end] == ' ') {
        end++;
      }
      out.add(s.start + (at = end));
    }
    return out;
  }

  void _flow(List<Rect> holes, double wide) {
    final total = _plain.length, line = preferredLineHeight;
    var start = 0, y = 0.0, need = line;

    // Goes down to where the next of what's beside it ends.
    void down() {
      final ends = [
        for (final h in holes)
          if (h.top < y + need && h.bottom > y + .5) h.bottom,
      ];
      y = ends.isEmpty ? y + need : ends.reduce(math.min);
      need = line;
    }

    if (total == 0) {
      var free = _free(y, y + need, holes, wide);
      while (free.isEmpty) {
        down();
        free = _free(y, y + need, holes, wide);
      }
      final (a, b) = free.first;
      _all.add(_lay(0, 0, b - a)..at = Offset(a, y));
      return;
    }

    for (var guard = 0; start < total && guard < 4000; guard++) {
      final free = _free(y, y + need, holes, wide);
      if (free.isEmpty) {
        down();
        continue;
      }
      if (free.length == 1) {
        final (a, b) = free.single;
        // No more of the text than what fits until something changes.
        var next = double.infinity;
        for (final h in holes) {
          if (h.top > y) next = math.min(next, h.top);
          if (h.bottom > y) next = math.min(next, h.bottom);
        }
        var most = total;
        if (next.isFinite) {
          final lines = (next - y) / line + 3;
          most = math.min(total, start + (lines * (b - a) / (line * .16)).ceil() + 60);
        }
        final s = _lay(start, most, b - a), rows = s.painter.computeLineMetrics();
        var top = y, take = 0;
        for (final m in rows) {
          if (!_same(_free(top, top + m.height, holes, wide), free)) break;
          top += m.height;
          take++;
        }
        if (take == 0) {
          s.painter.dispose();
          final tall = rows.isEmpty ? need : rows.first.height;
          // It's higher than was thought, and meets something else.
          tall > need + .01 ? need = tall : down();
          continue;
        }
        need = line;
        if (take == rows.length && most == total) {
          _all.add(s..at = Offset(a, y));
          return;
        }
        if (take == rows.length) take = math.max(1, take - 1);
        final ends = _ends(s, take);
        s.painter.dispose();
        var end = ends.last;
        if (b - a < wide - 1) {
          final torn = ends.indexWhere(_torn);
          if (torn == 0) {
            down();
            continue;
          }
          if (torn > 0) end = ends[torn - 1];
        }
        final kept = _lay(start, end, b - a)..at = Offset(a, y);
        _all.add(kept);
        y += kept.painter.height;
        start = end;
        continue;
      }
      // Words on both sides: one line at a time, straight across.
      final row = <_Stretch>[];
      var from = start, tall = 0.0, up = 0.0;
      for (final (a, b) in free) {
        if (from >= total) break;
        final s = _lay(from, math.min(total, from + ((b - a) / (line * .16)).ceil() + 60), b - a);
        final end = _ends(s, 1).last;
        s.painter.dispose();
        if (_torn(end)) continue;
        final one = _lay(from, end, b - a)..at = Offset(a, y);
        final m = one.painter.computeLineMetrics().first;
        tall = math.max(tall, one.painter.height);
        up = math.max(up, m.baseline);
        row.add(one);
        from = end;
      }
      if (row.isEmpty) {
        down();
        continue;
      }
      if (tall > need + .01 && !_same(_free(y, y + tall, holes, wide), free)) {
        for (final s in row) {
          s.painter.dispose();
        }
        need = tall;
        continue;
      }
      for (final s in row) {
        s.at += Offset(0, up - s.painter.computeLineMetrics().first.baseline);
      }
      _all.addAll(row);
      y += tall;
      start = from;
      need = line;
    }
    if (start < total) _all.add(_lay(start, total, wide)..at = Offset(0, y));
  }

  _Stretch _of(TextPosition p) {
    for (final s in _all) {
      if (p.offset < s.end) return s;
      if (p.offset == s.end && p.affinity == TextAffinity.upstream) return s;
    }
    return _all.last;
  }

  TextPosition _in(_Stretch s, TextPosition p) => TextPosition(
    offset: (p.offset - s.start).clamp(0, s.end - s.start),
    affinity: p.affinity,
  );

  @override
  Offset getOffsetForCaret(TextPosition position, Rect caretPrototype) {
    final s = _of(position);
    return s.at + s.painter.getOffsetForCaret(_in(s, position), caretPrototype);
  }

  @override
  double? getFullHeightForCaret(TextPosition position) {
    final s = _of(position);
    return s.painter.getFullHeightForCaret(_in(s, position), Rect.zero);
  }

  _Row _rowAt(Offset o) {
    var best = _rows.first, far = double.infinity;
    for (final r in _rows) {
      final dy = o.dy < r.top ? r.top - o.dy : o.dy >= r.bottom ? o.dy - r.bottom + .01 : 0.0;
      final dx = o.dx < r.left ? r.left - o.dx : o.dx > r.right ? o.dx - r.right : 0.0;
      final d = dy * 10000 + dx;
      if (d < far) (best, far) = (r, d);
    }
    return best;
  }

  TextPosition _on(_Row r, double x) {
    final s = r.of, y = (r.top + r.bottom) / 2;
    final p = s.painter.getPositionForOffset(Offset(x, y) - s.at);
    // The end of a stretch is the end of a line, not the start of the next.
    return p.offset + s.start == s.end && s != _all.last && p.offset > 0
        ? TextPosition(offset: s.end, affinity: TextAffinity.upstream)
        : TextPosition(offset: p.offset + s.start, affinity: p.affinity);
  }

  @override
  TextPosition getPositionForOffset(Offset offset) => _rows.isEmpty
      ? const TextPosition(offset: 0)
      : _on(_rowAt(offset), offset.dx);

  /// One line up or down from [position]; null past the first and the last.
  TextPosition? step(TextPosition position, {required bool up}) {
    if (_rows.isEmpty) return null;
    final at = getOffsetForCaret(position, Rect.zero);
    final here = _rowAt(at + Offset(0, (getFullHeightForCaret(position) ?? 2) / 2));
    _Row? best;
    var far = double.infinity;
    for (final r in _rows) {
      if (up ? r.bottom > here.top + 1 : r.top < here.bottom - 1) continue;
      final dy = up ? here.top - r.bottom : r.top - here.bottom;
      final dx = at.dx < r.left ? r.left - at.dx : at.dx > r.right ? at.dx - r.right : 0.0;
      final d = dy * 10000 + dx;
      if (d < far) (best, far) = (r, d);
    }
    return best == null ? null : _on(best, at.dx);
  }

  @override
  TextRange getWordBoundary(TextPosition position) {
    final s = _of(position), r = s.painter.getWordBoundary(_in(s, position));
    return TextRange(start: r.start + s.start, end: r.end + s.start);
  }

  @override
  List<TextBox> getBoxesForSelection(
    TextSelection textSelection, {
    BoxHeightStyle boxHeightStyle = BoxHeightStyle.max,
  }) {
    final out = <TextBox>[];
    for (final s in _all) {
      final from = math.max(textSelection.start, s.start), to = math.min(textSelection.end, s.end);
      if (from > to || (from == to && !textSelection.isCollapsed)) continue;
      for (final b in s.painter.getBoxesForSelection(
        TextSelection(baseOffset: from - s.start, extentOffset: to - s.start),
        boxHeightStyle: boxHeightStyle,
      )) {
        out.add(_shift(b, s.at));
      }
      if (textSelection.isCollapsed) break;
    }
    // Something without a width of its own still has a place.
    if (out.isEmpty && !textSelection.isCollapsed) {
      final p = TextPosition(offset: textSelection.start), at = getOffsetForCaret(p, Rect.zero);
      out.add(TextBox.fromLTRBD(at.dx, at.dy, at.dx, at.dy + (getFullHeightForCaret(p) ?? preferredLineHeight), _direction));
    }
    return out;
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      _all.isEmpty ? null : _all.first.at.dy + _all.first.painter.computeDistanceToActualBaseline(baseline);

  @override
  double computeMinIntrinsicWidth(double height) => _measure((p) => p.minIntrinsicWidth);
  @override
  double computeMaxIntrinsicWidth(double height) => _measure((p) => p.maxIntrinsicWidth);
  @override
  double computeMinIntrinsicHeight(double width) => _measure((p) => p.height, width);
  @override
  double computeMaxIntrinsicHeight(double width) => _measure((p) => p.height, width);

  double _measure(double Function(TextPainter p) f, [double width = double.infinity]) {
    _flat();
    final had = _sizes;
    _sizes = layoutInlineChildren(width, ChildLayoutHelper.dryLayoutChild, ChildLayoutHelper.getDryBaseline);
    final p = _painter(_text)
      ..setPlaceholderDimensions(_sizes)
      ..layout(maxWidth: width);
    _sizes = had;
    final got = f(p);
    p.dispose();
    return got;
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) => defaultApplyPaintTransform(child, transform);

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final s in _all) {
      s.painter.paint(context.canvas, offset + s.at);
    }
    paintInlineChildren(context, offset);
  }

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (hitTestInlineChildren(result, position)) return true;
    for (final s in _all) {
      if (!s.rect.contains(position)) continue;
      final p = position - s.at, g = s.painter.getClosestGlyphForOffset(p);
      if (g == null || !g.graphemeClusterLayoutBounds.contains(p)) continue;
      final span = s.painter.text!.getSpanForPosition(TextPosition(offset: g.graphemeClusterCodeUnitRange.start));
      if (span is HitTestTarget) {
        result.add(HitTestEntry(span as HitTestTarget));
        return true;
      }
    }
    return false;
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    final said = _text.toPlainText(includePlaceholders: false);
    if (said.trim().isEmpty) return;
    config
      ..label = said
      ..textDirection = _direction;
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }
}

/// A tab as wide as a tab: by itself the engine draws one like a space. Only
/// what's drawn changes, every letter keeps its place.
InlineSpan tabbed(InlineSpan span, [double size = 16]) {
  if (span is! TextSpan || !span.toPlainText(includePlaceholders: false).contains('\t')) return span;
  final own = span.style?.fontSize ?? size, text = span.text;
  final wide = (span.style ?? const TextStyle()).copyWith(letterSpacing: own * 1.8, decoration: TextDecoration.none);
  return TextSpan(
    style: span.style,
    recognizer: span.recognizer,
    mouseCursor: span.mouseCursor,
    text: text == null || !text.contains('\t') ? text : null,
    children: [
      if (text != null && text.contains('\t'))
        for (final m in RegExp('\t+|[^\t]+').allMatches(text)) TextSpan(text: m[0], recognizer: span.recognizer, mouseCursor: span.recognizer == null ? null : span.mouseCursor, style: m[0]!.startsWith('\t') ? wide : null),
      for (final c in span.children ?? const <InlineSpan>[]) tabbed(c, own),
    ],
  );
}
