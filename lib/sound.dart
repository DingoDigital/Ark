import 'dart:async';
import 'dart:io';
import 'dart:math' show max;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

/// The microphone and the speaker. Only made when first used; tests have
/// their own.
class Sound {
  AudioRecorder? _mic;
  AudioPlayer? _out;
  AudioRecorder get mic => _mic ??= AudioRecorder();

  Future<bool> allowed() => mic.hasPermission();
  Future<void> start(String path) => mic.start(const RecordConfig(numChannels: 1, bitRate: 64000), path: path);
  Future<void> pause() => mic.pause();
  Future<void> resume() => mic.resume();
  Future<void> stop() => mic.stop();

  /// How loud it is now, 0 to 1.
  Future<double> level() async => ((await mic.getAmplitude()).current / 50 + 1).clamp(0.0, 1.0);

  /// Straight from memory: a recording is never on the disk in the clear.
  Future<void> play(Uint8List bytes, String type, {required void Function(Duration) at, required void Function(Duration) length, required void Function() done}) async {
    final p = _out ??= _player();
    _at = at;
    _length = length;
    _done = done;
    await p.play(BytesSource(bytes, mimeType: type));
  }

  void Function(Duration)? _at, _length;
  void Function()? _done;
  AudioPlayer _player() {
    final p = AudioPlayer();
    // By itself it asks at every frame, and so has the screen drawn 120 times a
    // second for as long as something plays.
    p.positionUpdater = TimerPositionUpdater(getPosition: p.getCurrentPosition, interval: const Duration(milliseconds: 200));
    p.onPositionChanged.listen((d) => _at?.call(d));
    p.onDurationChanged.listen((d) => _length?.call(d));
    p.onPlayerComplete.listen((_) => _done?.call());
    return p;
  }

  Future<void> hold() async => _out?.pause();
  Future<void> on() async => _out?.resume();
  Future<void> seek(Duration to) async => _out?.seek(to);
  Future<void> speed(double by) async => _out?.setPlaybackRate(by);
  Future<void> quiet() async => _out?.stop();
}

enum Taping { idle, on, paused, saving }

/// The recording that's being made. It goes on whatever screen is open.
class Tape extends ChangeNotifier {
  Tape(this.sound, this.folder, this.keep, {this.awake});
  final Sound sound;

  /// Where it's written meanwhile, each in a file of its own; gone as soon as
  /// it's kept, encrypted. One that couldn't be kept waits there.
  final String folder;
  String path = '';
  static final file = RegExp(r'^recording.*\.m4a$');
  final Future<void> Function(Uint8List bytes, Duration length, String wave) keep;

  /// Android stops a recording once the screen is off, unless told of it.
  final Future<void> Function(bool on)? awake;

  Taping now = Taping.idle;

  /// What it's a recording of, such as a talk; goes into its name.
  String of = '';
  bool _starting = false;
  final _clock = Stopwatch();
  final levels = <double>[], _all = <double>[];

  /// [all] as [n] digits from 0 to 9: how loud each part of it was.
  static String waveOf(List<double> all, [int n = 96]) => all.length < n ? '' : [for (var i = 0; i < n; i++) (all.sublist(i * all.length ~/ n, (i + 1) * all.length ~/ n).reduce(max) * 9).round().clamp(0, 9)].join();
  Timer? _tick;
  Duration get length => _clock.elapsed;
  bool get going => now != Taping.idle;

  void _to(Taping t) {
    now = t;
    notifyListeners();
  }

  /// Says what's wrong, or null.
  Future<String?> start({String of = ''}) async {
    if (going || _starting) return null;
    _starting = true;
    this.of = of;
    path = '$folder/recording-${DateTime.now().millisecondsSinceEpoch}.m4a';
    try {
      if (!await sound.allowed()) return Platform.isWindows ? 'Windows doesn\'t let Ark use the microphone. Turn it on in Settings, Privacy, Microphone.' : 'Ark may not use the microphone. Allow it in the phone\'s settings for Ark.';
      await awake?.call(true).onError((_, _) {});
      await sound.start(path);
    } catch (_) {
      await awake?.call(false).onError((_, _) {});
      return 'The recording couldn\'t start. Is a microphone connected?';
    } finally {
      _starting = false;
    }
    levels.clear();
    _all.clear();
    _clock
      ..reset()
      ..start();
    _ticking();
    _to(Taping.on);
    return null;
  }

