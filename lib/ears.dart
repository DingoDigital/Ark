import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:sherpa_onnx/sherpa_onnx.dart' as so;
import 'package:sound_code/sound_code.dart';

import 'reader/shelf.dart' show NoLine, NoRoom, ShelfError;
import 'said.dart';
import 'update.dart' show isWhole;

/// What turns speech into words, and tells voices apart. It's fetched once and
/// then works without a connection: no sound ever leaves the device.
/// The words: Kroko (Banafo), CC BY-SA. The voices: WeSpeaker, CC BY 4.0.
class Ears extends ChangeNotifier {
  Ears(this.folder, {this.ask = _web, this.lib, this.code = const SoundCode()});
  final String folder;
  final Future<(int, Stream<List<int>>)> Function(Uri, int from) ask;
  final SoundCode code;

  /// Where the library lies, for the tests; else the app brings it.
  final String? lib;

  static const _kroko = 'https://huggingface.co/csukuangfj/sherpa-onnx-streaming-zipformer-en-kroko-2025-08-06/resolve/572aaf4e2e0c603c3fc2a574d096e755a178faa1';
  static const _voices = 'https://huggingface.co/csukuangfj/speaker-embedding-models/resolve/7829dca2f727a909e19d85983779c16db91a8f98';
  static const parts = [
    ('tokens.txt', '$_kroko/tokens.txt', 6310, '396dbeb5f4858875690716084f54e90d339679d0ba3e6b5b584f3d7589254d2d'),
    ('joiner.onnx', '$_kroko/joiner.onnx', 336817, 'd406f616736350e2a7df3e39398b78eb2fc1a2ca6973a19d3853fa3227e25b52'),
    ('decoder.onnx', '$_kroko/decoder.onnx', 617488, '455ba38466fce8d5a57e7db68a323b684079ca4d9e1dd93a740d9b2429aae3b1'),
    ('encoder.onnx', '$_kroko/encoder.onnx', 70092599, 'd4881c57449d581e0770fd53fa66c2fdc6cd167d92ece7c715e603defc96d9d4'),
    ('voices.onnx', '$_voices/wespeaker_en_voxceleb_CAM%2B%2B.onnx', 29281675, '00eddc01af58afef93d870df1138e41711619b4b7c1c505b48106ee003daa833'),
  ];
  static final size = parts.fold(0, (a, p) => a + p.$3);

  /// 32 or 64 bits, phone or PC: everywhere but where the library isn't.
  bool get can => Platform.isAndroid || Platform.isIOS || Platform.isWindows;

  bool _here = false;
  bool get ready => _here;

  /// How much of it is here while it comes, 0 to 1; null while nothing does.
  double? coming;
  String wrong = '';
  bool _stop = false;

  Future<void> look() async {
    final was = _here;
    _here = true;
    for (final (name, _, n, _) in parts) {
      final f = File('$folder/$name');
      if (!await f.exists() || await f.length() != n) _here = false;
    }
    if (was != _here) notifyListeners();
  }

  /// Fetches what's missing; goes on where it was broken off. True once it's here.
  Future<bool> fetch() async {
    if (_here || coming != null) return _here;
    _stop = false;
    wrong = '';
    coming = 0;
    notifyListeners();
    try {
      await Directory(folder).create(recursive: true);
      var had = 0;
      for (final (name, url, n, sum) in parts) {
        final f = File('$folder/$name'), part = File('$folder/$name.part');
        if (!await f.exists() || await f.length() != n) {
          for (var tries = 0;; tries++) {
            final at = await part.exists() ? await part.length() : 0;
            try {
              await _more(Uri.parse(url), part, at, n, had);
              break;
            } on FileSystemException {
              rethrow;
            } on IOException {
              if (_stop || tries >= 4) throw const NoLine();
            } on TimeoutException {
              if (_stop || tries >= 4) throw const NoLine();
            }
            // Something came: then it's only slow.
            if (await part.exists() && await part.length() > at) tries = 0;
            await Future<void>.delayed(Duration(seconds: 1 << min(tries, 3)));
          }
          if (_stop) break;
          if (!await isWhole(part.path, n, sum)) {
            await part.delete();
            throw const ShelfError('It didn\'t come whole. Try again.');
          }
          await part.rename(f.path);
        }
        had += n;
      }
    } on ShelfError catch (e) {
      wrong = e.message;
    } on FileSystemException catch (e) {
      wrong = const {28, 39, 112, 122}.contains(e.osError?.errorCode) ? const NoRoom().message : 'It couldn\'t be kept on this device. Try again.';
    } catch (_) {
      wrong = 'That didn\'t work. Try again.';
    }
    coming = null;
    await look();
    notifyListeners();
    return _here;
  }

  void halt() => _stop = true;

