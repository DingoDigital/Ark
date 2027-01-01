import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'audio.dart' show clock, megabytes;
import 'clouds.dart';
import 'go.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart';
import 'recording.dart';
import 'search.dart';
import 'sound.dart';

/// Where a recording is, to drag along. A recording made in Ark shows how loud
/// each part was; any other shows an even line, never a made-up one.
class SeekWave extends StatefulWidget {
  const SeekWave({super.key, required this.clip, required this.player, required this.onSeek, this.height = 44, this.marks = const []});
  final Recorded clip;
  final Player player;
  final ValueChanged<Duration> onSeek;
  final double height;

  /// Where something is that's looked for.
  final List<Duration> marks;
  @override
  State<SeekWave> createState() => _SeekWaveState();
}

class _SeekWaveState extends State<SeekWave> {
  /// Where the finger is, from 0 to 1; the sound follows once it lets go.
  double? _held;

  bool get _open => widget.player.id == widget.clip.id;
  Duration get _length => _open && widget.player.length > Duration.zero ? widget.player.length : widget.clip.length;

  void _to(double x, double wide) => setState(() => _held = (x / wide).clamp(0.0, 1.0));
  void _drop() {
    final h = _held;
    setState(() => _held = null);
    if (h != null) widget.onSeek(_length * h);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.player,
        builder: (context, _) {
          final look = Look.of(context), top = _length, can = top > Duration.zero, now = _open && !widget.player.ended ? widget.player.at : Duration.zero;
          final part = _held ?? (can ? (now.inMilliseconds / top.inMilliseconds).clamp(0.0, 1.0) : 0.0), at = _held == null ? now : top * _held!;
          void step(int s) => widget.onSeek(Duration(milliseconds: (now.inMilliseconds + s * 1000).clamp(0, top.inMilliseconds)));
          return Semantics(
            container: true,
            slider: true,
            label: 'Place in the recording',
            value: '${clock(at)} of ${clock(top)}',
            increasedValue: can ? clock(at + const Duration(seconds: 10)) : null,
            decreasedValue: can ? clock(at - const Duration(seconds: 10)) : null,
            onIncrease: can ? () => step(10) : null,
            onDecrease: can ? () => step(-10) : null,
            child: LayoutBuilder(
              builder: (context, box) => MouseRegion(
                cursor: can ? SystemMouseCursors.click : MouseCursor.defer,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: !can ? null : (d) {
                    _to(d.localPosition.dx, box.maxWidth);
                    _drop();
                  },
                  onHorizontalDragStart: !can ? null : (d) {
                    HapticFeedback.selectionClick();
                    _to(d.localPosition.dx, box.maxWidth);
                  },
                  onHorizontalDragUpdate: !can ? null : (d) => _to(d.localPosition.dx, box.maxWidth),
                  onHorizontalDragEnd: !can ? null : (_) => _drop(),
                  onHorizontalDragCancel: () => _held == null ? null : setState(() => _held = null),
                  child: SizedBox(
                    height: widget.height,
                    width: box.maxWidth,
                    child: TweenAnimationBuilder(
                      tween: Tween<double>(end: _held != null || (_open && widget.player.playing) ? 1 : 0),
                      duration: Duration(milliseconds: still(context) ? 0 : 200),
                      builder: (context, up, _) => CustomPaint(painter: _Wave(widget.clip.wave, part, up, look, _held == null ? '' : clock(at), [for (final m in widget.marks) if (can) m.inMilliseconds / top.inMilliseconds])),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}

class _Wave extends CustomPainter {
  const _Wave(this.wave, this.part, this.up, this.look, this.says, [this.marks = const []]);
  final List<double> marks;
  final String wave, says;
  final double part, up;
  final Look look;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 5.0;
    final n = max(1, (size.width / step).floor()), x = part * size.width, mid = size.height / 2;
    for (var i = 0; i < n; i++) {
      final at = (i + .5) * size.width / n;
      var h = wave.isEmpty ? .16 : .12 + .88 * int.parse(wave[(i * wave.length / n).floor()]) / 9;
      // The line swells a little where it's being heard.
      final near = max(0.0, 1 - (at - x).abs() / 34);
      h = min(1, h + near * near * .34 * up);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(at, mid), width: 3, height: max(4, h * size.height * .8)), const Radius.circular(2)), Paint()..color = at <= x && part > 0 ? look.accent : look.much);
    }
    for (final m in marks) {
      canvas.drawCircle(Offset(m.clamp(0, 1) * size.width, size.height - 3), 3, Paint()..color = look.dot(1));
    }
    if (up > 0 || part > 0) {
      canvas
        ..drawCircle(Offset(x.clamp(8, size.width - 8), mid), 6 + 2 * up, Paint()..color = look.card)
        ..drawCircle(Offset(x.clamp(8, size.width - 8), mid), 4.5 + 2 * up, Paint()..color = look.accent);
    }
    if (says.isNotEmpty) {
      final t = TextPainter(text: TextSpan(text: says, style: TextStyle(fontFamily: round, fontSize: 13, fontWeight: FontWeight.w800, color: look.card)), textDirection: TextDirection.ltr)..layout();
      final box = Rect.fromLTWH((x - t.width / 2 - 9).clamp(0, max(0, size.width - t.width - 18)), -24, t.width + 18, 24);
      canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(12)), Paint()..color = look.accent);
      t.paint(canvas, box.topLeft + Offset(9, (24 - t.height) / 2));
      t.dispose();
    }
  }

  @override
  bool shouldRepaint(_Wave old) => old.part != part || old.up != up || old.says != says || old.wave != wave || old.look != look || !listEquals(old.marks, marks);
}

/// How fast it's played, step by step.
class SpeedPill extends StatelessWidget {
  const SpeedPill(this.p, {super.key});
  final Player p;
  @override
  Widget build(BuildContext context) => Tooltip(message: 'Speed', child: Pill('${p.speed == p.speed.roundToDouble() ? p.speed.round() : p.speed}×', on: p.speed != 1, onTap: () => p.atSpeed(p.speed == 1 ? 1.25 : p.speed == 1.25 ? 1.5 : p.speed == 1.5 ? 2 : 1)));
}

/// How far a recording is on its way to or from the cloud, around its button.
class OnItsWay extends StatelessWidget {
  const OnItsWay({super.key, required this.clouds, required this.id, required this.child});
  final Clouds clouds;
  final String id;
  final Widget child;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: clouds,
        builder: (context, child) {
          final g = clouds.going[id], look = Look.of(context);
          return Stack(alignment: Alignment.center, children: [
            child!,
            if (g != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: TweenAnimationBuilder(
                    tween: Tween<double>(begin: 0, end: max(.04, g.part)),
                    duration: Duration(milliseconds: still(context) ? 0 : 300),
                    builder: (context, v, _) => CircularProgressIndicator(value: v, strokeWidth: 3.5, strokeCap: StrokeCap.round, color: look.accent, backgroundColor: look.much, semanticsLabel: g.up ? 'Going to the cloud' : 'Coming from the cloud'),
                  ),
                ),
              ),
          ]);
        },
        child: child,
      );
}

