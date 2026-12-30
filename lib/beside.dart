import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'look.dart';
import 'motion.dart';

/// Text in one column that never breaks off, and notes beside the lines
/// they're on. Where two notes want the same place, the later one moves down.
///
/// Read, it's one field: text and notes scroll as one, and where the notes go
/// on after the last line, the text waits at its end. While a note is written
/// ([apart]) each side scrolls by itself, by [scroll] and [side].
class Beside extends StatelessWidget {
  const Beside({super.key, required this.text, required this.notes, required this.scroll, required this.side, required this.view, this.apart = false, this.joining = false, this.from = 0, this.part = .55, this.pair, this.bar, this.low = false});
  final List<Widget> text;

  /// Each beside the line [at] says; its name is shown when it couldn't stay
  /// with that line.
  final List<({int at, String? name, Widget note})> notes;
  final ScrollController scroll;
  final SideController side;

  /// How much of it can be seen at once.
  final double view;
  final bool apart;

  /// On the way back to one field: the notes may then go anywhere in it.
  final bool joining;

  /// Where the notes stood when they came apart: that far they can always go.
  final double from;

  /// How much of the width the text has.
  final double part;
  final GlobalKey? pair;

  /// Stands over the notes while they're apart, or under them if [low]. The
  /// text beside it keeps all of its height.
  final Widget? bar;
  final bool low;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontFamily: round, fontSize: 14, fontWeight: FontWeight.w800, color: Look.of(context).accent);
    return _Field(
      key: pair,
      scroll: scroll,
      view: view,
      apart: apart,
      part: part,
      low: low,
      children: [
        ...text,
        KeyedSubtree(key: const ValueKey('bar'), child: bar ?? const SizedBox.shrink()),
        ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false, overscroll: false),
          // At the end of the notes the wheel doesn't go on with the text.
          child: Listener(
            onPointerSignal: (e) => apart && e is PointerScrollEvent ? GestureBinding.instance.pointerSignalResolver.register(e, (_) {}) : null,
            child: Scrollable(
              controller: side,
              physics: apart ? const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()) : const NeverScrollableScrollPhysics(),
              viewportBuilder: (_, offset) => _Notes(offset: offset as ScrollPosition, joining: joining, from: from, at: [for (final n in notes) n.at], names: [for (final n in notes) n.name], style: style, children: [for (final n in notes) n.note]),
            ),
          ),
        ),
      ],
    );
  }
}

/// Where the notes are while they're apart from the text.
class SideController extends GlideController {
  SideController() : super(keepScrollOffset: false);

  /// For notes that weren't there before.
  double start = 0;
  @override
  double get initialScrollOffset => start;
}

/// What the notes are told: where each line of the text begins.
class _Places extends BoxConstraints {
  const _Places(double width, this.tops, this.text, this.view, this.apart) : super.tightFor(width: width);
  final List<double> tops;
  final double text, view;
  final bool apart;
  @override
  bool operator ==(Object other) => other is _Places && other.maxWidth == maxWidth && other.text == text && other.view == view && other.apart == apart && listEquals(other.tops, tops);
  @override
  int get hashCode => Object.hash(maxWidth, text, view, apart, tops.length);
}

class _Data extends ContainerBoxParentData<RenderBox> {}

class _Field extends MultiChildRenderObjectWidget {
  const _Field({super.key, required this.scroll, required this.view, required this.apart, required this.part, required this.low, required super.children});
  final ScrollController scroll;
  final double view, part;
  final bool apart, low;
  @override
  RenderBeside createRenderObject(BuildContext context) => RenderBeside(scroll, view, part, apart, low);
  @override
  void updateRenderObject(BuildContext context, RenderBeside renderObject) => renderObject.set(scroll, view, part, apart, low);
}

class RenderBeside extends RenderBox with ContainerRenderObjectMixin<RenderBox, _Data>, RenderBoxContainerDefaultsMixin<RenderBox, _Data> {
  RenderBeside(this._scroll, this._view, this._part, this._apart, this._low);
  static const gap = 28.0, over = 4.0, under = 40.0;
  ScrollController _scroll;
  double _view, _part, _text = 0;
  bool _apart, _low;

