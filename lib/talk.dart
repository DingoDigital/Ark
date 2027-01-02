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
import 'reader/quote.dart';
import 'sound.dart';
import 'spot.dart';
import 'study.dart';
import 'times.dart';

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
  Point of(double? minutes) => Point(name, minutes, rich);
}

/// The points of [r]. Its headings are the points, and "(3 min)" or "(6:45)" in
/// one says how long it takes (times.dart). A line in bold, or a short one, that
/// ends in such a time is a point as well: not everybody writes headings.
List<Point> pointsOf(Rich r) {
  final out = <Point>[];
  var name = '', now = <RichLine>[];
  double? long;
  void done() {
    if (now.any((l) => l.part != null || l.words.trim().isNotEmpty || l.pieces.any((p) => p.part != null))) out.add(Point(name, long, Rich([...now])));
  }

  for (final l in r.lines) {
    final words = l.words, head = l.block['header'] != null && words.trim().isNotEmpty;
    final t = l.part != null || words.length > 300 ? null : timeOf(words);
    final bold = l.pieces.every((p) => p.text.trim().isEmpty || p.style['bold'] == true);
    if (head || t != null && t.last && t.name.isNotEmpty && (bold || words.length < 90 && RegExp(r'[)\]}]\s*$').hasMatch(words))) {
      done();
      now = [];
      name = t?.name ?? words.trim();
      long = t?.minutes;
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

class _TalkPageState extends State<TalkPage> with KeepsAwake, SingleTickerProviderStateMixin {
  late final List<Point> _written = pointsOf(widget.page.rich);

  /// With the times that were set here, beside those in the study.
  late List<Point> _points = _timed();
  List<Point> _timed() {
    final own = _map('talk points $_id');
    return [for (final (i, p) in _written.indexed) p.of(switch (own[_names[i]]) { final num n => n <= 0 ? null : n / 60, _ => p.minutes })];
  }

  /// What each point is called in what's kept: of two with the same name the
  /// second has a number.
  late final List<String> _names = () {
    final seen = <String, int>{};
    return [for (final p in _written) (seen[p.name] = (seen[p.name] ?? 0) + 1) == 1 ? p.name : '${p.name}\n${seen[p.name]}'];
  }();

  String get _id => widget.page.id;
  Map<String, Object?> _map(String choice) {
    try {
      return jsonDecode(ark.choice(choice, '{}')) as Map<String, Object?>;
    } catch (_) {
      return const {};
    }
  }

  late final _keys = [for (final _ in _points) GlobalKey()];
  late final List<double> _spent = List.filled(_points.length, 0);
  final _scroll = ScrollController(), _view = GlobalKey(), _keysIn = FocusNode();
  // The clock runs through the bar only: the words stay as they are, also under
  // a finger.
  final _beat = ValueNotifier(0);
  int _shown = -1;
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
  double get _whole => (ark.choice('talk long $_id', 0) > 0 ? ark.choice('talk long $_id', 0).toDouble() : _planned) * 60;
  double get _letters => ark.choice('talk letters', 24).toDouble();
  double get _apart => ark.choice('talk apart', 15) / 10;
  int get _shows => ark.choice('talk shows', 0);
  int get _light => ark.choice('talk light', 0);
  int get _rolls => ark.choice('talk rolls', 0);
  bool get _buzz => ark.choice('talk buzz', true);
  bool get _sides => ark.choice('talk sides', false);

  /// How far behind the plan, in seconds; less than none is ahead of it. Null
  /// if what came before has no times.
  double? get _behind {
    var n = 0.0;
    for (final (i, p) in _points.indexed) {
      if (i > _at) break;
      // A few words before the first heading count with it.
      if (p.minutes == null) {
        if (i == 0 && p.name.isEmpty && _points.length > 1) continue;
        return null;
      }
      n += i == _at ? min(_spent[i], p.minutes! * 60) : p.minutes! * 60;
    }
    return _gone - n;
  }

  @override
  void initState() {
    super.initState();
    ark.tape.shown(true);
    _stay();
    _scroll.addListener(_look);
    // Another app in front brings the bars back.
    _life = AppLifecycleListener(onHide: () => _on ? _note() : null, onResume: () {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky).ignore();
      _beat.value++;
    });
    FocusManager.instance.addLateKeyEventHandler(_late);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _stage();
      _ready().ignore();
    });
    final was = _map('talk now $_id');
    if (was case {'gone': final num gone, 'left': final int left, 'spent': final List<Object?> spent} when gone >= 10 && _points.isNotEmpty && DateTime.now().millisecondsSinceEpoch - left < 6 * 3600000) {
      // Changed since, such as a point that was cut: what's still there keeps its own.
      final names = was['points'] is List ? was['points']! as List<Object?> : spent.length == _names.length ? _names : const <Object?>[];
      double of(int i) => i >= 0 && i < spent.length && spent[i] is num ? (spent[i]! as num).toDouble() : 0;
      _was = (gone: gone.toDouble(), spent: [for (final n in _names) of(names.indexOf(n))], spot: Spot.from(was['spot']));
    }
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky).ignore();
  }

  @override
  void dispose() {
    ark.awake.long(this, null);
    ark.tape.shown(false);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge).ignore();
    FocusManager.instance.removeLateKeyEventHandler(_late);
    final podium = ark.podium;
    WidgetsBinding.instance.addPostFrameCallback((_) => podium.set(null, 0));
    _tick?.cancel();
    _roll.dispose();
    _life.dispose();
    if (_recording && ark.tape.going) ark.tape.stop().ignore();
    _beat.dispose();
    _scroll.dispose();
    _keysIn.dispose();
    super.dispose();
  }

  late final AppLifecycleListener _life;

  /// The screen: half an hour while it only lies ready, and as long as the talk
  /// can take once the clock runs.
  void _stay() => ark.awake.long(this, _on ? _most : const Duration(minutes: 30));
  Duration get _most => Duration(hours: 2, seconds: _whole.round());

  /// Where it was when it was left, or when the device gave up in the middle.
  ({double gone, List<double> spent, Spot? spot})? _was;
  DateTime _noted = DateTime(2000);
  void _note() {
    _noted = DateTime.now();
    ark.chooseQuietly('talk now $_id', jsonEncode({'gone': _gone.round(), 'left': _noted.millisecondsSinceEpoch, 'spent': [for (final s in _spent) s.round()], 'points': _names, 'spot': _places.now?.kept})).ignore();
  }

  void _resume() {
    final w = _was!;
    setState(() {
      _before = _last = w.gone;
      _spent.setAll(0, w.spent);
      _was = null;
      _warned = {...[for (final n in _marks()) if (w.gone >= n) 'all $n']};
    });
    if (w.spot case final s?) _places.put(s);
    _start();
  }

  /// Said once each, with a buzz: a minute before the end, the end, and the end
  /// of a point.
  Set<String> _warned = {};
  Iterable<double> _marks() => _whole > 0 ? [if (_whole > 120) _whole - 60, _whole] : const [];
  void _warn() {
    var now = false;
    for (final n in _marks()) {
      if (_gone >= n) now = _warned.add('all $n') || now;
    }
    final p = _points.isEmpty ? null : _points[_at].minutes;
    if (p != null && _spent[_at] >= p * 60) now = _warned.add('point $_at') || now;
    if (now && _buzz) HapticFeedback.vibrate().ignore();
  }

  // By itself, as fast as was chosen, while the clock runs and no finger is on it.
  late final _roll = createTicker(_rolling);
  Duration _rolled = Duration.zero;
  bool _touched = false, _turning = false;
  void _rolling(Duration t) {
    final d = (t - _rolled).inMicroseconds / 1e6;
    _rolled = t;
    // Under a verse that's read out it waits.
    if (_touched || _turning || ark.podium.close != null || !_scroll.hasClients || d > .5) return;
    final p = _scroll.position;
    if (p.pixels >= p.maxScrollExtent) return _roll.stop(); // _look starts it again, if he goes back
    if (p.isScrollingNotifier.value) return;
    // 1 is about two lines a minute, 10 about twenty.
    _scroll.jumpTo(min(p.maxScrollExtent, p.pixels + d * _rolls * 2 * _letters * _apart / 60));
  }

  void _rollOn() {
    final on = _on && _rolls > 0;
    if (on == _roll.isActive) return;
    _rolled = Duration.zero;
    on ? _roll.start() : _roll.stop();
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
    _places.moved();
    if (_on && _rolls > 0 && !_roll.isActive && _scroll.position.extentAfter > 1) _rollOn();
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
    if (_on) _note();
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
      _rollOn();
      _stay();
      _note();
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
      _was = null;
      _since = DateTime.now();
      _last = _before;
    });
    _rollOn();
    _stay();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      _count();
      _warn();
      // The clock shows whole seconds: no more drawing than that.
      if (_shown != (_shown = _gone.floor())) _beat.value++;
      // It's only for when the device gives up in the middle. A clock that was
      // forgotten isn't written down for ever.
      if (DateTime.now().difference(_noted).inSeconds >= 30 && _gone < _most.inSeconds) _note();
    });
  }

  /// One screen on or back; a line of the old one stays, to go on from.
  void _turn(int by) {
    if (!_scroll.hasClients) return;
    final p = _scroll.position, to = (p.pixels + by * (p.viewportDimension - _letters * 2.4)).clamp(0.0, p.maxScrollExtent);
    if (still(context)) return _scroll.jumpTo(to);
    _turning = true;
    _scroll.animateTo(to, duration: const Duration(milliseconds: 260), curve: Curves.easeInOutCubic).whenComplete(() => _turning = false).ignore();
  }

  late final _places = Places(scroll: _scroll, view: _view, names: () => _names, key: (i) => _keys[i]);

  /// Changes how it looks, with the same words staying in front of him.
  Future<void> _same(Future<void> Function() f) async {
    _places.take();
    await f();
    if (!mounted) return;
    _places.hold(_again);
    setState(() {});
    _stage();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _places.fits(context, _again);
  }

  void _again() => mounted ? _look() : null;

  /// What opens over the talk is as large and as dark.
  void _stage() => ark.podium.set(_letters, _light);
  BuildContext get _in => _view.currentContext ?? context;

  /// A talk is given where there may be no connection: what it refers to is
  /// fetched when it's opened, and if that can't be, it says so before it begins.
  List<String> _missing = const [];
  Future<void> _ready() async {
    final all = <PubCite>{
      for (final l in widget.page.rich.lines) ...[
        for (final r in ark.refs(l.words)) if (r.to case final PubCite c) c,
        for (final p in l.pieces) if (p.part case Bubble(to: final PubCite c)) c,
      ],
    }, missing = <String>[];
    for (final c in all) {
      if (!mounted) return;
      try {
        await ark.shelf.find(c);
      } catch (_) {
        if (c.words.isEmpty) missing.add(c.shown);
      }
    }
    if (mounted && missing.isNotEmpty) setState(() => _missing = missing);
  }

  Future<void> _size(int by) => _same(() => ark.choose('talk letters', (_letters.round() + by).clamp(16, 60)));

  void _to(int i) {
    final c = _keys[i].currentContext;
    if (c != null) Scrollable.ensureVisible(c, alignment: .02, duration: takes(context, 300), curve: Curves.easeInOutCubic).ignore();
  }

  /// A verse box has the keys once it was tapped: they're still the talk's.
  KeyEventResult _late(KeyEvent e) => !mounted || ark.locked || _keysIn.hasFocus || !(ModalRoute.of(context)?.isCurrent ?? true) ? KeyEventResult.ignored : _key(_keysIn, e);

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    // Also what a little remote control for presentations sends.
    final by = switch (e.logicalKey) {
      LogicalKeyboardKey.pageDown || LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.space || LogicalKeyboardKey.enter => 1,
      LogicalKeyboardKey.pageUp || LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.backspace => -1,
      _ => 0,
    };
    if (by == 0) {
      if (e is! KeyDownEvent) return KeyEventResult.ignored;
      switch (e.logicalKey) {
        case LogicalKeyboardKey.keyP || LogicalKeyboardKey.mediaPlayPause || LogicalKeyboardKey.mediaPlay || LogicalKeyboardKey.mediaPause:
          _start();
        case LogicalKeyboardKey.equal || LogicalKeyboardKey.add || LogicalKeyboardKey.numpadAdd:
          _size(2);
        case LogicalKeyboardKey.minus || LogicalKeyboardKey.numpadSubtract:
          _size(-2);
        case LogicalKeyboardKey.home when _points.isNotEmpty:
          _to(0);
        case LogicalKeyboardKey.end when _points.isNotEmpty:
          _to(_points.length - 1);
        // The box in front goes first; Ark does that.
        case LogicalKeyboardKey.escape when ark.podium.close == null:
          _leave();
        default:
          return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    if (e is KeyDownEvent) {
      // On with the talk: what lies over it goes first.
      final close = ark.podium.close;
      close == null ? _turn(by) : close();
    }
    return KeyEventResult.handled;
  }

  List<Object?> get _had {
    try {
      return jsonDecode(ark.choice('talk times $_id', '[]')) as List<Object?>;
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
    if (_gone >= 10) ark.choose('talk times $_id', jsonEncode([...had.skip(max(0, had.length - 9)), {'at': DateTime.now().millisecondsSinceEpoch, 'took': took}])).ignore();
    ark.choose('talk now $_id', '').ignore();
    if (!mounted) return;
    final leave = await lift<bool>(context: _in, builder: (context) => _Took(points: _points, took: took, whole: _whole, recorded: recorded, before: before is Map ? [for (final t in before['took'] as List? ?? const []) if (t is int) t] : const []));
    if (!mounted) return;
    setState(() {
      _before = _last = 0;
      _started = false;
      _warned = {};
      _spent.fillRange(0, _spent.length, 0);
    });
    if (leave != true && _scroll.hasClients) _scroll.jumpTo(0);
    if (leave == true) Navigator.of(context).pop();
  }

  Future<void> _set() => lift<void>(
        context: _in,
        builder: (context) => StatefulBuilder(builder: (context, again) {
          final look = Look.of(context), quiet = TextStyle(fontSize: 14, height: 1.4, color: look.quiet);
          // Kept first: what's shown is what was kept.
          Future<void> put(FutureOr<void> Function() f) async {
            await f();
            if (mounted) setState(() {});
            if (mounted) _stage();
            if (context.mounted) again(() {});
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
          // The page keeps its place by itself.

          Widget choose(String title, List<(int, String, IconData?)> all, int now, String name) => Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Padding(padding: const EdgeInsets.only(bottom: 7), child: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink))), Segments<int>(all: all, chosen: now, onPick: (v) => put(() => ark.choose(name, v)))]),
              );
          Widget turn(String title, String under, bool now, ValueChanged<bool>? to) => SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                subtitle: Text(under, style: quiet),
                value: now,
                onChanged: to,
              );
          final long = (_whole / 60).round();
          void to(int m) => put(() => ark.choose('talk long $_id', max(0, m)));
          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(0, 14, 0, 14),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                step('Letters', '', '${_letters.round()}', _letters <= 16 ? null : () => put(() => _size(-2)), _letters >= 60 ? null : () => put(() => _size(2))),
                step('How long', _planned > 0 ? 'Your headings add up to ${_time(_planned * 60)}.' : 'Write "(3 min)" in a heading to time that point as well.', long == 0 ? 'Open' : '$long min', long == 0 ? null : () => to(long - 1), long >= 240 ? null : () => to(long + 1)),
                if (_points.length > 1)
                  Line(title: 'Time for each point', under: 'Set them here, without writing them in the study.', end: Icon(Icons.chevron_right_rounded, color: look.quiet), onTap: () async {
                    await _times();
                    again(() {});
                  }),
                turn('Record it', 'To practise. It\'s kept in Audio.', _record, _started ? null : (v) => put(() => _record = v)),
                step('Room between lines', '', '$_apart', _apart <= 1.2 ? null : () => put(() => _same(() => ark.choose('talk apart', (_apart * 10).round() - 1))), _apart >= 2.2 ? null : () => put(() => _same(() => ark.choose('talk apart', (_apart * 10).round() + 1)))),
                choose('The clock shows', const [(0, 'Time gone', null), (1, 'Time left', null), (2, 'Time of day', null)], _shows, 'talk shows'),
                choose('The page is', const [(0, 'As in Ark', null), (1, 'Light', Icons.light_mode_outlined), (2, 'Dark', Icons.dark_mode_outlined)], _light, 'talk light'),
                step('Move by itself', 'While the clock runs. A finger on the page holds it.', _rolls == 0 ? 'Off' : '$_rolls', _rolls == 0 ? null : () => put(() => _rollTo(_rolls - 1)), _rolls >= 15 ? null : () => put(() => _rollTo(_rolls + 1))),
                turn('Buzz when time is up', 'A minute before the end, at the end, and when a point is over.', _buzz, (v) => put(() => ark.choose('talk buzz', v))),
                turn('Tap the sides to turn the page', 'Right goes on, left goes back.', _sides, (v) => put(() => ark.choose('talk sides', v))),
              ]),
            ),
          );
        }),
      );

  Future<void> _rollTo(int n) async {
    await ark.choose('talk rolls', n);
    if (mounted) _rollOn();
  }

  /// The time for each point, half a minute at a time.
  Future<void> _times() => lift<void>(
        context: _in,
        builder: (context) => StatefulBuilder(builder: (context, again) {
          final look = Look.of(context);
          Future<void> put(int i, int seconds) async {
            final own = {..._map('talk points $_id'), _names[i]: max(0, seconds)};
            await ark.choose('talk points $_id', jsonEncode(own));
            if (mounted) setState(() => _points = _timed());
            if (context.mounted) again(() {});
          }

          return SafeArea(
            top: false,
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(18, 14, 8, 14), children: [
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_planned > 0 ? 'Together ${_time(_planned * 60)}' : 'Time for each point', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink))),
              for (final (i, p) in _points.indexed)
                Row(children: [
                  Expanded(child: Text(p.name.isEmpty ? 'The start' : p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: look.ink))),
                  IconButton(tooltip: 'Less', onPressed: p.minutes == null ? null : () => put(i, (((p.minutes! * 60 - 1) ~/ 30) * 30)), icon: const Icon(Icons.remove_rounded)),
                  SizedBox(width: 62, child: Text(p.minutes == null ? 'Open' : _time((p.minutes! * 60).round()), textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: look.ink))),
                  IconButton(tooltip: 'More', onPressed: () => put(i, ((p.minutes ?? 0) * 60 ~/ 30 + 1) * 30), icon: const Icon(Icons.add_rounded)),
                ]),
              if (_map('talk points $_id').isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () async {
                      await ark.choose('talk points $_id', '');
                      if (mounted) setState(() => _points = _timed());
                      if (context.mounted) again(() {});
                    },
                    child: const Text('As written in the study'),
                  ),
                ),
            ]),
          );
        }),
      );

  /// A tap at the side turns the page, if that's on. What can be tapped in the
  /// words comes first.
  void _side(TapUpDetails d) {
    final wide = MediaQuery.sizeOf(context).width, x = d.globalPosition.dx / wide;
    if (x > .7) _turn(1);
    if (x < .3) _turn(-1);
  }

  Future<void> _leave() async {
    if (_on && !await ask(_in, 'Stop the clock and leave?', _recording ? 'What was recorded so far is kept.' : 'You can go on from here for the next few hours.', yes: 'Leave', no: 'Stay')) return;
    await _doing;
    if (_on) await _start();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final page = Builder(builder: _page);
    return _light == 0 ? page : Theme(data: Look.named(ark.palette, dark: _light == 2, tint: ark.tint).theme, child: page);
  }

  Widget _page(BuildContext context) {
    final look = Look.of(context), wide = MediaQuery.sizeOf(context).width >= 700, words = TextStyle(fontFamily: ark.noteFace, fontSize: _letters, height: _apart, color: look.ink, letterSpacing: 0);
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
                    : Listener(
                      onPointerDown: (_) => _touched = true,
                      onPointerUp: (_) => _touched = false,
                      onPointerCancel: (_) => _touched = false,
                      child: GestureDetector(
                       behavior: HitTestBehavior.translucent,
                       onTapUp: _sides ? _side : null,
                       child: SingleChildScrollView(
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
                    ),
              ),
              if (_was case final w? when !_started)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 12, 4),
                  child: Row(children: [
                    Expanded(child: Text('You stopped at ${_time(w.gone)}.', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: look.ink))),
                    TextButton(onPressed: () => setState(() => _was = null), child: const Text('From the start')),
                    Pill('Go on', icon: Icons.play_arrow_rounded, onTap: _resume),
                  ]),
                ),
              if (_missing.isNotEmpty && !_started)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
                  child: Text('Not on this device, and only opens with a connection: ${_missing.take(3).join(', ')}${_missing.length > 3 ? ' and ${_missing.length - 3} more' : ''}', style: TextStyle(fontSize: 14, height: 1.35, color: look.quiet)),
                ),
              ListenableBuilder(listenable: _beat, builder: (context, _) => _bar(look, wide, TimeOfDay.now().format(context))),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _bar(Look look, bool wide, String day) {
    final gone = _gone, over = _whole > 0 && gone > _whole, p = _points.isEmpty ? null : _points[_at], red = look.dark ? const Color(0xFFF0A0A0) : const Color(0xFFB3363D);
    const flat = [FontFeature.tabularFigures()];
    final left = p?.minutes == null ? null : p!.minutes! * 60 - _spent[_at], behind = _started ? _behind : null;
    final said = [
      // A wrong tap on the clock would go unnoticed.
      if (_started && !_on) 'Stopped' else ...[
      // On a phone both have to fit beside each other.
      if (left != null) left >= 0 ? '${_time(left)} ${wide ? 'for this point' : 'here'}' : '${_time(-left)} over',
      // Half a minute either way is as planned.
      if (behind != null && behind.abs() >= 30 && _at > 0) behind > 0 ? '${_time(behind)} behind' : '${_time(-behind)} ahead',
      ],
    ].join(', ');
    final (now, of) = switch (_shows) {
      1 when _whole > 0 => (over ? '+${_time(gone - _whole)}' : _time((_whole - gone).ceil()), over ? ' over' : ' left'),
      2 => (day, ', ${_time(gone)}${_whole > 0 ? ' / ${_time(_whole)}' : ''}'),
      _ => (_time(gone), _whole > 0 ? ' / ${_time(_whole)}' : ''),
    };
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
              // On a phone this is the way to the points.
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _points.length > 1 ? _choose : null, child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  if (_recording) const Padding(padding: EdgeInsets.only(right: 5), child: Icon(Icons.fiber_manual_record_rounded, size: 12, color: Color(0xFFD04A52))),
                  Text(now, style: TextStyle(fontSize: wide ? 28 : 23, height: 1.15, fontWeight: FontWeight.w800, color: over ? red : look.ink, fontFeatures: flat)),
                  if (of.isNotEmpty) Text(of, style: TextStyle(fontSize: wide ? 17 : 14, fontWeight: FontWeight.w700, color: look.quiet, fontFeatures: flat)),
                ]),
                if (said.isNotEmpty) Text(said, style: TextStyle(fontSize: wide ? 15 : 13, fontWeight: FontWeight.w700, color: (left ?? 0) < 0 || _started && !_on ? red : look.quiet, fontFeatures: flat)),
              ])),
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
        context: _in,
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
