import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'ark.dart';
import 'look.dart';
import 'motion.dart';
import 'zones.dart';

/// When the sun rises and sets on [day] at a place, on this device's clock.
/// Null where it does neither: [up] then says which.
({DateTime rise, DateTime set})? sunOn(DateTime day, double lat, double lon) {
  final a = _sun(day, lat, lon);
  return a.$2 == null ? null : (rise: a.$1.subtract(a.$2!).toLocal(), set: a.$1.add(a.$2!).toLocal());
}

/// Noon by the sun, half the length of the day, and how high the sun gets.
(DateTime, Duration?, double) _sun(DateTime day, double lat, double lon) {
  double r(double d) => d * pi / 180;
  final n = DateTime.utc(day.year, day.month, day.day).difference(DateTime.utc(2000)).inDays - lon / 360;
  final m = r((357.5291 + .98560028 * n) % 360), c = 1.9148 * sin(m) + .02 * sin(2 * m) + .0003 * sin(3 * m), l = r((m * 180 / pi + c + 282.9372) % 360);
  final noon = n + .0053 * sin(m) - .0069 * sin(2 * l), tilt = asin(sin(l) * sin(r(23.4397)));
  final w = (sin(r(-.833)) - sin(r(lat)) * sin(tilt)) / (cos(r(lat)) * cos(tilt)), high = sin(r(lat)) * sin(tilt) + cos(r(lat)) * cos(tilt);
  Duration days(double d) => Duration(seconds: (d * 86400).round());
  return (DateTime.utc(2000, 1, 1, 12).add(days(noon)), w.abs() > 1 ? null : days(acos(w) / (2 * pi)), high);
}

/// What the evening does to the screen: dark after sunset, and warmer light on
/// the way there. It goes by the sun at the main city of the device's time zone,
/// or a city that was chosen; where the device is, is never asked.
class Evening extends ChangeNotifier {
  Evening(this.ark, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;
  final Ark ark;
  final DateTime Function() _clock;

  /// This device's time zone, such as `Europe/Rome`, once it's known.
  String? zone;

  bool get follows => ark.sunset;
  bool get warms => ark.choice('warm', false);
  double get strength => ark.choice('warmth', .4);

  /// The city it goes by.
  String? get city => switch (ark.choice('sun city', '')) { '' => zone, final c => c };

  /// The light fades this long before sunset, and is itself again this long after
  /// sunrise.
  static const _before = Duration(minutes: 90), _after = Duration(minutes: 45);

  (double, double)? get _at => zones[city];
  ({DateTime rise, DateTime set})? get today => switch (_at) { null => null, (final lat, final lon) => sunOn(_clock(), lat, lon) };

  /// Without a city: from seven to seven.
  ({DateTime rise, DateTime set}) get _usual {
    final n = _clock();
    return (rise: DateTime(n.year, n.month, n.day, 7), set: DateTime(n.year, n.month, n.day, 19));
  }

  /// 0 by day, 1 from sunset to sunrise, and in between on the way.
  double get dusk {
    var t = today;
    if (t == null) {
      if (_at case (final lat, final lon)) return _sun(_clock(), lat, lon).$3 > 0 ? 0 : 1;
      t = _usual;
    }
    final now = _clock();
    double part(DateTime from, Duration takes) => (now.difference(from).inSeconds / takes.inSeconds).clamp(0.0, 1.0);
    // Near the poles, or in a city far away, the day may run past midnight here.
    var best = 1.0;
    for (final d in const [-1, 0, 1]) {
      final rise = t.rise.add(Duration(days: d)), set = t.set.add(Duration(days: d));
      if (now.isBefore(rise) || !now.isBefore(set)) continue;
      best = max(1 - part(rise, _after), part(set.subtract(_before), _before));
    }
    return best;
  }

  /// After sunset and before sunrise.
  bool get dark {
    final t = today ?? (_at == null ? _usual : null), now = _clock();
    if (t == null) return dusk == 1;
    return ![for (final d in const [-1, 0, 1]) Duration(days: d)].any((d) => !now.isBefore(t.rise.add(d)) && now.isBefore(t.set.add(d)));
  }

  /// Shown while its strength is being chosen, whatever the time.
  double? _trying;
  set trying(double? v) {
    _trying = v;
    notifyListeners();
  }

  /// How much warmer the light is now.
  double get warm => _trying ?? (warms ? Curves.easeInOut.transform(dusk) * strength : 0);

  (bool, double)? _was;

  /// Once a minute, and when Ark comes back to the front.
  void look() {
    if (ark.stage != Stage.open || !(follows || warms)) return;
    final now = (dark, (warm * 200).round() / 200);
    if (_was == (_was = now)) return;
    notifyListeners();
  }

  Future<void> begin() async {
    try {
      zone = await ark.native.zone();
    } catch (_) {}
    notifyListeners();
  }
}

/// Takes blue out of everything under it. Only laid over a light Ark.
class Warm extends StatelessWidget {
  const Warm({super.key, required this.evening, required this.to});
  final Listenable to;
  final Evening evening;

  /// White, at its warmest: about the light of a bulb.
  static const most = Color(0xFFFFB878);

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ListenableBuilder(
          listenable: to,
          builder: (context, _) {
            final to = Look.of(context).dark ? 0.0 : evening.warm;
            return TweenAnimationBuilder<double>(
              tween: Tween(end: to),
              duration: takes(context, evening._trying != null ? 80 : 1600),
              // Multiplied straight onto what's there: no second picture is made of it.
              builder: (context, v, _) => v <= 0 ? const SizedBox.expand() : RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _Tint(Color.lerp(Colors.white, most, v)!))),
            );
          },
        ),
      );
}

class _Tint extends CustomPainter {
  const _Tint(this.colour);
  final Color colour;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = colour
        ..blendMode = BlendMode.modulate);
  @override
  bool shouldRepaint(_Tint old) => old.colour != colour;
}
