import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'awake.dart';
import 'go.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart';
import 'reading.dart';
import 'rich.dart';
import 'sound.dart';
import 'study.dart';

/// Opens [p] to give it as a talk.
Future<void> giveTalk(BuildContext context, Ark ark, Leaf p) async {
  final go = Go.of(context), page = TalkPage(ark: ark, page: p);
  await (go.whole?.call(page) ?? Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)));
}

/// A part of a talk: from one heading to the next.
class Point {
  const Point(this.name, this.minutes, this.rich);

  /// The heading without its minutes; empty for what stands before the first.
  final String name;
  final double? minutes;
  final Rich rich;
}

final _minutes = RegExp(r'\s*[(\[]\s*(\d{1,3})(?:[.,:](\d{1,2}))?\s*(?:min(?:ute)?s?\.?|m|′|’)\s*[)\]]\s*', caseSensitive: false);

/// The points of [r]. Its headings are the points, and "(3 min)" in one says
/// how long it takes; "(1:30 min)" is a minute and a half.
List<Point> pointsOf(Rich r) {
  final out = <Point>[];
  var name = '', now = <RichLine>[];
  double? long;
  void done() {
    if (now.any((l) => l.part != null || l.words.trim().isNotEmpty || l.pieces.any((p) => p.part != null))) out.add(Point(name, long, Rich([...now])));
  }

  for (final l in r.lines) {
    if (l.block['header'] != null && l.words.trim().isNotEmpty) {
      done();
      final m = _minutes.firstMatch(l.words);
      now = [];
      name = l.words.replaceFirst(_minutes, ' ').trim();
      long = m == null ? null : double.parse(m[1]!) + (m[2] == null ? 0 : m[0]!.contains(':') ? int.parse(m[2]!) / 60 : double.parse('0.${m[2]}'));
    }
    now.add(l);
  }
  done();
  return out;
}

String _time(num seconds) => '${seconds ~/ 60}:${'${seconds.toInt() % 60}'.padLeft(2, '0')}';

/// A study to speak from: large letters, a clock, and nothing else.
class TalkPage extends StatefulWidget {
  const TalkPage({super.key, required this.ark, required this.page});
  final Ark ark;
  final Leaf page;
  @override
  State<TalkPage> createState() => _TalkPageState();
}

class _TalkPageState extends State<TalkPage> with KeepsAwake {
  late final List<Point> _points = pointsOf(widget.page.rich);
  late final _keys = [for (final _ in _points) GlobalKey()];
  late final List<double> _spent = List.filled(_points.length, 0);
  final _scroll = ScrollController(), _view = GlobalKey(), _keysIn = FocusNode();
  // The clock runs through the bar only: the words stay as they are, also under
  // a finger.
  final _beat = ValueNotifier(0);
  Future<void>? _doing;
  int _at = 0;

  /// The clock goes by the time of day: it doesn't stand still if the device
  /// dozes off, or another app is in front for a while.
  DateTime? _since;
  double _before = 0;
  Timer? _tick;
  bool _record = false, _recording = false, _started = false;
  Ark get ark => widget.ark;
  @override
  Awake get awake => ark.awake;
  bool get _on => _since != null;
  double get _gone => _before + (_since == null ? 0 : DateTime.now().difference(_since!).inMilliseconds / 1000);
  double get _planned => _points.fold(0.0, (n, p) => n + (p.minutes ?? 0));

  /// In seconds: what was chosen for this talk, or what its headings add up to.
  double get _whole => (ark.choice('talk long ${widget.page.id}', 0) > 0 ? ark.choice('talk long ${widget.page.id}', 0).toDouble() : _planned) * 60;
  double get _letters => ark.choice('talk letters', 24).toDouble();

