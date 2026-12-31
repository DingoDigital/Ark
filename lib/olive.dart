import 'dart:math';

import 'package:flutter/material.dart';

import 'motion.dart';

/// Ark's own sign: the olive leaf the dove brought back, as a branch. White and
/// see-through, for on a coloured tile. Once on a screen, not more.
class Olive extends StatelessWidget {
  const Olive({super.key, required this.size});
  final Size size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        // It grows once, leaf after leaf.
        child: TweenAnimationBuilder(
          tween: Tween(begin: still(context) ? 1.0 : 0.0, end: 1.0),
          duration: const Duration(milliseconds: 1300),
          builder: (context, t, _) => CustomPaint(size: size, painter: _Branch(t)),
        ),
      );
}

class _Branch extends CustomPainter {
  _Branch(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on 120 by 80, rising from the lower right to the upper left.
    canvas.scale(size.width / 120, size.height / 80);
    final stem = Path()
      ..moveTo(122, 78)
      ..cubicTo(98, 74, 62, 62, 26, 18);
    final m = stem.computeMetrics().first, grown = Curves.easeOut.transform((t / .7).clamp(0, 1));
    final ink = Paint()..color = Colors.white.withValues(alpha: .3);
    canvas.drawPath(
        m.extractPath(0, m.length * grown),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.8
          ..color = Colors.white.withValues(alpha: .34));
    // Where each leaf stands, how far it leans out, and how long it is.
    for (final (at, lean, long) in const [
      (.16, .72, 25.0), (.24, -.78, 27.0), (.36, .7, 28.0), (.44, -.74, 29.0), (.56, .66, 28.0), (.64, -.7, 27.0), (.76, .6, 25.0), (.83, -.62, 23.0), (.93, .42, 20.0), (1.0, -.12, 20.0), //
    ]) {
      final come = Curves.easeOutCubic.transform(((t - at * .55) / .45).clamp(0, 1));
      if (come == 0) continue;
      final on = m.getTangentForOffset(m.length * at)!, l = long * come, w = l * .15;
      canvas
        ..save()
        ..translate(on.position.dx, on.position.dy)
        ..rotate(atan2(on.vector.dy, on.vector.dx) + lean);
      // Narrow, widest past the middle, with a point.
      canvas.drawPath(
          Path()
            ..moveTo(1.5, 0)
            ..cubicTo(l * .3, -w * 1.25, l * .72, -w * 1.2, l, 0)
            ..cubicTo(l * .72, w * 1.05, l * .3, w * 1.1, 1.5, 0),
          ink);
      canvas.restore();
    }
    for (final (at, side) in const [(.3, 1.0), (.5, -1.0), (.7, 1.0)]) {
      final come = Curves.easeOutBack.transform(((t - .55 - at * .2) / .3).clamp(0, 1));
      if (come <= 0) continue;
      final on = m.getTangentForOffset(m.length * at)!, out = Offset(-on.vector.dy, on.vector.dx) * 7.5 * side;
      canvas
        ..save()
        ..translate(on.position.dx + out.dx, on.position.dy + out.dy)
        ..rotate(atan2(out.dy, out.dx));
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: 9 * come, height: 6.6 * come), Paint()..color = Colors.white.withValues(alpha: .46));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Branch old) => old.t != t;
}
