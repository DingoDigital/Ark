import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

import 'ark.dart';
import 'look.dart';
import 'window.dart';

/// The top of the window on Windows, drawn by Ark: its own paper, a small boat
/// on a line of water, and three quiet buttons. Windows itself does the
/// dragging and the double click (tool/titlebar.mjs, with the same numbers).
class TitleBar extends StatelessWidget {
  const TitleBar({super.key, required this.ark, required this.child});
  final Ark ark;
  final Widget child;

  static bool on = Platform.isWindows;
  static const height = 38.0, button = 46.0;

  @override
  Widget build(BuildContext context) {
    if (!on) return child;
    final media = MediaQuery.of(context), look = Look.of(context), window = Window.mine;
    return Column(children: [
      Material(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: SizedBox(
          height: height,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(width: 14),
            _Afloat(ark: ark, colour: look.accent, sail: look.dark ? look.ink : Colors.white),
            const Spacer(),
            _Button('Minimise', _Sign.down, look, window.minimise),
            // How the window is comes with its new size, and so a new build.
            _Button(window.full ? 'Restore' : 'Maximise', window.full ? _Sign.smaller : _Sign.bigger, look, window.turn),
            _Button('Close', _Sign.close, look, window.shut),
          ]),
        ),
      ),
      Expanded(child: MediaQuery(data: media.copyWith(size: Size(media.size.width, max(0, media.size.height - height))), child: child)),
    ]);
  }
}

/// The boat lies still, and sails along while something goes to or comes from
/// the other devices.
class _Afloat extends StatefulWidget {
  const _Afloat({required this.ark, required this.colour, required this.sail});
  final Ark ark;
  final Color colour, sail;
  @override
  State<_Afloat> createState() => _AfloatState();
}

class _AfloatState extends State<_Afloat> with SingleTickerProviderStateMixin {
  late final _go = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  @override
  void initState() {
    super.initState();
    widget.ark.steps.addListener(_look);
  }

  void _look() {
    final under = widget.ark.onItsWay && !MediaQuery.disableAnimationsOf(context);
    if (under == _go.isAnimating) return;
    // It comes to rest at the end of its wave, never halfway.
    under ? _go.repeat() : _go.animateTo(1);
  }

  @override
  void dispose() {
    widget.ark.steps.removeListener(_look);
    _go.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: RepaintBoundary(child: CustomPaint(size: const Size(96, TitleBar.height), painter: _Water(_go, widget.colour, widget.sail))));
}

class _Water extends CustomPainter {
  _Water(this.go, this.colour, this.sail) : super(repaint: go);
  final Animation<double> go;
  final Color colour, sail;

  @override
  void paint(Canvas canvas, Size s) {
    final t = go.value * 2 * pi, y = s.height * .68;
    double sea(double x) => y + sin(x / 9 - t) * 1.7;
    final p = Path()..moveTo(0, sea(0));
    for (var x = 1.0; x <= s.width; x++) {
      p.lineTo(x, sea(x));
    }
    canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          // The water runs out to the right.
          ..shader = LinearGradient(colors: [colour.withValues(alpha: .75), colour.withValues(alpha: .55), colour.withValues(alpha: 0)], stops: const [0, .45, 1]).createShader(Offset.zero & s));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeJoin = StrokeJoin.round
      ..color = colour;
    Path shape(List<Offset> of) => Path()..addPolygon(of, true);
    canvas
      ..save()
      ..translate(20, sea(20))
      ..rotate((sea(24) - sea(16)) / 9);
    // Folded from paper, as on the icon.
    for (final (of, fill) in [
      (const [Offset(0, -17), Offset(-8, -5), Offset(0, -3)], Color.lerp(sail, colour, .28)!),
      (const [Offset(0, -17), Offset(8, -5), Offset(0, -3)], sail),
      (const [Offset(-12, -7), Offset(-6, 0), Offset(6, 0), Offset(12, -7), Offset(0, -3)], Color.lerp(sail, colour, .14)!),
    ]) {
      canvas
        ..drawPath(shape(of), Paint()..color = fill)
        ..drawPath(shape(of), line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Water old) => old.colour != colour || old.sail != sail;
}

enum _Sign { down, bigger, smaller, close }

class _Button extends StatefulWidget {
  const _Button(this.name, this.sign, this.look, this.press);
  final String name;
  final _Sign sign;
  final Look look;
  final VoidCallback press;
  @override
  State<_Button> createState() => _ButtonState();
}

class _ButtonState extends State<_Button> {
  bool _over = false, _down = false;
  @override
  Widget build(BuildContext context) {
    final look = widget.look, close = widget.sign == _Sign.close;
    final back = close ? const Color(0xFFDD7565) : look.accent.withValues(alpha: .16);
    return Semantics(
      button: true,
      label: widget.name,
      child: MouseRegion(
        onEnter: (_) => setState(() => _over = true),
        onExit: (_) => setState(() => _over = _down = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTap: () {
            setState(() => _over = _down = false);
            widget.press();
          },
          child: SizedBox(
            width: TitleBar.button,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 110),
                width: 30,
                height: 26,
                decoration: BoxDecoration(color: _over ? (_down ? Color.alphaBlend(look.ink.withValues(alpha: .14), back) : back) : back.withValues(alpha: 0), borderRadius: BorderRadius.circular(13)),
                child: CustomPaint(painter: _Drawn(widget.sign, _over && close ? Colors.white : look.quiet)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Drawn extends CustomPainter {
  const _Drawn(this.sign, this.colour);
  final _Sign sign;
  final Color colour;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..color = colour;
    canvas.translate(s.width / 2, s.height / 2);
    RRect box(double x, double y, double w) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, w), const Radius.circular(3));
    switch (sign) {
      case _Sign.down:
        canvas.drawLine(const Offset(-4.5, 0), const Offset(4.5, 0), p);
      case _Sign.bigger:
        canvas.drawRRect(box(-4.5, -4.5, 9), p);
      case _Sign.smaller:
        canvas
          ..drawRRect(box(-5, -2.5, 7.5), p)
          ..drawPath(Path()..moveTo(-1.5, -5)..lineTo(3, -5)..quadraticBezierTo(5, -5, 5, -3)..lineTo(5, 1.5), p);
      case _Sign.close:
        canvas
          ..drawLine(const Offset(-4, -4), const Offset(4, 4), p)
          ..drawLine(const Offset(4, -4), const Offset(-4, 4), p);
    }
  }

  @override
  bool shouldRepaint(_Drawn old) => old.sign != sign || old.colour != colour;
}
