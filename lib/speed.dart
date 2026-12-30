import 'dart:async';
import 'dart:ui' show FramePhase;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'ark.dart';
import 'look.dart';
import 'parts.dart';

/// How many pictures a second came, from the times they started. What Android
/// says about the screen isn't enough: it can say 120 while 60 come.
int perSecond(List<int> starts) {
  final gaps = [for (var i = 1; i < starts.length; i++) starts[i] - starts[i - 1]]..sort();
  return gaps.isEmpty || gaps[gaps.length ~/ 2] <= 0 ? 0 : (1000000 / gaps[gaps.length ~/ 2]).round();
}

/// The line in Settings that measures it for real, for three seconds.
class SpeedLine extends StatefulWidget {
  const SpeedLine({super.key, required this.ark});
  final Ark ark;
  @override
  State<SpeedLine> createState() => _SpeedLineState();
}

class _SpeedLineState extends State<SpeedLine> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 750), animationBehavior: AnimationBehavior.preserve);
  final _starts = <int>[];
  Timer? _end;
  String? _said;
  bool _on = false;

  /// Told of every picture, or no longer; it may only be ended once.
  void _listen(bool on) {
    if (on == _on) return;
    _on = on;
    on ? SchedulerBinding.instance.addTimingsCallback(_saw) : SchedulerBinding.instance.removeTimingsCallback(_saw);
  }

  void _saw(List<FrameTiming> all) => _starts.addAll([for (final f in all) f.timestampInMicroseconds(FramePhase.vsyncStart)]);

  void _go() {
    if (_end != null) return;
    _starts.clear();
    _listen(true);
    _c.repeat(reverse: true);
    setState(() => _end = Timer(const Duration(seconds: 3), _stop));
  }

  Future<void> _stop() async {
    _c.stop();
    // They're told in batches, up to a second late.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    _listen(false);
    final r = await widget.ark.native.rate().onError((_, _) => null);
    if (!mounted) return;
    final n = perSecond(_starts);
    setState(() {
      _end = null;
      _said = [
        n == 0 ? 'It couldn\'t be measured.' : 'Ark drew $n pictures a second.',
        if (r != null) 'The screen is at ${r.now.round()} and can do ${r.best.round()}.',
        if (r != null && r.saver) 'Battery saver is on, which can hold it back.',
      ].join(' ');
    });
  }

  @override
  void dispose() {
    _end?.cancel();
    _listen(false);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Line(icon: Icons.speed_rounded, title: _end != null ? 'Measuring…' : 'Measure the smoothness', under: _said ?? 'Takes a few seconds', onTap: _go),
      if (_end != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
          child: AnimatedBuilder(animation: _c, builder: (context, _) => Align(alignment: Alignment(_c.value * 2 - 1, 0), child: Container(width: 44, height: 8, decoration: BoxDecoration(color: look.accent, borderRadius: BorderRadius.circular(4))))),
        ),
    ]);
  }
}
