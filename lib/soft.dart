import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_quill/flutter_quill.dart' show RenderFlowText;

import 'look.dart';

/// A reference in running words lies on a soft bubble. The words themselves
/// keep their place: it takes no room, whether they're read or written.

Color softColour(Look look) => look.accent.withValues(alpha: look.dark ? .2 : .13);

/// [boxes] as the words are laid out, letter by letter or bit by bit: one
/// bubble a line.
void paintSoft(Canvas canvas, Iterable<Rect> boxes, Color colour) {
  final lines = <Rect>[];
  for (final r in boxes) {
    if (r.width <= 0) continue;
    if (lines.isNotEmpty && (lines.last.center.dy - r.center.dy).abs() < r.height / 2) {
      lines.last = lines.last.expandToInclude(r);
    } else {
      lines.add(r);
    }
  }
  final paint = Paint()..color = colour;
  for (final (i, r) in lines.indexed) {
    final h = r.height * .07, first = i == 0, last = i == lines.length - 1, round = Radius.circular(r.height * .32), flat = Radius.circular(r.height * .1);
    canvas.drawRRect(
      RRect.fromRectAndCorners(Rect.fromLTRB(r.left - 2.5, r.top + h, r.right + 2.5, r.bottom - h), topLeft: first ? round : flat, bottomLeft: first ? round : flat, topRight: last ? round : flat, bottomRight: last ? round : flat),
      paint,
    );
  }
}

List<Rect> boxesOf(RenderObject? words, int from, int to) {
  final s = TextSelection(baseOffset: from, extentOffset: to);
  return [for (final b in switch (words) { final RenderParagraph p => p.getBoxesForSelection(s), final RenderFlowText t => t.getBoxesForSelection(s, boxHeightStyle: BoxHeightStyle.tight), _ => const <TextBox>[] }) b.toRect()];
}

/// Puts the bubbles behind letters [at] of the words in [child].
class Soft extends SingleChildRenderObjectWidget {
  const Soft({super.key, required this.at, required this.colour, super.child});
  final List<(int, int)> at;
  final Color colour;

  static Widget behind(BuildContext context, List<(int, int)> at, Widget words) => at.isEmpty ? words : Soft(at: at, colour: softColour(Look.of(context)), child: words);
  @override
  RenderSoft createRenderObject(BuildContext context) => RenderSoft(at, colour);
  @override
  void updateRenderObject(BuildContext context, RenderSoft renderObject) => renderObject
    ..at = at
    ..colour = colour
    ..markNeedsPaint();
}

class RenderSoft extends RenderProxyBox {
  RenderSoft(this.at, this.colour);
  List<(int, int)> at;
  Color colour;

  static RenderObject? _words(RenderObject o) {
    if (o is RenderParagraph || o is RenderFlowText) return o;
    RenderObject? got;
    o.visitChildren((c) => got ??= _words(c));
    return got;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_words(this) case final RenderBox w when w.hasSize) {
      final by = offset + (MatrixUtils.getAsTranslation(w.getTransformTo(this)) ?? Offset.zero);
      for (final (a, b) in at) {
        paintSoft(context.canvas, boxesOf(w, a, b).map((r) => r.shift(by)), colour);
      }
    }
    super.paint(context, offset);
  }
}