  Future<void> _more(Uri u, File part, int at, int n, int had) async {
    if (at >= n) return at > n ? part.delete().then((_) {}) : null;
    final (from, bytes) = await ask(u, at);
    final out = await part.open(mode: from == 0 ? FileMode.write : FileMode.append);
    var now = from;
    try {
      await for (final b in bytes.timeout(const Duration(seconds: 30))) {
        if (_stop) return;
        await out.writeFrom(b);
        now += b.length;
        final p = (had + now) / size;
        if (p - (coming ?? 0) > .004) {
          coming = p;
          notifyListeners();
        }
      }
    } finally {
      await out.close();
    }
    if (now < n) throw const HttpException('short');
  }

  static Future<(int, Stream<List<int>>)> _web(Uri u, int from) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    final q = await client.getUrl(u);
    if (from > 0) q.headers.set('range', 'bytes=$from-');
    final a = await q.close().timeout(const Duration(seconds: 30));
    client.close();
    if (a.statusCode != 200 && a.statusCode != 206) throw HttpException('${a.statusCode}');
    return (a.statusCode == 206 ? from : 0, a);
  }

  /// Takes it off the device again.
  Future<void> drop() async {
    halt();
    final d = Directory(folder);
    if (await d.exists()) await d.delete(recursive: true);
    await look();
  }

  /// Begins to listen. Null if it isn't here.
  Future<Ear?> listen(void Function(Heard) on) async => ready ? Ear.start(folder, on, lib: lib) : null;

  /// What's said in a whole sound file, from any device. [far]: how far it is.
  /// Null if it was told to stop.
  Future<Said?> read(Uint8List bytes, {void Function(double, Said)? far, bool Function()? stop, Future<void> Function()? wait}) async {
    final f = await code.open(bytes);
    var said = Said.empty;
    final ear = await listen((h) => said = said.and(h.turns));
    if (ear == null) {
      await code.close(f.id);
      return null;
    }
    try {
      // A file doesn't always know how long it is: on until nothing comes.
      const piece = Duration(seconds: 20);
      for (var at = Duration.zero;; at += piece) {
        await wait?.call();
        if (stop?.call() ?? false) return null;
        final pcm = await code.read(f.id, at, at + piece);
        if (pcm.isEmpty) break;
        await ear.hear(pcm, f.rate);
        if (f.length > Duration.zero) far?.call((at.inMilliseconds / f.length.inMilliseconds).clamp(0, 1), said);
        if (at > const Duration(hours: 24)) break;
      }
      await ear.end();
      return said;
    } finally {
      ear.stop();
      await code.close(f.id);
    }
  }
}

/// [turns] are settled; [soon] is what's being said, which may still change.
class Heard {
  const Heard(this.turns, this.soon);
  final List<Turn> turns;
  final String soon;
}

/// One listening, on a thread of its own.
class Ear {
  Ear._(this._to, this._from, this._thread, this._on) {
    _from.listen((m) {
      switch (m) {
        case 'done':
          _waiting.isEmpty ? null : _waiting.removeAt(0).complete();
        case (final List<Turn> turns, final String soon):
          _on(Heard(turns, soon));
        case [_, _]: // it broke down
          for (final w in _waiting) {
            w.completeError(PlatformException(code: 'ears', message: '${m[0]}'));
          }
          _waiting.clear();
          broke = true;
      }
    });
  }
  final SendPort _to;
  final ReceivePort _from;
  final Isolate _thread;
  final void Function(Heard) _on;
  final _waiting = <Completer<void>>[];
  bool broke = false;

  static Future<Ear> start(String folder, void Function(Heard) on, {String? lib}) async {
    final first = ReceivePort(), from = ReceivePort();
    final thread = await Isolate.spawn(_work, (first.sendPort, from.sendPort, folder, lib), onError: from.sendPort, debugName: 'ears');
    final to = await Future.any<Object?>([first.first, Future.delayed(const Duration(seconds: 40))]);
    if (to is! SendPort) {
      thread.kill(priority: Isolate.immediate);
      from.close();
      throw PlatformException(code: 'ears', message: '${to ?? 'too slow'}');
    }
    return Ear._(to, from, thread, on);
  }

  /// How much was said and not yet listened to, in pieces.
  int get behind => _waiting.length;

  /// Samples of 16 bits, one channel. Done once they've been listened to; while
  /// recording nobody waits for that.
  Future<void> hear(Uint8List pcm, int rate) => _ask((TransferableTypedData.fromList([pcm]), rate));

  /// The last words.
  Future<void> end() => _ask('end');

  Future<void> _ask(Object what) {
    if (broke) return Future.value();
    final c = Completer<void>();
    _waiting.add(c);
    _to.send(what);
    return c.future;
  }

  void stop() {
    // By itself, so that it gives back its memory; killed it couldn't.
    _to.send('stop');
    for (final w in _waiting) {
      w.complete();
    }
    _waiting.clear();
    broke = true;
    _from.close();
  }

