import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;

import 'ark.dart';
import 'ears.dart' show Slower;
import 'm4a.dart';
import 'reader/shelf.dart' show ShelfError;
import 'said.dart';
import 'sound.dart';
import 'vault/vault.dart' show VaultError;

/// Writes down what's said in recordings that are there already, one after the
/// other, and cuts pieces out of them.
class Scribe extends ChangeNotifier {
  Scribe(this.ark);
  final Ark ark;

  /// What's being written down and what waits for it, with how far it is.
  final going = <String, double>{};

  /// What came of it so far, to read along.
  (String, Said)? now;
  final wrong = <String, String>{};
  bool _busy = false;
  String? _stop;

  /// Nobody looks at the phone: it goes on once somebody does.
  bool get resting => _rest != null;
  Completer<void>? _rest;
  set resting(bool on) {
    if (on) {
      _rest ??= Completer();
    } else {
      _rest?.complete();
      _rest = null;
    }
  }

  /// A recording that's being made comes first, too.
  Future<void> _wait() async {
    while (!ark.closed && (resting || ark.tape.going)) {
      await (_rest?.future ?? Future<void>.delayed(const Duration(seconds: 2)));
    }
  }

  List<String> get _kept => [for (final s in (ark.vault.local('to hear') as List?) ?? const []) '$s'];

  /// What was asked for before Ark was closed.
  void back() {
    resting = false;
    for (final id in _kept) {
      going.putIfAbsent(id, () => 0);
    }
    unawaited(_go());
  }

  Future<void> ask(String id) async {
    if (going.containsKey(id)) return;
    wrong.remove(id);
    going[id] = 0;
    notifyListeners();
    await ark.vault.write(const [], local: {'to hear': [..._kept, id]});
    unawaited(_go());
  }

  Future<void> cancel(String id) async {
    _stop = id;
    going.remove(id);
    notifyListeners();
    await _done(id);
  }

  Future<void> _done(String id) => ark.vault.write(const [], local: {'to hear': [for (final s in _kept) if (s != id) s]});

  Future<void> _go() async {
    if (_busy || !ark.ears.ready) return;
    _busy = true;
    try {
      while (going.isNotEmpty && !ark.closed) {
        await _wait();
        if (going.isEmpty) break;
        final id = going.keys.first;
        _stop = null;
        final why = await _one(id);
        if (ark.closed) break; // from the start, the next time
        if (why != null && why.isNotEmpty) wrong[id] = why;
        going.remove(id);
        now = null;
        await _done(id);
        notifyListeners();
      }
    } finally {
      _busy = false;
      now = null;
    }
  }

  /// Empty if all is well, null if it was stopped.
  Future<String?> _one(String id) async {
    final c = ark.clips.where((c) => c.id == id).firstOrNull;
    if (c == null) return '';
    if (!ark.vault.holds(c.file)) return 'The sound isn\'t on this device.';
    try {
      final s = await ark.ears.read(await ark.vault.file(c.file), stop: () => _stop == id || ark.closed, wait: _wait, far: (f, s) {
        if (!going.containsKey(id)) return;
        going[id] = f;
        now = (id, s);
        notifyListeners();
      });
      if (s == null) return null;
      if (s.isEmpty) return 'No words were heard in it.';
      // Names that were given to its voices before stay.
      await ark.sayIn(id, Said(s.turns, ark.saidIn(id)?.names ?? const {}));
      return '';
    } on VaultError catch (e) {
      return e.message;
    } catch (_) {
      return 'This device can\'t read that kind of sound file.';
    }
  }

  /// A new recording of only [keep] of [c]. The old one stays as it is.
  Future<String> cut(Recorded c, List<(Duration, Duration)> keep, String title) async {
    final code = ark.sound.code;
    if (code == null) throw const ShelfError('Ark can\'t cut recordings on this device.');
    const rate = 44100;
    final path = '${ark.folder}/cut-${DateTime.now().microsecondsSinceEpoch}.aac', f = await code.open(await ark.vault.file(c.file)), all = <double>[];
    final slower = f.rate == rate ? null : Slower(f.rate, rate);
    try {
      final to = await code.begin(path, rate);
      try {
        for (final (from, until) in keep) {
          const piece = Duration(seconds: 20);
          for (var at = from; at < until; at += piece) {
            final pcm = await code.read(f.id, at, at + piece < until ? at + piece : until);
            if (pcm.isEmpty) break;
            final s = Int16List.sublistView(pcm), out = slower == null ? s : whole16(slower.take(s));
            all.addAll(loudness(out, rate));
            await code.add(to, Uint8List.sublistView(out));
          }
        }
      } finally {
        await code.end(to);
      }
      final made = intoM4a(await File(path).readAsBytes());
      if (made == null) throw PlatformException(code: 'sound');
      return await ark.addAudio(made.bytes, title, 'm4a', length: made.length, wave: Tape.waveOf(all), said: ark.saidIn(c.id)?.cut(keep) ?? Said.empty);
    } finally {
      await code.close(f.id);
      File(path).delete().ignore();
    }
  }
}