  /// Nobody sees how loud it is: it's looked at once a second, and counts for
  /// that whole second.
  bool _unseen = false;
  set unseen(bool on) {
    _unseen = on;
    if (now == Taping.on) _ticking();
  }

  static const _beat = 120;
  void _ticking() {
    _tick?.cancel();
    final each = _unseen ? 8 : 1;
    _tick = Timer.periodic(Duration(milliseconds: _beat * each), (_) async {
      if (now != Taping.on) return;
      final l = await sound.level().onError((_, _) => 0);
      for (var i = 0; i < each; i++) {
        levels.add(l);
        _all.add(l);
      }
      if (levels.length > 200) levels.removeRange(0, levels.length - 200);
      if (!_unseen) notifyListeners();
    });
  }

  Future<void> hold() async {
    await sound.pause();
    _tick?.cancel();
    _clock.stop();
    _to(Taping.paused);
  }

  Future<void> on() async {
    await sound.resume();
    _clock.start();
    _ticking();
    _to(Taping.on);
  }

  /// Ends it and keeps it. Says what's wrong, or null.
  Future<String?> stop() => _end((length) async => keep(await File(path).readAsBytes(), length, waveOf(_all)));
  Future<void> drop() => _end((_) async {});

  Future<String?> _end(Future<void> Function(Duration length) work) async {
    if (now == Taping.idle || now == Taping.saving) return null;
    _clock.stop();
    _tick?.cancel();
    _to(Taping.saving);
    String? wrong;
    try {
      await sound.stop();
      await work(length);
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {
      wrong = 'The recording couldn\'t be saved. Ark tries again the next time it opens.';
    }
    await awake?.call(false).onError((_, _) {});
    _to(Taping.idle);
    return wrong;
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }
}

/// What's playing. It goes on whatever screen is open.
class Player extends ChangeNotifier {
  Player(this.sound);
  final Sound sound;
  String? id;
  bool playing = false, ended = false;
  Duration at = Duration.zero, length = Duration.zero;
  double speed = 1;

  /// What plays, apart from how far it is: that changes all the time, and
  /// concerns only what shows it.
  final what = ValueNotifier<(String?, bool, bool, Duration, double)>((null, false, false, Duration.zero, 1));
  @override
  void notifyListeners() {
    what.value = (id, playing, ended, length, speed);
    super.notifyListeners();
  }

  /// Told once, how long it turned out to be.
  void Function(String id, Duration length)? onLength;

  Future<void> play(String id, Uint8List bytes, String type, Duration length) async {
    this.id = id;
    this.length = length;
    at = Duration.zero;
    playing = true;
    ended = false;
    notifyListeners();
    await sound.play(bytes, type, at: (d) {
      if (!playing) return;
      at = d;
      notifyListeners();
    }, length: (d) {
      if (d <= Duration.zero || this.id != id) return;
      this.length = d;
      onLength?.call(id, d);
      notifyListeners();
    }, done: () {
      playing = false;
      ended = true;
      at = Duration.zero;
      notifyListeners();
    });
    if (speed != 1) await sound.speed(speed);
  }

  Future<void> hold() async {
    playing = false;
    notifyListeners();
    await sound.hold();
  }

  Future<void> on() async {
    playing = true;
    notifyListeners();
    await sound.on();
  }

  Future<void> seek(Duration to) async {
    at = to < Duration.zero ? Duration.zero : to > length ? length : to;
    notifyListeners();
    await sound.seek(at);
  }

  Future<void> atSpeed(double by) async {
    speed = by;
    notifyListeners();
    if (playing) await sound.speed(by);
  }

  Future<void> stop() async {
    id = null;
    playing = false;
    notifyListeners();
    await sound.quiet();
  }
}
