import 'package:flutter/material.dart';

import 'motion.dart';

/// Ark's icon, alive: the sun comes up, the boat folded from a page of notes
/// sails in, and then everything rests.
class Boat extends StatelessWidget {
  const Boat({super.key, this.height = 170});
  final double height;

  /// One moment of it, for the pictures.
  static CustomPainter at(double t) => _Sea(t);
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: TweenAnimationBuilder(
            tween: Tween(begin: still(context) ? 1.0 : 0.0, end: 1.0),
            duration: const Duration(milliseconds: 2600),
            builder: (context, t, _) => CustomPaint(size: Size(double.infinity, height), painter: _Sea(t)),
          ),
        ),
      );
}

class _Sea extends CustomPainter {
  _Sea(this.t);
  final double t;

  static Path _shape(List<(double, double)> p) => Path()..addPolygon([for (final (x, y) in p) Offset(x, y)], true);
  static Paint _fill(int c) => Paint()..color = Color(c);
  static Paint _line(int c, double w) => Paint()
    ..color = Color(c)
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;

  /// One sheet of paper water. [by]: how far it has slid.
  void _wave(Canvas canvas, double y, int colour, double by, double half) {
    final p = Path()..moveTo(-half - 100 + by, y);
    for (var x = -half - 100 + by; x < half + 100; x += 50) {
      p
        ..relativeQuadraticBezierTo(12.5, -9, 25, 0)
        ..relativeQuadraticBezierTo(12.5, 9, 25, 0);
    }
    canvas.drawPath(p..relativeLineTo(0, 100)..lineTo(-half - 100 + by, 200)..close(), _fill(colour));
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _fill(0xFFF3B58D));
    // The middle of the icon, as high as there's room for.
    final s = size.height / 84, half = size.width / 2 / s, slow = Curves.easeOutCubic.transform(t), sail = Curves.easeOutCubic.transform((t * 1.15).clamp(0, 1));
    canvas
      ..translate(size.width / 2, -6 * s)
      ..scale(s)
      ..drawCircle(Offset(0, 45 + 26 * (1 - Curves.easeOut.transform((t * 1.8).clamp(0, 1)))), 26, _fill(0xFFFBDCB4))
      ..save()
      ..translate(-(half + 45) * (1 - sail), 1)
      ..scale(.76);
    // It rocks a little less with every wave.
    final rock = (1 - slow) * .16 * (((t * 5) % 2 - 1).abs() * 2 - 1);
    canvas
      ..translate(0, 70)
      ..rotate(rock)
      ..translate(-50, -70)
      ..drawPath(_shape([(50, 13), (21, 57), (50, 66)]), _fill(0xFFD9EBE7))
      ..drawPath(_shape([(50, 13), (79, 57), (50, 66)]), _fill(0xFFFFFFFF));
    // The lines on the sail are written as it comes in, the marked one last.
    double part(double from, double to) => ((t - from) / (to - from)).clamp(0, 1);
    for (final (y, end, from) in const [(34.0, 60.0, .45), (42.0, 65.5, .55), (50.0, 71.0, .65)]) {
      final w = part(from, from + .1);
      if (w > 0) canvas.drawLine(Offset(55, y), Offset(55 + (end - 55) * w, y), _line(0xFF8FBDB6, 2.8));
    }
    final w = part(.8, .92);
    if (w > 0) canvas.drawLine(const Offset(35, 50), Offset(35 + 10 * w, 50), _line(0xFFF4C93E, 5.5));
    canvas
      ..drawPath(_shape([(8, 51), (29, 82), (50, 65)]), _fill(0xFFB4D3CD))
      ..drawPath(_shape([(92, 51), (71, 82), (50, 65)]), _fill(0xFFE6F3F0))
      ..drawPath(_shape([(29, 82), (71, 82), (50, 65)]), _fill(0xFFFFFFFF))
      ..restore();
    _wave(canvas, 56, 0xFFDD7565, 0 - 34 * (1 - slow), half);
    _wave(canvas, 69, 0xFFA8485C, 30 + 26 * (1 - slow), half);
    _wave(canvas, 82, 0xFF5B2B4E, 8 - 20 * (1 - slow), half);
  }

  @override
  bool shouldRepaint(_Sea old) => old.t != t;
}