/// Where its sound is, in a few words; empty when it's simply here.
String whereItIs(Ark ark, Recorded c) {
  final g = ark.clouds.going[c.id];
  if (g != null) return '${g.up ? 'Going to the cloud' : 'Coming'}, ${(g.part * 100).round()}%';
  if (ark.clouds.waits(c.id)) return ark.clouds.trouble[c.id] ?? 'Going to the cloud';
  return switch (ark.clouds.where(c)) { Whereabouts.here => ark.clouds.has(c.id) ? 'Also in the cloud' : '', Whereabouts.cloud => 'In the cloud', Whereabouts.elsewhere => 'Only on ${ark.nameOf(c.on)}' };
}

/// A recording in a study, played right there.
class ClipCard extends StatelessWidget {
  const ClipCard({super.key, required this.id, this.onDrop});
  final String id;

  /// While writing: takes it out of the study. The recording stays.
  final VoidCallback? onDrop;

  Future<void> _play(BuildContext context, Ark ark, Recorded c, [Duration? from]) async {
    final wrong = await ark.playClip(c, from: from);
    if (wrong != null && context.mounted) say(context, wrong);
  }

  /// It's being made right now.
  Widget _live(BuildContext context, Look look, Ark ark) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Material(
          color: look.soft,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: look.accent)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Go.maybeOf(context)?.whole?.call(RecorderPage(ark: ark)),
            child: ListenableBuilder(
              listenable: ark.tape,
              builder: (context, _) {
                final t = ark.tape, held = t.now == Taping.paused, saving = t.now == Taping.saving || !t.going;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  child: Row(children: [
                    Icon(held ? Icons.pause_rounded : Icons.fiber_manual_record_rounded, size: 16, color: held ? look.quiet : const Color(0xFFD04A52)),
                    const SizedBox(width: 10),
                    Text(saving ? 'Saving…' : clock(t.length), style: TextStyle(fontFamily: round, fontSize: 16, fontWeight: FontWeight.w800, color: look.ink, fontFeatures: const [FontFeature.tabularFigures()])),
                    const SizedBox(width: 12),
                    Expanded(child: Levels(t, height: 30)),
                    IconButton(tooltip: held ? 'Go on recording' : 'Pause the recording', icon: Icon(held ? Icons.mic_rounded : Icons.pause_rounded), onPressed: saving ? null : () => (held ? t.on() : t.hold()).ignore()),
                    IconButton(tooltip: 'Stop, and keep it here', icon: const Icon(Icons.stop_rounded), onPressed: saving ? null : () async {
                      final wrong = await t.stop();
                      if (wrong != null && context.mounted) say(context, wrong);
                    }),
                  ]),
                );
              },
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), ark = Go.maybeOf(context)?.ark;
    if (ark == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([ark, ark.player.what, ark.clouds, GoingNow(ark.tape)]),
      builder: (context, _) {
        final c = ark.clips.where((c) => c.id == id).firstOrNull, p = ark.player, open = p.id == id, going = open && p.playing;
        final out = onDrop == null ? null : IconButton(tooltip: 'Take it out of here', icon: Icon(Icons.close_rounded, size: 19, color: look.quiet), onPressed: onDrop);
        if (c == null && ark.tape.going && ark.tape.id == id) return _live(context, look, ark);
        final gone = c == null && (ark.records['audio/$id']?.gone ?? false);
        final there = c == null ? Whereabouts.here : ark.clouds.where(c);
        final top = c == null ? Duration.zero : open && p.length > Duration.zero ? p.length : c.length;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Material(
            color: look.soft,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: going ? look.accent : look.line)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              child: c == null
                  ? Row(children: [
                      Icon(Icons.mic_off_rounded, color: look.quiet),
                      const SizedBox(width: 12),
                      Expanded(child: Text(gone ? (ark.records['audio/$id']?['erased'] == true ? 'A recording that was thrown away' : 'A deleted recording') : 'A recording that isn\'t here yet', style: TextStyle(fontFamily: round, fontSize: 15, fontWeight: FontWeight.w700, color: look.ink))),
                      if (gone && ark.records['audio/$id']?['erased'] != true) TextButton(onPressed: () => ark.restore('audio', id), child: const Text('Bring it back')),
                      ?out,
                    ])
                  : Row(children: [
                      Tooltip(
                        message: there == Whereabouts.elsewhere ? 'Where ${c.title} is' : going ? 'Pause ${c.title}' : 'Play ${c.title}',
                        child: OnItsWay(clouds: ark.clouds, id: id, child: Material(
                          color: there == Whereabouts.here ? look.fill : look.some,
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _play(context, ark, c),
                            child: SizedBox(width: 48, height: 48, child: AnimatedSwitcher(duration: Duration(milliseconds: still(context) ? 0 : 160), transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child), child: Icon(there == Whereabouts.elsewhere ? Icons.devices_rounded : there == Whereabouts.cloud ? Icons.cloud_download_outlined : going ? Icons.pause_rounded : Icons.play_arrow_rounded, key: ValueKey((going, there)), size: 28, color: there == Whereabouts.here ? Colors.white : look.accent))),
                          ),
                        )),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                          Row(children: [
                            Expanded(child: InkWell(borderRadius: BorderRadius.circular(8), onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => RecordingPage(ark: ark, id: id))).ignore(), child: Text(c.title.isEmpty ? 'No name' : c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: round, fontSize: 15, fontWeight: FontWeight.w800, color: look.ink)))),
                            const SizedBox(width: 8),
                            ListenableBuilder(listenable: open ? p : p.what, builder: (context, _) => Text([if (open && !p.ended) clock(p.at), if (top > Duration.zero) clock(top)].join(' / '), style: TextStyle(fontFamily: round, fontSize: 13, color: look.quiet, fontFeatures: const [FontFeature.tabularFigures()]))),
                            if (out == null) const SizedBox(width: 6) else out,
                          ]),
                          if (there == Whereabouts.here)
                            SeekWave(clip: c, player: p, height: 36, onSeek: (d) => _play(context, ark, c, d))
                          else
                            Padding(padding: const EdgeInsets.only(top: 2), child: Text([whereItIs(ark, c), if (there == Whereabouts.cloud && !ark.clouds.going.containsKey(id)) '${megabytes(c.size)}. Tap to play'].join(', '), style: TextStyle(fontFamily: round, fontSize: 13, height: 1.35, color: look.quiet))),
                          if (open)
                            Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 2, children: [
                              IconButton(tooltip: 'Back 10 seconds', visualDensity: VisualDensity.compact, icon: const Icon(Icons.replay_10_rounded, size: 21), onPressed: p.ended ? null : () => p.seek(p.at - const Duration(seconds: 10))),
                              IconButton(tooltip: 'On 10 seconds', visualDensity: VisualDensity.compact, icon: const Icon(Icons.forward_10_rounded, size: 21), onPressed: p.ended ? null : () => p.seek(p.at + const Duration(seconds: 10))),
                              SpeedPill(p),
                            ]),
                        ]),
                      ),
                    ]),
            ),
          ),
        );
      },
    );
  }
}

