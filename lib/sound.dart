import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' show ln10, log, max, min;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';
import 'package:record/record.dart';
import 'package:sound_code/sound_code.dart';

import 'ears.dart';
import 'm4a.dart';
import 'said.dart';

/// The microphone and the speaker. Only made when first used; tests have
/// their own.
class Sound {
  AudioRecorder? _mic;
  AudioPlayer? _out;
  AudioRecorder get mic => _mic ??= AudioRecorder();

  Future<bool> allowed() => mic.hasPermission();
  Future<void> start(String path) => mic.start(const RecordConfig(numChannels: 1, bitRate: 64000), path: path);

  /// The sound itself as it comes, where Ark can make a file of it. Null where
  /// it can't: then [start] does both.
  SoundCode? get code => SoundCode.can ? const SoundCode() : null;
  Future<Stream<Uint8List>> listen(int rate) => mic.startStream(RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: rate, numChannels: 1));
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

/// How loud that is at its loudest, 0 to 1.
double loudest(Int16List s) {
  var top = 1;
  for (var i = 0; i < s.length; i += 8) {
    if (s[i].abs() > top) top = s[i].abs();
  }
  return (20 * log(top / 32768) / ln10 / 50 + 1).clamp(0.0, 1.0);
}

/// The same, eight times a second.
List<double> loudness(Int16List s, int rate) => [for (var i = 0, n = rate ~/ 8; i < s.length; i += n) loudest(Int16List.sublistView(s, i, min(s.length, i + n)))];

Int16List whole16(Float32List f) => Int16List.fromList([for (final v in f) (v * 32767).round().clamp(-32768, 32767)]);

/// A recording as it's handed over to be kept.
class Taped {
  const Taped(this.id, this.bytes, this.length, this.wave, this.said, this.of);
  final String id, wave, of;
  final Uint8List bytes;
  final Duration length;
  final Said said;
}

/// The recording that's being made. It goes on whatever screen is open.
class Tape extends ChangeNotifier {
  Tape(this.sound, this.folder, this.keep, {this.awake, this.ears, this.newId, this.dropped});

  /// How many pages show all of it: the small window isn't needed over those.
  final full = ValueNotifier(0);

  /// Told once the page is drawn, or taken away: not in the middle of it.
  void shown(bool on) => WidgetsBinding.instance.addPostFrameCallback((_) => full.value += on ? 1 : -1);
  final Sound sound;

  /// What writes the words down; null if that isn't wanted.
  final Ears? Function()? ears;
  final String Function()? newId;

  /// It was thrown away.
  final Future<void> Function(String id)? dropped;

  /// What it will be called among the recordings: known from the start, so a
  /// study can already hold it.
  String id = '';

  /// Where it's written meanwhile, each in a file of its own; gone as soon as
  /// it's kept, encrypted. One that couldn't be kept waits there.
  final String folder;
  String path = '';
  static final file = RegExp(r'^recording.*\.(m4a|aac)$');
  final Future<void> Function(Taped) keep;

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
  Duration get length => _heard ? Duration(milliseconds: _samples * 1000 ~/ _rate) : _clock.elapsed;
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
    id = newId?.call() ?? '';
    said = Said.empty;
    soon = '';
    _heard = false;
    final name = '$folder/recording-${DateTime.now().millisecondsSinceEpoch}-$id';
    path = '$name.m4a';
    try {
      if (!await sound.allowed()) return Platform.isWindows ? 'Windows doesn\'t let Ark use the microphone. Turn it on in Settings, Privacy, Microphone.' : 'Ark may not use the microphone. Allow it in the phone\'s settings for Ark.';
      await awake?.call(true).onError((_, _) {});
      if (!await _hear('$name.aac')) await sound.start(path);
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
    if (!on && going) notifyListeners();
  }

  static const _beat = 120;
  void _ticking() {
    _tick?.cancel();
    if (_heard) return; // it comes by itself
    final each = _unseen ? 8 : 1;
    _tick = Timer.periodic(Duration(milliseconds: _beat * each), (_) async {
      if (now != Taping.on) return;
      final l = await sound.level().onError((_, _) => 0);
      _loud(l, each);
    });
  }

  void _loud(double l, [int each = 1]) {
    for (var i = 0; i < each; i++) {
      levels.add(l);
      _all.add(l);
    }
    if (levels.length > 200) levels.removeRange(0, levels.length - 200);
    if (!_unseen) notifyListeners();
  }

  // The sound goes to the file and to what listens, piece by piece.

  static const _rate = 44100;
  bool _heard = false;
  int _samples = 0, _file = 0;
  StreamSubscription<Uint8List>? _in;
  Future<void> _put = Future.value();
  Object? _bad;
  final _few = BytesBuilder();

  /// Everything the microphone heard has come.
  Completer<void> _done = Completer();

  /// What's said so far, and the words that may still change.
  Said said = Said.empty;
  String soon = '';
  Ear? _ear;