  void set(ScrollController scroll, double view, double part, bool apart, bool low) {
    if (scroll != _scroll) {
      if (attached) {
        _scroll.removeListener(_moved);
        scroll.addListener(_moved);
      }
      _scroll = scroll;
    }
    if (view == _view && part == _part && apart == _apart && low == _low) return;
    _low = low;
    _view = view;
    _part = part;
    _apart = apart;
    markNeedsLayout();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scroll.addListener(_moved);
  }

  @override
  void detach() {
    _scroll.removeListener(_moved);
    super.detach();
  }

  void _moved() {
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  double get _off => _scroll.hasClients ? _scroll.offset : 0;

  /// How far the text can scroll, and how far the whole field can.
  double get textMost => max(0, _text - _view);
  double get most => max(0, max(_text, (_notes?.end ?? 0)) - _view);

  /// How far the text was held back at its end.
  double get held => _apart ? 0 : max(0, _off - textMost);
  _RenderNotes? get _notes {
    RenderObject? o = lastChild;
    while (o != null && o is! _RenderNotes) {
      RenderObject? next;
      o.visitChildren((c) => next ??= c);
      o = next;
    }
    return o as _RenderNotes?;
  }

  RenderBox get _bar => childBefore(lastChild!)!;
  Offset _at(RenderBox c) {
    final o = (c.parentData! as _Data).offset;
    return c == lastChild || c == _bar ? o.translate(0, _apart ? _off : 0) : o.translate(0, held);
  }

  @override
  void setupParentData(RenderBox child) => child.parentData is _Data ? null : child.parentData = _Data();

  @override
  void performLayout() {
    final w = constraints.maxWidth, text = ((w - gap) * _part).floorToDouble(), tops = <double>[];
    var y = over, c = firstChild;
    final bar = _bar;
    while (c != null && c != bar) {
      c.layout(BoxConstraints.tightFor(width: text), parentUsesSize: true);
      final d = c.parentData! as _Data..offset = Offset(0, y);
      tops.add(y);
      y += c.size.height;
      c = d.nextSibling;
    }
    _text = y + under;
    bar.layout(BoxConstraints(minWidth: w - gap - text, maxWidth: w - gap - text), parentUsesSize: true);
    final taken = _apart ? bar.size.height : 0.0, notes = lastChild!;
    (bar.parentData! as _Data).offset = Offset(text + gap, _low ? _view - taken : 0);
    notes.layout(_Places(w - gap - text, tops, _text, _view - taken, _apart), parentUsesSize: true);
    (notes.parentData! as _Data).offset = Offset(text + gap, _low ? 0 : taken);
    size = constraints.constrain(Size(w, max(_view, _apart ? _text : max(_text, notes.size.height))));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (var c = firstChild; c != null; c = childAfter(c)) {
      context.paintChild(c, offset + _at(c));
    }
  }

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    final o = _at(child as RenderBox);
    transform.translateByDouble(o.dx, o.dy, 0, 1);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (var c = lastChild; c != null; c = childBefore(c)) {
      final child = c;
      if (result.addWithPaintOffset(offset: _at(c), position: position, hitTest: (r, p) => child.hitTest(r, position: p))) return true;
    }
    return false;
  }
}

class _Notes extends MultiChildRenderObjectWidget {
  const _Notes({required this.offset, required this.joining, required this.from, required this.at, required this.names, required this.style, required super.children});
  final ScrollPosition offset;
  final bool joining;
  final double from;
  final List<int> at;
  final List<String?> names;
  final TextStyle style;
  @override
  _RenderNotes createRenderObject(BuildContext context) => _RenderNotes(offset, joining, from, at, names, style);
  @override
  void updateRenderObject(BuildContext context, _RenderNotes renderObject) => renderObject.set(offset, joining, from, at, names, style);
}

/// The notes: in the field at their lines, or apart in a window of their own.
class _RenderNotes extends RenderBox with ContainerRenderObjectMixin<RenderBox, _Data>, RenderBoxContainerDefaultsMixin<RenderBox, _Data> implements RenderAbstractViewport {
  _RenderNotes(this._offset, this._joining, this._from, this._at, this._names, this._style);
  ScrollPosition _offset;
  bool _joining, _apart = false;
  double _from, _view = 0;
  List<int> _at;
  List<String?> _names;
  TextStyle _style;
  final _moved = <(Offset, TextPainter)>[];
  final _clip = LayerHandle<ClipRectLayer>();