  @override
  void initState() {
    super.initState();
    ark.awake.always(this, true);
    _scroll.addListener(_look);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky).ignore();
  }

  @override
  void dispose() {
    ark.awake.always(this, false);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge).ignore();
    _tick?.cancel();
    if (_recording && ark.tape.going) ark.tape.stop().ignore();
    _beat.dispose();
    _scroll.dispose();
    _keysIn.dispose();
    super.dispose();
  }

  double _last = 0;
  void _count() {
    final now = _gone;
    if (_spent.isNotEmpty) _spent[_at] += max(0, now - _last);
    _last = now;
  }

  /// Which point is being read: the last one that has come into the upper part
  /// of the screen.
  void _look() {
    final view = _view.currentContext?.findRenderObject();
    if (view is! RenderBox || !view.hasSize) return;
    final line = view.localToGlobal(Offset(0, view.size.height * .4)).dy;
    var at = 0;
    for (final (i, k) in _keys.indexed) {
      final b = k.currentContext?.findRenderObject();
      if (b is RenderBox && b.hasSize && b.localToGlobal(Offset.zero).dy <= line) at = i;
    }
    if (_scroll.position.extentAfter < 1 && _scroll.position.pixels > 0 && at < _points.length - 1) {
      // At the very end the last points may be too short to come up so far.
      final low = view.localToGlobal(Offset(0, view.size.height * .8)).dy;
      for (var i = at + 1; i < _keys.length; i++) {
        final b = _keys[i].currentContext?.findRenderObject();
        if (b is RenderBox && b.hasSize && b.localToGlobal(Offset.zero).dy <= low) at = i;
      }
    }
    if (at == _at) return;
    _count();
    _at = at;
    _beat.value++;
  }

  // One tap at a time: the microphone can take a moment.
  Future<void> _start() => _doing ??= _clock().whenComplete(() => _doing = null);
  Future<void> _clock() async {
    if (_on) {
      _count();
      setState(() {
        _before = _gone;
        _since = null;
      });
      _tick?.cancel();
      if (_recording && ark.tape.now == Taping.on) await ark.tape.hold();
      return;
    }
    if (_record && !_started) {
      final wrong = ark.tape.going ? 'Another recording is still going.' : await ark.tape.start(of: widget.page.name);
      if (!mounted) return wrong == null ? ark.tape.stop().ignore() : null;
      if (wrong != null) return say(context, wrong);
      _recording = true;
    } else if (_recording && ark.tape.now == Taping.paused) {
      await ark.tape.on();
      if (!mounted) return;
    }
    setState(() {
      _started = true;
      _since = DateTime.now();
      _last = _before;
    });
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      _count();
      _beat.value++;
    });
  }

  /// One screen on or back; a line of the old one stays, to go on from.
  void _turn(int by) {
    if (!_scroll.hasClients) return;
    final p = _scroll.position, to = (p.pixels + by * (p.viewportDimension - _letters * 2.4)).clamp(0.0, p.maxScrollExtent);
    still(context) ? _scroll.jumpTo(to) : _scroll.animateTo(to, duration: const Duration(milliseconds: 260), curve: Curves.easeInOutCubic).ignore();
  }

  void _to(int i) {
    final c = _keys[i].currentContext;
    if (c != null) Scrollable.ensureVisible(c, alignment: .02, duration: takes(context, 300), curve: Curves.easeInOutCubic).ignore();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    // Also what a little remote control for presentations sends.
    final by = switch (e.logicalKey) {
      LogicalKeyboardKey.pageDown || LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.space || LogicalKeyboardKey.enter => 1,
      LogicalKeyboardKey.pageUp || LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.backspace => -1,
      _ => 0,
    };
    if (by == 0) return KeyEventResult.ignored;
    if (e is KeyDownEvent) _turn(by);
    return KeyEventResult.handled;
  }

  List<Object?> get _had {
    try {
      return jsonDecode(ark.choice('talk times ${widget.page.id}', '[]')) as List<Object?>;
    } on FormatException {
      return const [];
    }
  }

  /// Ends it: what took how long, beside the last time.
  Future<void> _end() async {
    await _doing;
    if (_on) await _start();
    if (!mounted) return;
    final took = [for (final s in _spent) s.round()], had = _had, before = had.lastOrNull, recorded = _recording;
    if (_recording) {
      final wrong = await ark.tape.stop();
      _recording = false;
      if (!mounted) return;
      if (wrong != null) say(context, wrong);
    }
    if (_gone >= 10) ark.choose('talk times ${widget.page.id}', jsonEncode([...had.skip(max(0, had.length - 9)), {'at': DateTime.now().millisecondsSinceEpoch, 'took': took}])).ignore();
    if (!mounted) return;
    final leave = await lift<bool>(context: context, builder: (context) => _Took(points: _points, took: took, whole: _whole, recorded: recorded, before: before is Map ? [for (final t in before['took'] as List? ?? const []) if (t is int) t] : const []));
    if (!mounted) return;
    setState(() {
      _before = _last = 0;
      _started = false;
      _spent.fillRange(0, _spent.length, 0);
    });
    if (leave == true) Navigator.of(context).pop();
  }

  Future<void> _set() => lift<void>(
        context: context,
        builder: (context) => StatefulBuilder(builder: (context, again) {
          final look = Look.of(context), quiet = TextStyle(fontSize: 14, height: 1.4, color: look.quiet);
          void put(VoidCallback f) {
            setState(f);
            again(() {});
          }

          Widget step(String title, String under, String now, VoidCallback? less, VoidCallback? more) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)), if (under.isNotEmpty) Text(under, style: quiet)])),
                  IconButton(tooltip: 'Less', onPressed: less, icon: const Icon(Icons.remove_rounded)),
                  SizedBox(width: 62, child: Text(now, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: look.ink))),
                  IconButton(tooltip: 'More', onPressed: more, icon: const Icon(Icons.add_rounded)),
                ]),
              );
          final long = (_whole / 60).round();
          void to(int m) => put(() => ark.choose('talk long ${widget.page.id}', max(0, m)).ignore());
          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(0, 14, 0, 14),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                step('Letters', '', '${_letters.round()}', _letters <= 16 ? null : () => put(() => ark.choose('talk letters', _letters.round() - 2).ignore()), _letters >= 48 ? null : () => put(() => ark.choose('talk letters', _letters.round() + 2).ignore())),
                step('How long', _planned > 0 ? 'Your headings add up to ${_time(_planned * 60)}.' : 'Write "(3 min)" in a heading to time that point as well.', long == 0 ? 'Open' : '$long min', long == 0 ? null : () => to(long - 1), long >= 240 ? null : () => to(long + 1)),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                  title: const Text('Record it', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  subtitle: Text('To practise. It\'s kept in Audio.', style: quiet),
                  value: _record,
                  onChanged: _started ? null : (v) => put(() => _record = v),
                ),
              ]),
            ),
          );
        }),
      );

  Future<void> _leave() async {
    if (_on && !await ask(context, 'Stop the clock and leave?', _recording ? 'What was recorded so far is kept.' : 'The clock starts again from nothing next time.', yes: 'Leave', no: 'Stay')) return;
    await _doing;
    if (_on) await _start();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), wide = MediaQuery.sizeOf(context).width >= 700, words = TextStyle(fontFamily: ark.noteFace, fontSize: _letters, height: 1.5, color: look.ink, letterSpacing: 0);
    return PopScope(
      canPop: !_on,
      onPopInvokedWithResult: (gone, _) => gone ? null : _leave(),
      child: Focus(
        focusNode: _keysIn,
        autofocus: true,
        onKeyEvent: _key,
        child: Scaffold(
          backgroundColor: look.card,
          body: SafeArea(
            child: Column(children: [
              Expanded(
                key: _view,
                child: _points.isEmpty
                    ? const Empty('Nothing is written in this study yet.')
                    : SingleChildScrollView(
                        controller: _scroll,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: max(760, _letters * 34)),
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(wide ? 36 : 20, 22, wide ? 36 : 20, 60),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                if (widget.page.title.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(widget.page.title, style: words.copyWith(fontSize: _letters * 1.65, height: 1.25, fontWeight: FontWeight.w700))),
                                for (final (i, p) in _points.indexed) Padding(key: _keys[i], padding: EdgeInsets.only(top: i == 0 ? 0 : _letters * .7), child: RichView(p.rich, style: words, home: widget.page.id)),
                              ]),
                            ),
                          ),
                        ),
                      ),
              ),
              ListenableBuilder(listenable: _beat, builder: (context, _) => _bar(look, wide)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _bar(Look look, bool wide) {
    final gone = _gone, over = _whole > 0 && gone > _whole, p = _points.isEmpty ? null : _points[_at], red = look.dark ? const Color(0xFFF0A0A0) : const Color(0xFFB3363D);
    const flat = [FontFeature.tabularFigures()];
    final left = p?.minutes == null ? null : p!.minutes! * 60 - _spent[_at];
    return DecoratedBox(
      decoration: BoxDecoration(color: look.some),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(height: 5, width: double.infinity, child: CustomPaint(painter: _Way(_whole > 0 ? gone / _whole : 0, [for (var i = 0, n = 0.0; i < _points.length - 1; i++) if ((n += (_points[i].minutes ?? 0) * 60) > 0 && _planned > 0 && n / (_planned * 60) < 1) n / (_planned * 60)], look.much, over ? red : look.fill, look.some))),
        Padding(
          padding: EdgeInsets.fromLTRB(wide ? 20 : 6, 4, wide ? 20 : 6, 6),
          child: Row(children: [
            IconButton(tooltip: 'Leave', icon: const Icon(Icons.close_rounded), onPressed: _leave),
            if (wide || !_started || _on) IconButton(tooltip: 'Letters, time and recording', icon: const Icon(Icons.tune_rounded), onPressed: _set),
            if (!wide && _started && !_on) IconButton(tooltip: 'Finish', icon: const Icon(Icons.flag_rounded), onPressed: _end),
            const Spacer(),
            IconButton.filled(style: IconButton.styleFrom(backgroundColor: look.fill, foregroundColor: Colors.white), tooltip: _on ? 'Stop the clock' : 'Start the clock', icon: Icon(_on ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 26), onPressed: _start),
            const SizedBox(width: 10),
            Flexible(flex: 6, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.2,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  if (_recording) const Padding(padding: EdgeInsets.only(right: 5), child: Icon(Icons.fiber_manual_record_rounded, size: 12, color: Color(0xFFD04A52))),
                  Text(_time(gone), style: TextStyle(fontSize: 22, height: 1.15, fontWeight: FontWeight.w800, color: over ? red : look.ink, fontFeatures: flat)),
                  if (_whole > 0) Text(' / ${_time(_whole)}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: look.quiet, fontFeatures: flat)),
                ]),
                if (left != null) Text(left >= 0 ? '${_time(left)} for this point' : '${_time(-left)} over', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: left < 0 ? red : look.quiet, fontFeatures: flat)),
              ]),
            ))),
            if (wide && _started && !_on) IconButton(tooltip: 'Finish', icon: const Icon(Icons.flag_rounded), onPressed: _end),
            const Spacer(),
            if (wide && _points.length > 1) ...[
              Flexible(flex: 3, child: Pill(p!.name.isEmpty ? 'The start' : p.name, onTap: _choose)),
              const SizedBox(width: 6),
            ],
            if (wide) IconButton(tooltip: 'Back a page', icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 30), onPressed: () => _turn(-1)),
            IconButton(tooltip: 'On a page', icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30), onPressed: () => _turn(1)),
          ]),
        ),
      ]),
    );
  }

  Future<void> _choose() => lift<void>(
        context: context,
        builder: (context) => SafeArea(
          top: false,
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 12), children: [
            for (final (i, p) in _points.indexed)
              Line(
                title: p.name.isEmpty ? 'The start' : p.name,
                under: p.minutes == null ? null : _time(p.minutes! * 60),
                onTap: () {
                  Navigator.pop(context);
                  _to(i);
                },
              ),
          ]),
        ),
      );
}