/// Which recording to put in a study.
Future<String?> pickClip(BuildContext context, Ark ark) => lift<String>(context: context, builder: (_) => _Clips(ark));

class _Clips extends StatefulWidget {
  const _Clips(this.ark);
  final Ark ark;
  @override
  State<_Clips> createState() => _ClipsState();
}

class _ClipsState extends State<_Clips> {
  final _words = TextEditingController();

  /// By name and day.
  late final _index = Index<Recorded>(widget.ark.clips, (c) => [(c.title, 3), (dayName(c.made, DateTime.now()), 1)]);

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), q = _words.text.trim(), clips = widget.ark.clips, all = q.isEmpty ? clips : [for (final h in _index.find(q)) h.item];
    Widget says(String s) => Padding(padding: const EdgeInsets.fromLTRB(18, 4, 18, 26), child: Text(s, style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet)));
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .7),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Padding(padding: EdgeInsets.fromLTRB(18, 18, 18, 8), child: Text('Which recording?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
            if (clips.isEmpty) says('There are none yet. Record something, or add a sound file, in the Audio tab.') else Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: SearchPill(inset: true, hint: 'Find a recording', controller: _words, onChanged: (_) => setState(() {}))),
            if (clips.isNotEmpty && all.isEmpty) says('No recording has that in it.'),
            Flexible(
              child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
                for (final c in all) Line(icon: Icons.graphic_eq_rounded, title: c.title.isEmpty ? 'No name' : c.title, under: [dayName(c.made, DateTime.now()), if (c.length > Duration.zero) clock(c.length)].join(', '), onTap: () => Navigator.pop(context, c.id)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The same line, with two ends to drag: what's in between is meant.
class CutWave extends StatefulWidget {
  const CutWave({super.key, required this.clip, required this.length, required this.from, required this.to, required this.onChanged});
  final Recorded clip;
  final Duration length, from, to;
  final void Function(Duration from, Duration to) onChanged;
  @override
  State<CutWave> createState() => _CutWaveState();
}

class _CutWaveState extends State<CutWave> {
  /// Which end the finger has.
  bool? _first;
  static const _least = Duration(milliseconds: 500);

  void _to(double x) {
    final at = widget.length * x.clamp(0.0, 1.0);
    if (_first ?? true) {
      final most = widget.to - _least;
      widget.onChanged(at > most ? (most < Duration.zero ? Duration.zero : most) : at, widget.to);
    } else {
      final least = widget.from + _least;
      widget.onChanged(widget.from, at < least ? least : at);
    }
  }

  Widget _end(bool first) {
    final at = first ? widget.from : widget.to;
    void step(int s) {
      _first = first;
      _to((at.inMilliseconds + s * 1000) / widget.length.inMilliseconds);
    }

    return Semantics(container: true, slider: true, label: first ? 'Where it begins' : 'Where it ends', value: clock(at), increasedValue: clock(at + const Duration(seconds: 1)), decreasedValue: clock(at - const Duration(seconds: 1)), onIncrease: () => step(1), onDecrease: () => step(-1), child: const SizedBox.expand());
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        const edge = 12.0;
        final wide = box.maxWidth - edge * 2, a = widget.from.inMilliseconds / widget.length.inMilliseconds, z = (widget.to.inMilliseconds / widget.length.inMilliseconds).clamp(0.0, 1.0);
        double part(Offset o) => (o.dx - edge) / wide;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragDown: (d) => _first = (part(d.localPosition) - a).abs() < (part(d.localPosition) - z).abs() || part(d.localPosition) < a,
          onHorizontalDragUpdate: (d) => _to(part(d.localPosition)),
          child: SizedBox(height: 64, width: box.maxWidth, child: CustomPaint(painter: _Ends(widget.clip.wave, a, z, Look.of(context)), child: Row(children: [Expanded(child: _end(true)), Expanded(child: _end(false))]))),
        );
      });
}

class _Ends extends CustomPainter {
  const _Ends(this.wave, this.a, this.z, this.look);
  final String wave;
  final double a, z;
  final Look look;
  @override
  void paint(Canvas canvas, Size size) {
    const edge = 12.0, step = 5.0;
    final wide = size.width - edge * 2, n = max(1, (wide / step).floor()), x = edge + a * wide, y = edge + z * wide;
    canvas.drawRRect(RRect.fromLTRBR(x - 10, 2, y + 10, size.height - 2, const Radius.circular(12)), Paint()..color = look.some);
    for (var i = 0; i < n; i++) {
      final at = edge + (i + .5) * wide / n, h = wave.isEmpty ? .16 : .12 + .88 * int.parse(wave[(i * wave.length / n).floor()]) / 9;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(at, size.height / 2), width: 3, height: max(4, h * size.height * .7)), const Radius.circular(2)), Paint()..color = at >= x && at <= y ? look.accent : look.much);
    }
    for (final (at, out) in [(x, -1.0), (y, 1.0)]) {
      canvas
        ..drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(at + out * 5, size.height / 2), width: 11, height: size.height - 4), const Radius.circular(6)), Paint()..color = look.accent)
        ..drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(at + out * 5, size.height / 2), width: 2.5, height: 18), const Radius.circular(2)), Paint()..color = look.card);
    }
  }

  @override
  bool shouldRepaint(_Ends old) => old.a != a || old.z != z || old.look != look || old.wave != wave;
}