  /// Where the last note ends.
  double end = 0;

  void set(ScrollPosition offset, bool joining, double from, List<int> at, List<String?> names, TextStyle style) {
    if (offset != _offset) {
      if (attached) {
        _offset.removeListener(_scrolled);
        offset.addListener(_scrolled);
      }
      _offset = offset;
      markNeedsLayout();
    }
    if (joining == _joining && from == _from && listEquals(at, _at) && listEquals(names, _names) && style == _style) return;
    _joining = joining;
    _from = from;
    _at = at;
    _names = names;
    _style = style;
    markNeedsLayout();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _offset.addListener(_scrolled);
  }

  @override
  void detach() {
    _offset.removeListener(_scrolled);
    super.detach();
  }

  void _scrolled() {
    if (!_apart) return;
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  double get _by => _apart && _offset.hasPixels ? _offset.pixels : 0;

  @override
  bool get isRepaintBoundary => true;

  @override
  void setupParentData(RenderBox child) => child.parentData is _Data ? null : child.parentData = _Data();

  @override
  void performLayout() {
    final places = constraints as _Places, tops = places.tops;
    _view = places.view;
    _apart = places.apart;
    _drop();
    var free = 0.0, first = double.infinity, c = firstChild;
    for (var i = 0; c != null; i++) {
      c.layout(BoxConstraints.tightFor(width: places.maxWidth), parentUsesSize: true);
      final wants = tops[_at[i]] + 4, top = max(wants, free), d = c.parentData! as _Data..offset = Offset(0, top);
      if (c.size.height > 0) first = min(first, top);
      if (top - wants > 24 && c.size.height > 0) {
        if (_names[i] case final name?) {
          final p = TextPainter(text: TextSpan(text: name, style: _style), textDirection: TextDirection.ltr, maxLines: 1)..layout();
          _moved.add((Offset(-5 - p.width, top + 9), p));
        }
      }
      free = max(free, top + c.size.height);
      c = d.nextSibling;
    }
    // While one is written there's room after the last, so its lines can go up.
    end = free == 0 ? 0 : free + (_apart && !_joining ? max(RenderBeside.under, _view * .45) : RenderBeside.under);
    size = constraints.constrain(Size(places.maxWidth, _apart ? _view : end));
    final all = max(0.0, max(end, places.text) - _view);
    _offset.applyViewportDimension(_view);
    // By themselves the notes go from the first to the last, and no further.
    _apart && !_joining ? _offset.applyContentDimensions(max(0, min(first - 12, _from)), max(0, max(end - _view, _from))) : _offset.applyContentDimensions(0, all);
  }

  void _drop() {
    for (final (_, p) in _moved) {
      p.dispose();
    }
    _moved.clear();
  }

  @override
  void dispose() {
    _drop();
    _clip.layer = null;
    super.dispose();
  }

  void _paint(PaintingContext context, Offset offset) {
    final o = offset.translate(0, -_by);
    for (final (at, p) in _moved) {
      p.paint(context.canvas, o + at);
    }
    defaultPaint(context, o);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_apart) {
      _clip.layer = null;
      return _paint(context, offset);
    }
    _clip.layer = context.pushClipRect(needsCompositing, offset, Rect.fromLTRB(-RenderBeside.gap, 0, size.width + RenderBeside.gap, size.height), _paint, oldLayer: _clip.layer);
  }

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    final o = (child.parentData! as _Data).offset;
    transform.translateByDouble(o.dx, o.dy - _by, 0, 1);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position.translate(0, _by));

  @override
  RevealedOffset getOffsetToReveal(RenderObject target, double alignment, {Rect? rect, Axis? axis}) {
    final r = MatrixUtils.transformRect(target.getTransformTo(this), rect ?? target.paintBounds).translate(0, _by), to = r.top - (_view - r.height) * alignment;
    return RevealedOffset(offset: to, rect: r.translate(0, -to));
  }

  /// Keeps the cursor on the screen without a move of the text.
  @override
  void showOnScreen({RenderObject? descendant, Rect? rect, Duration duration = Duration.zero, Curve curve = Curves.ease}) {
    if (!_apart || descendant == null) return super.showOnScreen(descendant: descendant, rect: rect, duration: duration, curve: curve);
    final r = MatrixUtils.transformRect(descendant.getTransformTo(this), rect ?? descendant.paintBounds);
    final by = r.top < 0 ? r.top : r.bottom > _view ? min(r.bottom - _view, r.top) : 0.0;
    if (by == 0) return;
    final to = (_offset.pixels + by).clamp(_offset.minScrollExtent, _offset.maxScrollExtent);
    duration == Duration.zero ? _offset.jumpTo(to) : _offset.animateTo(to, duration: duration, curve: curve);
  }
}