/// The way through the time, with a gap where each point should be over.
class _Way extends CustomPainter {
  _Way(this.at, this.ends, this.way, this.gone, this.back);
  final double at;
  final List<double> ends;
  final Color way, gone, back;
  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = way)
      ..drawRect(Offset.zero & Size(size.width * at.clamp(0, 1), size.height), Paint()..color = gone);
    for (final e in ends) {
      canvas.drawRect(Rect.fromLTWH(size.width * e - 1.5, 0, 3, size.height), Paint()..color = back);
    }
  }

  @override
  bool shouldRepaint(_Way o) => o.at != at || o.gone != gone || o.way != way || o.ends.length != ends.length;
}

/// What took how long.
class _Took extends StatelessWidget {
  const _Took({required this.points, required this.took, required this.whole, required this.before, required this.recorded});
  final List<Point> points;
  final List<int> took, before;
  final double whole;
  final bool recorded;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), quiet = TextStyle(fontSize: 14, height: 1.4, color: look.quiet), all = took.fold(0, (n, t) => n + t), same = before.length == took.length;
    const flat = [FontFeature.tabularFigures()];
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_time(all), style: TextStyle(fontFamily: round, fontSize: 38, height: 1.1, fontWeight: FontWeight.w800, color: look.ink, fontFeatures: flat)),
          Text([
            if (whole > 0) all > whole ? '${_time(all - whole)} over ${_time(whole)}' : '${_time(whole - all)} to spare',
            if (same) 'last time ${_time(before.fold(0, (n, t) => n + t))}',
          ].join(', '), style: quiet),
          const SizedBox(height: 14),
          for (final (i, p) in points.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(p.name.isEmpty ? 'The start' : p.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink))),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(_time(took[i]), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: look.ink, fontFeatures: flat)),
                  if (p.minutes case final m?) Text('of ${_time(m * 60)}', style: quiet),
                ]),
              ]),
            ),
          if (recorded) Padding(padding: const EdgeInsets.only(top: 8), child: Text('The recording is in Audio.', style: quiet)),
          const SizedBox(height: 16),
          Wrap(alignment: WrapAlignment.end, spacing: 10, runSpacing: 10, children: [
            OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Once more')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Done')),
          ]),
        ]),
      ),
    );
  }
}