  Isolate get thread => _thread;

  static void _work((SendPort, SendPort, String, String?) m) {
    final (first, out, folder, lib) = m;
    final _Listener l;
    try {
      so.initBindings(lib);
      l = _Listener(folder, out);
    } catch (e) {
      first.send('$e');
      return;
    }
    final inbox = ReceivePort();
    first.send(inbox.sendPort);
    inbox.listen((m) {
      switch (m) {
        case (final TransferableTypedData t, final int rate):
          l.hear(t.materialize().asInt16List(), rate);
          out.send('done');
        case 'end':
          l.end();
          out.send('done');
        case 'stop':
          l.free();
          inbox.close();
      }
    });
  }
}

/// Sound of any rate as [to] samples a second, in any pieces. What's too high
/// for that is taken out first: it would come back as noise.
class Slower {
  Slower(this.from, this.to) {
    final cut = min(1.0, to / from) * .92;
    for (var p = 0; p < _fine; p++) {
      for (var k = 0; k < _wide * 2; k++) {
        final x = k - _wide + 1 - p / _fine, a = pi * x * cut;
        final sinc = x.abs() < 1e-9 ? cut : sin(a) / (pi * x), w = .5 + .5 * cos(pi * x / (_wide + 1));
        _by[p * _wide * 2 + k] = sinc * w;
      }
    }
  }
  static const _wide = 24, _fine = 64;
  final int from, to;
  final _by = Float64List(_wide * 2 * _fine);
  var _had = Float32List(_wide);

  /// Where the next sample is, counted from the start of [_had].
  double _at = _wide * 1.0;

  Float32List take(Int16List pcm) {
    final all = Float32List(_had.length + pcm.length)..setAll(0, _had);
    for (var i = 0; i < pcm.length; i++) {
      all[_had.length + i] = pcm[i] / 32768;
    }
    if (from == to) {
      _had = Float32List(0);
      return all;
    }
    final out = <double>[], step = from / to;
    while (_at + _wide < all.length) {
      final i = _at.floor(), p = ((_at - i) * _fine).floor() * _wide * 2;
      var s = 0.0;
      for (var k = 0; k < _wide * 2; k++) {
        s += all[i - _wide + 1 + k] * _by[p + k];
      }
      out.add(s);
      _at += step;
    }
    final keep = max(0, _at.floor() - _wide);
    _had = Float32List.fromList(Float32List.sublistView(all, min(keep, all.length)));
    _at -= min(keep, all.length);
    return Float32List.fromList(out);
  }
}

class _Listener {
  _Listener(String dir, this.out)
      : words = so.OnlineRecognizer(so.OnlineRecognizerConfig(
          model: so.OnlineModelConfig(
            transducer: so.OnlineTransducerModelConfig(encoder: '$dir/encoder.onnx', decoder: '$dir/decoder.onnx', joiner: '$dir/joiner.onnx'),
            tokens: '$dir/tokens.txt',
            debug: false,
          ),
          rule1MinTrailingSilence: 2.4,
          rule2MinTrailingSilence: .8,
          rule3MinUtteranceLength: 1e6,
        )),
        voices = so.SpeakerEmbeddingExtractor(config: so.SpeakerEmbeddingExtractorConfig(model: '$dir/voices.onnx', debug: false)) {
    stream = words.createStream();
  }
  final SendPort out;
  final so.OnlineRecognizer words;
  final so.SpeakerEmbeddingExtractor voices;
  late so.OnlineStream stream;

  /// What the stream has heard since it was made, and where that began.
  final _sound = <Float32List>[];
  static const _rate = 16000;
  int _have = 0, _from = 0;
  String _soon = '';
  int _lastLook = 0;

  Slower? _slower;
  void hear(Int16List pcm, int rate) {
    if (_slower?.from != rate) _slower = Slower(rate, _rate);
    final all = _slower!.take(pcm);
    // In small steps, so that a pause is seen where it is.
    const step = _rate ~/ 5;
    for (var i = 0; i < all.length; i += step) {
      _take(Float32List.sublistView(all, i, min(all.length, i + step)));
      if (words.isEndpoint(stream)) {
        _settle();
      } else if (_have - _lastLook > _rate ~/ 2) {
        _lastLook = _have;
        final said = words.getResult(stream).text.trim();
        if (said != _soon) out.send((const <Turn>[], _soon = said));
        // Somebody who never pauses: what's certain is taken in between.
        if (_have > 40 * _rate) _settle(all: false);
      }
    }
  }

  void _take(Float32List f) {
    _sound.add(f);
    _have += f.length;
    stream.acceptWaveform(samples: f, sampleRate: _rate);
    _run();
  }

  void _run() {
    while (words.isReady(stream)) {
      words.decode(stream);
    }
  }