/// Shows at most [most] of what's in it, and an arrow for the rest.
class Fold extends StatelessWidget {
  const Fold({super.key, required this.child, required this.open, required this.onTurn, required this.colour, this.most = 150});
  final Widget child;
  final bool open;
  final VoidCallback onTurn;

  /// What it stands on: the last line fades into it.
  final Color colour;
  final double most;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return _Folded(open: open, most: most, colour: colour, children: [
      child,
      Semantics(
        button: true,
        label: open ? 'Show less of this note' : 'Show the whole note',
        excludeSemantics: true,
        onTap: onTurn,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTurn,
          child: SizedBox(height: 32, child: Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 26, color: look.ink.withValues(alpha: .75))),
        ),
      ),
    ]);
  }
}

class _Folded extends MultiChildRenderObjectWidget {
  const _Folded({required this.open, required this.most, required this.colour, required super.children});
  final bool open;
  final double most;
  final Color colour;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFolded(open, most, colour);
  @override
  void updateRenderObject(BuildContext context, _RenderFolded renderObject) => renderObject.set(open, most, colour);
}

class _RenderFolded extends RenderBox with ContainerRenderObjectMixin<RenderBox, _Data>, RenderBoxContainerDefaultsMixin<RenderBox, _Data> {
  _RenderFolded(this._open, this._most, this._colour);
  bool _open;
  double _most;
  Color _colour;
  bool _long = false;
  double _shown = 0;
  final _clip = LayerHandle<ClipRectLayer>();

  void set(bool open, double most, Color colour) {
    if (open == _open && most == _most && colour == _colour) return;
    _open = open;
    _most = most;
    _colour = colour;
    markNeedsLayout();
    markNeedsSemanticsUpdate();
  }

  @override
  void setupParentData(RenderBox child) => child.parentData is _Data ? null : child.parentData = _Data();

  @override
  void performLayout() {
    final words = firstChild!, arrow = lastChild!, c = BoxConstraints.tightFor(width: constraints.maxWidth);
    words.layout(c, parentUsesSize: true);
    arrow.layout(c, parentUsesSize: true);
    // An arrow for one more line would take as much room as the line.
    _long = words.size.height > _most + arrow.size.height + 12;
    _shown = _long && !_open ? _most : words.size.height;
    (arrow.parentData! as _Data).offset = Offset(0, _shown);
    size = constraints.constrain(Size(constraints.maxWidth, _shown + (_long ? arrow.size.height : 0)));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_long || _open) {
      _clip.layer = null;
      context.paintChild(firstChild!, offset);
    } else {
      _clip.layer = context.pushClipRect(needsCompositing, offset, Offset.zero & Size(size.width, _shown), (c, o) => c.paintChild(firstChild!, o), oldLayer: _clip.layer);
      final r = Rect.fromLTWH(offset.dx, offset.dy + _shown - 34, size.width, 34);
      context.canvas.drawRect(r, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_colour.withValues(alpha: 0), _colour]).createShader(r));
    }
    if (_long) context.paintChild(lastChild!, offset + (lastChild!.parentData! as _Data).offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_long && position.dy >= _shown) return result.addWithPaintOffset(offset: Offset(0, _shown), position: position, hitTest: (r, p) => lastChild!.hitTest(r, position: p));
    return firstChild!.hitTest(result, position: position);
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    visitor(firstChild!);
    if (_long) visitor(lastChild!);
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }
}