  /// The last dozen or two words.
  String get latest {
    final last = said.turns.lastOrNull?.words ?? const <String>[], n = soon.isEmpty ? 0 : soon.split(' ').length;
    return [...last.skip((last.length - (16 - n).clamp(0, 16)).clamp(0, last.length)), if (n > 0) soon].join(' ');
  }

  /// Whether the words are being written down.
  bool get writes => _ear != null && !(_ear?.broke ?? true);

  Future<bool> _hear(String to) async {
    final code = sound.code;
    if (code == null) return false;
    try {
      _file = await code.begin(to, _rate);
    } catch (_) {
      return false; // the device makes the file by itself then
    }
    _samples = 0;
    _bad = null;
    _put = Future.value();
    _few.clear();
    final Stream<Uint8List> all;
    try {
      all = await sound.listen(_rate);
    } catch (_) {
      await code.end(_file).onError((_, _) {});
      File(to).delete().ignore();
      return false;
    }
    path = to;
    _heard = true;
    _done = Completer();
    _in = all.listen((b) => _piece(code, b), onError: (Object _) {}, onDone: () {
      if (!_done.isCompleted) _done.complete();
      // The microphone went, by itself: what there is, is kept.
      if (now == Taping.on) stop().ignore();
    });
    final writer = ears?.call();
    _waits = writer?.ready ?? false;
    writer?.listen((h) {
      said = said.and(h.turns);
      soon = h.soon;
      if (!_unseen) notifyListeners();
    }).then((e) {
      // What was said meanwhile isn't lost.
      for (final b in _early) {
        e?.hear(b, _rate).ignore();
      }
      _early.clear();
      _waits = false;
      if (!going || !_heard) return e?.stop();
      _ear = e;
      notifyListeners();
    }, onError: (Object _) {
      _early.clear();
      _waits = false;
    }).ignore();
    return true;
  }

  bool _waits = false;
  final _early = <Uint8List>[];

  void _piece(SoundCode code, Uint8List b) {
    _few.add(b);
    // About eight times a second, however small the pieces are.
    if (_few.length < _rate * 2 * _beat ~/ 1000) return;
    _send(code);
  }

  void _send(SoundCode code) {
    final all = _few.takeBytes(), n = all.length & ~1;
    if (n < all.length) _few.add(Uint8List.sublistView(all, n));
    if (n == 0) return;
    final pcm = Uint8List.fromList(Uint8List.sublistView(all, 0, n));
    _samples += n ~/ 2;
    _put = _put.then((_) => code.add(_file, pcm)).onError((e, _) {
      _bad ??= e;
    });
    if (_waits) {
      _early.add(pcm);
    } else {
      _ear?.hear(pcm, _rate).ignore();
    }
    _loud(loudest(Int16List.sublistView(pcm)));
  }

  // By itself: what's around it can't go to another thread.
  static Future<({Uint8List bytes, Duration length})?> _wrapped(String path) => Isolate.run(() => intoM4a(File(path).readAsBytesSync()));

  /// The file is finished, and the last words are heard.
  Future<Uint8List?> _whole({required bool wanted}) async {
    final code = sound.code!;
    await _done.future.timeout(const Duration(milliseconds: 600)).onError((_, _) {});
    _send(code);
    await _in?.cancel();
    _in = null;
    await _put;
    await code.end(_file).onError((e, _) {
      _bad ??= e;
    });
    final ear = _ear;
    _ear = null;
    if (ear != null && wanted) {
      // A slow device may still be at it; it isn't waited for for ever.
      await ear.end().timeout(Duration(seconds: 20 + length.inSeconds ~/ 4)).onError((_, _) {});
      if (soon.isNotEmpty) soon = '';
    }
    ear?.stop();
    if (!wanted) return null;
    final f = File(path);
    final made = await f.exists() ? await _wrapped(path) : null;
    if (made == null) throw StateError('${_bad ?? 'nothing came'}');
    return made.bytes;
  }

  Future<void> hold() async {
    await sound.pause();
    _tick?.cancel();
    _clock.stop();
    if (_heard) _send(sound.code!);
    _to(Taping.paused);
  }

  Future<void> on() async {
    await sound.resume();
    _clock.start();
    _ticking();
    _to(Taping.on);
  }

  /// Ends it and keeps it. Says what's wrong, or null.
  Future<String?> stop() => _end((length) async {
        final bytes = _heard ? await _whole(wanted: true) : await File(path).readAsBytes();
        await keep(Taped(id, bytes!, length, waveOf(_all), said, of));
      });
  Future<void> drop() => _end((_) async {
        if (_heard) await _whole(wanted: false);
        await dropped?.call(id);
      });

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
    _in?.cancel().ignore();
    _ear?.stop();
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

  /// Where nobody says anything for a while, and whether to pass over that.
  List<(Duration, Duration)> gaps = const [];
  bool skips = false;
  void skip(bool on) {
    skips = on;
    what.value = (null, false, false, Duration.zero, 0);
    notifyListeners();
  }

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
      if (skips) {
        for (final (a, z) in gaps) {
          if (d >= a && d < z) return seek(z).ignore();
        }
      }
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
