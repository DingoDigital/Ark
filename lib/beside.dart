import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'look.dart';

/// Text in one column that never breaks off, and notes beside the lines
/// they're on. Where two notes want the same place, the later one moves down.
class Beside extends MultiChildRenderObjectWidget {
  Beside({super.key, required List<Widget> text, required List<({int at, String? name, Widget note})> notes, this.style})
      : lines = text.length,
        at = [for (final n in notes) n.at],
        names = [for (final n in notes) n.name],
        super(children: [...text, for (final n in notes) n.note]);

  /// How many of the children are text; the rest are notes, each beside the
  /// line [at] says.
  final int lines;
  final List<int> at;

  /// Shown by a note that couldn't stay with its line.
  final List<String?> names;
  final TextStyle? style;

  @override
  RenderBeside createRenderObject(BuildContext context) => RenderBeside(lines, at, names, style ?? TextStyle(fontFamily: round, fontSize: 14, fontWeight: FontWeight.w800, color: Look.of(context).accent));
  @override
  void updateRenderObject(BuildContext context, RenderBeside renderObject) => renderObject.set(lines, at, names, style ?? TextStyle(fontFamily: round, fontSize: 14, fontWeight: FontWeight.w800, color: Look.of(context).accent));
}

class _Data extends ContainerBoxParentData<RenderBox> {}

class RenderBeside extends RenderBox with ContainerRenderObjectMixin<RenderBox, _Data>, RenderBoxContainerDefaultsMixin<RenderBox, _Data> {
  RenderBeside(this._lines, this._at, this._names, this._style);
  static const gap = 28.0;
  int _lines;
  List<int> _at;
  List<String?> _names;
  TextStyle _style;
  final _moved = <(Offset, TextPainter)>[];

  void set(int lines, List<int> at, List<String?> names, TextStyle style) {
    if (lines == _lines && listEquals(at, _at) && listEquals(names, _names) && style == _style) return;
    _lines = lines;
    _at = at;
    _names = names;
    _style = style;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) => child.parentData is _Data ? null : child.parentData = _Data();

  @override
  void performLayout() {
    final w = constraints.maxWidth, text = ((w - gap) * .55).floorToDouble(), side = w - gap - text, tops = <double>[];
    _drop();
    var y = 0.0, c = firstChild;
    for (var i = 0; i < _lines && c != null; i++) {
      c.layout(BoxConstraints.tightFor(width: text), parentUsesSize: true);
      final d = c.parentData! as _Data..offset = Offset(0, y);
      tops.add(y);
      y += c.size.height;
      c = d.nextSibling;
    }
    var free = 0.0;
    for (var i = 0; c != null; i++) {
      c.layout(BoxConstraints.tightFor(width: side), parentUsesSize: true);
      final wants = tops[_at[i]] + 4, top = max(wants, free), d = c.parentData! as _Data..offset = Offset(text + gap, top);
      if (top - wants > 24 && c.size.height > 0) {
        if (_names[i] case final name?) {
          final p = TextPainter(text: TextSpan(text: name, style: _style), textDirection: TextDirection.ltr, maxLines: 1)..layout();
          _moved.add((Offset(text + gap - 5 - p.width, top + 9), p));
        }
      }
      free = max(free, top + c.size.height);
      c = d.nextSibling;
    }
    size = constraints.constrain(Size(w, max(y, free)));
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
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final (at, p) in _moved) {
      p.paint(context.canvas, offset + at);
    }
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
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
