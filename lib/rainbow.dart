import 'dart:math';

import 'package:flutter/material.dart';

import 'look.dart';
import 'motion.dart';

/// Ark's own sign: the rainbow after the flood, in the six colours of JW
/// Library's highlighter. Used once or twice on a screen, not more.
class Rainbow extends StatelessWidget {
  const Rainbow({super.key, required this.size, this.faint = false});
  final double size;

  /// White and see-through, for on purple.
  final bool faint;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        // It comes up once, band after band.
        child: TweenAnimationBuilder(
          tween: Tween(begin: still(context) ? 1.0 : 0.0, end: 1.0),
          duration: const Duration(milliseconds: 1100),
          builder: (context, t, _) => CustomPaint(size: Size(size, size / 2), painter: _Arcs(faint, Look.of(context), t)),
        ),
      );
}

class _Arcs extends CustomPainter {
  _Arcs(this.faint, this.look, this.t);
  final double t;
  final bool faint;
  final Look look;

  @override
  void paint(Canvas canvas, Size size) {
    const order = [4, 5, 1, 2, 3, 6]; // pink, orange, yellow, green, blue, purple
    final step = size.width / 2 / 8, wide = step * .74;
    for (final (i, c) in order.indexed) {
      final r = size.width / 2 - step * (i + .5), come = Curves.easeOutCubic.transform(((t - i * .09) / .55).clamp(0, 1));
      if (come == 0) continue;
      canvas.drawArc(
        Rect.fromCircle(center: Offset(size.width / 2, size.height - wide / 2), radius: r),
        pi,
        pi * come,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = wide
          ..color = faint ? Colors.white.withValues(alpha: .26 - i * .03) : look.dot(c),
      );
    }
  }

  @override
  bool shouldRepaint(_Arcs old) => old.look != look || old.faint != faint || old.t != t;
}