  /// The words so far, each with its beginning and end in seconds.
  List<(String, double, double)> _now() {
    final r = words.getResult(stream), all = <(String, double, double)>[];
    for (var i = 0; i < r.tokens.length && i < r.timestamps.length; i++) {
      final t = r.tokens[i], at = r.timestamps[i], opens = t.startsWith(' ') || t.startsWith('\u2581'), bare = t.replaceAll(RegExp('[ \u2581]'), '');
      if (bare.isEmpty && !opens) continue;
      if (opens || all.isEmpty) {
        all.add((bare, at, at + .12));
      } else {
        all.last = (all.last.$1 + bare, bare.contains(RegExp(r'[\p{L}\p{N}]', unicode: true)) && all.last.$1.isEmpty ? at : all.last.$2, at + .12);
      }
    }
    return [for (final w in all) if (w.$1.isNotEmpty) w];
  }

  static const _pause = .45;
  void _settle({bool all = true}) {
    var ws = _now();
    double? until;
    if (!all) {
      // At the longest pause of the later half; what comes after is heard again.
      var best = .18;
      for (var i = ws.length ~/ 2; i < ws.length - 2; i++) {
        final gap = ws[i + 1].$2 - ws[i].$3;
        if (gap > best) {
          best = gap;
          until = ws[i].$3 + gap / 2;
        }
      }
      if (until == null && _have < 70 * _rate) return;
      until ??= ws.isEmpty ? _have / _rate : ws.last.$2 - .1;
      ws = [for (final w in ws) if (w.$2 < until) w];
    }
    final base = _from / _rate, pcm = _sound.isEmpty ? Float32List(0) : Float32List(_have), turns = <Turn>[];
    var k = 0;
    for (final s in _sound) {
      pcm.setAll(k, s);
      k += s.length;
    }
    for (var a = 0, z = 1; a < ws.length; a = z++) {
      while (z < ws.length && ws[z].$2 - ws[z - 1].$3 < _pause) {
        z++;
      }
      final some = ws.sublist(a, z), who = _who(pcm, some.first.$2 - .1, some.last.$3 + .2);
      turns.add(Turn(who, [for (final w in some) w.$1], [for (final w in some) ((base + w.$2) * 100).round()]));
    }
    // Afresh, then times stay exact. Somebody may have begun to speak again
    // already: everything since shortly after the last word is heard once more.
    until ??= max(ws.isEmpty ? 0 : ws.last.$3 + .25, _have / _rate - 1.5);
    final keep = max(0, _have - (until * _rate).round());
    final tail = Float32List.fromList(Float32List.sublistView(pcm, pcm.length - keep));
    _from += _have - keep;
    _sound.clear();
    _have = _lastLook = 0;
    stream.free();
    stream = words.createStream();
    _take(tail);
    _soon = '';
    out.send((turns, ''));
  }

  void end() {
    _take(Float32List(_rate * 7 ~/ 10));
    stream.inputFinished();
    _run();
    _settle();
  }

  // Voices: how each sounds so far, and how long it was heard.
  final _known = <(Float64List, double)>[];
  int _spoke = 0;

  int _who(Float32List pcm, double from, double to) {
    final end = pcm.length / _rate, a = max(0.0, from), z = min(end, max(to, a + .8)), secs = z - a;
    if (secs < .3) return _spoke;
    final s = voices.createStream()..acceptWaveform(samples: Float32List.sublistView(pcm, (a * _rate).round(), min(pcm.length, (z * _rate).round())), sampleRate: _rate);
    s.inputFinished();
    final got = voices.isReady(s) ? voices.compute(s) : Float32List(0);
    s.free();
    final long = sqrt(got.fold(0.0, (x, v) => x + v * v));
    if (long == 0) return _spoke;
    var best = -1, near = -1.0;
    for (final (i, (v, _)) in _known.indexed) {
      var dot = 0.0, l = 0.0;
      for (var k = 0; k < v.length; k++) {
        dot += v[k] * got[k];
        l += v[k] * v[k];
      }
      final c = dot / long / sqrt(l);
      if (c > near) (best, near) = (i, c);
    }
    // A word or two don't say much about a voice: then it takes more to be a new one.
    final enough = secs > 3 ? .45 : secs > 1.5 ? .4 : .3;
    if (near < enough && (_known.length < 12 || best < 0)) {
      if (secs < 1.2 && _known.isNotEmpty) return _spoke;
      _known.add((Float64List.fromList([for (final g in got) g / long * secs]), secs));
      return _spoke = _known.length - 1;
    }
    final (v, had) = _known[best];
    for (var k = 0; k < v.length; k++) {
      v[k] += got[k] / long * secs;
    }
    _known[best] = (v, had + secs);
    return _spoke = best;
  }

  void free() {
    stream.free();
    words.free();
    voices.free();
  }
}
