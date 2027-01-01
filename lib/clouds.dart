import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart' show SecretKey;
import 'package:flutter/foundation.dart';

import 'ark.dart';
import 'reader/hands.dart';
import 'vault/change.dart';
import 'vault/keys.dart';
import 'vault/relay.dart';
import 'vault/sync.dart';
import 'vault/vault.dart';

/// Where the sound of a recording is, seen from this device.
enum Whereabouts { here, cloud, elsewhere }

/// Recordings he put in the cloud, each because he said so. They have a box of
/// their own, apart from the one for the notes: full, it stops nothing else,
/// and a device fetches only what's played there. Sealed in pieces before they
/// leave; the record says which letters they are. See docs/SYNC.md.
class Clouds extends ChangeNotifier {
  Clouds(this.ark);
  final Ark ark;

  /// A test has its own.
  Future<Store> Function(Secret secret)? open;

  static const piece = 950000, room = 500000000, largest = 200000000;

  /// How far each is, from 0 to 1, and whether it goes up.
  final going = <String, ({bool up, double part})>{};

  /// Why one that goes up isn't there yet.
  final trouble = <String, String>{};
  final _stop = <String>{};
  Store? _store;
  Timer? _again, _full;
  bool _busy = false, _closed = false, _away = false;
  int _misses = 0;

  /// How often the line was found to be down.
  int _down = 0;

  Future<Store> _box() async => _store ??= await (open ?? (s) => Relay.open(s, host: ark.host ?? Relay.home, box: 'recordings'))(ark.secret);

  static Map<String, Object?>? _of(Record? r) => r?['cloud'] is Map ? (r!['cloud']! as Map).cast<String, Object?>() : null;
  bool has(String id) => _of(ark.records['audio/$id'])?['on'] == true;
  Whereabouts where(Recorded c) => ark.vault.holds(c.file) ? Whereabouts.here : has(c.id) ? Whereabouts.cloud : Whereabouts.elsewhere;

  /// What they take up there, also those that were deleted and could come back.
  int get used => [for (final r in ark.records.everyone('audio')) if (_of(r) != null) r['size'] as int? ?? 0].fold(0, (a, b) => a + b);

  // What's on its way: which letters of it are there already.
  // Kept here and written from here: read back each time, two at once lose one.
  late final _waits = <String, Object?>{...?(ark.vault.local('cloud up') as Map?)?.cast<String, Object?>()};
  Map<String, Object?> get _waiting => {..._waits};
  bool waits(String id) => _waits.containsKey(id);
  Future<void> _keep(String id, Map<String, Object?>? how) {
    how == null ? _waits.remove(id) : _waits[id] = how;
    return ark.vault.write(const [], local: {'cloud up': {..._waits}});
  }

  /// Puts [c] in the cloud. Says what's wrong, or null; without a connection
  /// it goes up once there is one.
  Future<String?> put(Recorded c) async {
    final r = ark.records['audio/${c.id}'], was = _of(r);
    if (has(c.id) || waits(c.id)) return null;
    if (c.size > largest) return 'This one is too large for the cloud: ${c.size ~/ 1000000} MB, and ${largest ~/ 1000000} is the most.';
    // Taken out before, and still lying there.
    if (was != null) {
      try {
        final last = (was['at']! as List).cast<int>().last, got = await (await _box()).after(last - 1);
        if (got.epoch == was['epoch'] && got.letters.any((l) => l.number == last)) {
          await _mark(c.id, {...was, 'on': true});
          notifyListeners();
          return null;
        }
      } catch (_) {
        _hang();
        return 'No connection. Try again once there is one.';
      }
    }
    final coming = [for (final id in _waiting.keys) ark.records['audio/$id']?['size'] as int? ?? 0].fold(0, (a, b) => a + b);
    if (used + coming + c.size > room) return 'There\'s no room for it in the cloud. Take another one out first.';
    await _keep(c.id, const {'epoch': '', 'at': <int>[]});
    notifyListeners();
    unawaited(go());
    return null;
  }

  Future<void> _mark(String id, Map<String, Object?>? cloud) => ark.save([(kind: 'audio', id: id, fields: {'cloud': cloud})]);

  /// A phone in a pocket: what's on its way is finished, nothing more is begun,
  /// and nothing is tried again.
  set resting(bool on) {
    _away = on;
    _hands.resting = on;
    if (!on) return;
    _again?.cancel();
    _full?.cancel();
  }

  void _later() {
    if (_closed || _away || (_again?.isActive ?? false)) return;
    _misses = min(_misses + 1, 8);
    _again = Timer(Duration(seconds: min(1800, 15 << _misses)), go);
  }

  /// Sends what's waiting, one after the other, and brings what was asked for.
  Future<void> go() async {
    if (_closed) return;
    _again?.cancel();
    _full?.cancel();
    _bring();
    if (_busy || _waiting.isEmpty) return;
    _busy = true;
    // What the cloud has no room for doesn't hold up a smaller one.
    int? tooMuch;
    int size(String id) => ark.records['audio/$id']?['size'] as int? ?? 0;
    try {
      // Whether there's a connection at all, before a whole recording is opened.
      if (_misses > 0) await (await _box()).after(0x7fffffff);
      while (!_closed && !_away) {
        final id = _waiting.keys.where((id) => tooMuch == null || size(id) < tooMuch).firstOrNull;
        if (id == null) break;
        final r = ark.records['audio/$id'], file = '${r?['file'] ?? ''}';
        if (r == null || r.gone || !await ark.vault.hasFile(file)) {
          await _keep(id, null);
          continue;
        }
        try {
          await _up(id, file);
          _misses = 0;
        } on Refused catch (e) {
          if (!e.full) rethrow;
          tooMuch = size(id);
        }
      }
      if (tooMuch != null && !_closed && !_away) {
        for (final id in _waiting.keys) {
          trouble[id] = 'The cloud is full';
        }
        // Until something is taken out; another device may do that as well.
        _full = Timer(const Duration(hours: 6), go);
      }
    } catch (e) {
      if (_closed) return;
      for (final id in _waiting.keys) {
        trouble[id] = 'Goes up once there\'s a connection';
      }
      _hang();
      _later();
    } finally {
      _busy = false;
      // Not after all, said while it couldn't go on.
      for (final id in _closed ? const <String>[] : [..._stop]) {
        _stop.remove(id);
        going.remove(id);
        await cancel(id);
      }
      if (!_closed) {
        going.removeWhere((_, g) => g.up);
        notifyListeners();
      }
    }
  }

  void _hang() {
    final s = _store;
    _store = null;
    if (s is Relay) s.close();
  }

  void _step(String id, bool up, double part) {
    if (_closed) return;
    going[id] = (up: up, part: part);
    notifyListeners();
  }

  static List<int> _about(String file, int i, int of) => utf8.encode('$file $i of $of');

  // Beside the screen: a piece is near a megabyte. Apart from the rest, so
  // nothing but the piece itself is sent there.
  static Future<Uint8List> _sealed(Uint8List clear, SecretKey key, List<int> about) {
    final own = Uint8List.fromList(clear); // a view would take the whole recording along
    return beside(own.length, key, (k) => seal(own, k, about));
  }

  static Future<Uint8List?> _unsealed(Uint8List sealed, SecretKey key, List<int> about) => beside(sealed.length, key, (k) => unseal(sealed, k, about));

  Future<void> _up(String id, String file) async {
    final had = (_waiting[id]! as Map).cast<String, Object?>();
    var epoch = had['epoch']! as String, at = [...(had['at']! as List).cast<int>()];
    trouble.remove(id);
    final bytes = await ark.vault.file(file), of = (bytes.length / piece).ceil();
    _step(id, true, at.length / of);
    final store = await _box(), key = await ark.secret.key('recordings');
    while (at.length < of) {
      final i = at.length, sealed = await _sealed(Uint8List.sublistView(bytes, i * piece, min(bytes.length, (i + 1) * piece)), key, _about(file, i, of));
      if (_closed) return;
      final to = await store.post([sealed]);
      // Emptied or replaced meanwhile: then from the start.
      if (at.isNotEmpty && to.epoch != epoch) at = [];
      if (at.isNotEmpty || i == 0) at.add(to.newest);
      epoch = to.epoch;
      if (_stop.remove(id)) {
        await _keep(id, null);
        going.remove(id);
        unawaited(_clear(at).then((_) {}, onError: (_) {}));
        return;
      }
      await _keep(id, {'epoch': epoch, 'at': at});
      _step(id, true, at.length / of);
    }
    await _mark(id, {'epoch': epoch, 'at': at, 'on': true});
    await _keep(id, null);
    going.remove(id);
    if (!_closed) notifyListeners();
  }

  /// Not after all, while it's still on its way.
  Future<void> cancel(String id) async {
    if (going[id]?.up ?? false) {
      _stop.add(id);
      return;
    }
    final at = ((_waiting[id] as Map?)?['at'] as List?)?.cast<int>() ?? const [];
    await _keep(id, null);
    trouble.remove(id);
    notifyListeners();
    unawaited(_clear(at).then((_) {}, onError: (_) {}));
  }

  /// Brings the sound here. Says what's wrong, or null. As many as are asked
  /// for come two at a time; the one he wants to hear [now] doesn't wait for
  /// those. Without a connection they come once there is one.
  Future<String?> fetch(Recorded c, {bool now = false}) {
    if (now) _hands.hurry(c.id);
    final down = _down;
    if (_coming[c.id] == null && !ark.vault.holds(c.file) && has(c.id)) {
      _step(c.id, false, 0);
      _want(c.id, true);
    }
    return _coming[c.id] ??= _hands.take<String?>(() async => _closed ? null : await _fetch(c, down), key: c.id, first: now).whenComplete(() {
      _coming.remove(c.id); // not given back: it would wait for itself
    });
  }

  late final _hands = Hands()..saves = ark.native.sparing;
  final _coming = <String, Future<String?>>{};

  /// What was asked for and isn't here yet, also after Ark was closed.
  /// Each on its own: all at once in one list would write that list for every one.
  late final _wanted = {...?(ark.vault.local('cloud down') as List?)?.cast<String>(), ...ark.vault.locals('cloud down ').keys};
  void _want(String id, bool on) {
    if (!(on ? _wanted.add(id) : _wanted.remove(id))) return;
    final old = ark.vault.local('cloud down') != null; // as it was before 0.15.4
    ark.vault.write(const [], local: {
      if (old) 'cloud down': null,
      if (old) for (final w in _wanted) 'cloud down $w': true,
      'cloud down $id': on ? true : null,
    }).ignore();
  }

  void _bring() {
    final all = [..._wanted];
    if (all.isEmpty) return;
    final clips = {for (final c in ark.clips) c.id: c};
    for (final id in all) {
      final c = clips[id];
      if (c == null || !has(id) || ark.vault.holds(c.file)) {
        _want(id, false);
      } else if (_coming[id] == null) {
        fetch(c).ignore();
      }
    }
  }

  // Each piece waits on the disk as it came, sealed: a long one isn't held in
  // memory, and goes on where it stopped.
  Directory get _pieces => Directory('${ark.folder}/coming');
  File _pieceOf(Recorded c, int number) => File('${_pieces.path}/${c.file}-$number');
  Future<void> _clean(bool Function(String name) which) async {
    if (!await _pieces.exists()) return;
    await for (final f in _pieces.list()) {
      if (f is File && which(f.path.split(RegExp(r'[/\\]')).last)) await f.delete().onError((_, _) => f);
    }
  }

  static const _offline = 'No connection. It comes once there is one.';
  Future<String?> _fetch(Recorded c, int down) async {
    if (ark.vault.holds(c.file)) {
      _want(c.id, false);
      return null;
    }
    final cloud = _of(ark.records['audio/${c.id}']);
    if (cloud == null || cloud['on'] != true) return 'The sound of this recording is on ${ark.nameOf(c.on)}, and not in the cloud.';
    final at = (cloud['at']! as List).cast<int>(), here = <int>{};
    try {
      // The one before it found no line since this was asked for: the rest
      // needn't each find that out.
      if (_down != down) return _offline;
      await _pieces.create(recursive: true);
      for (final (i, n) in at.indexed) {
        if (await _pieceOf(c, n).exists()) here.add(i);
      }
      _step(c.id, false, here.length / at.length);
      final store = await _box(), key = await ark.secret.key('recordings');
      for (var i = 0; i < at.length; i++) {
        if (here.contains(i)) continue;
        final got = await store.after(at[i] - 1);
        if (_closed) return null;
        if (got.epoch != cloud['epoch']) return await _lost(c, 'It isn\'t in the cloud any more. Put it there again from ${ark.nameOf(c.on)}.');
        for (final l in got.letters) {
          final n = at.indexOf(l.number);
          if (n < 0 || here.contains(n)) continue;
          final f = _pieceOf(c, l.number), part = File('${f.path}.part');
          await part.writeAsBytes(l.sealed);
          await part.rename(f.path);
          here.add(n);
        }
        if (!here.contains(i)) return await _lost(c, 'It isn\'t whole in the cloud any more. Put it there again from ${ark.nameOf(c.on)}.');
        _step(c.id, false, here.length / at.length);
      }
      final all = BytesBuilder(copy: false);
      for (final (i, n) in at.indexed) {
        final clear = await _unsealed(await _pieceOf(c, n).readAsBytes(), key, _about(c.file, i, at.length));
        if (clear == null) return await _lost(c, 'What came from the cloud is damaged. Try it again.');
        all.add(clear);
      }
      if (_closed) return null;
      // Its name is made from what's in it.
      if (await ark.vault.keepFile(all.takeBytes()) != c.file) return await _lost(c, 'What came from the cloud is damaged. Try it again.');
      await _clean((n) => n.startsWith('${c.file}-'));
      _want(c.id, false);
      _misses = 0;
      return null;
    } on VaultError catch (e) {
      _want(c.id, false);
      return e.message;
    } on FileSystemException {
      _want(c.id, false);
      return 'There\'s no room for it on this device.';
    } catch (_) {
      if (_closed) return null;
      _down++;
      _hang();
      _later();
      return _offline;
    } finally {
      going.remove(c.id);
      if (!_closed) notifyListeners();
    }
  }

  Future<String> _lost(Recorded c, String why) async {
    _want(c.id, false);
    await _clean((n) => n.startsWith('${c.file}-'));
    return why;
  }

  /// Takes [c] out of the cloud. It's brought here first, so it's never lost.
  Future<String?> out(Recorded c) async {
    final wrong = await fetch(c);
    if (wrong != null) return wrong;
    if (!ark.vault.holds(c.file)) return 'It\'s still on its way here.';
    await _off(c.id);
    return null;
  }

  Future<void> _off(String id) async {
    final cloud = _of(ark.records['audio/$id']);
    if (cloud == null) return;
    var gone = false;
    try {
      gone = await _clear((cloud['at']! as List).cast<int>());
    } catch (_) {}
    await _mark(id, gone ? null : {...cloud, 'on': false});
    if (_closed) return;
    notifyListeners();
    if (gone) unawaited(go()); // there may be room now for what waits
  }

  /// Whether the box let go of them. One that can't yet keeps them, sealed.
  Future<bool> _clear(List<int> at) async => at.isEmpty || await (await _box()).clear(at);

  /// Deleted for good.
  Future<void> erase(String id) async {
    if (waits(id)) await cancel(id);
    await _off(id);
  }

  /// Once each time Ark opens: what couldn't be cleared away before.
  Future<void> tidy() async {
    final files = {for (final c in ark.clips) if (_wanted.contains(c.id)) c.file};
    await _clean((n) => !files.any((f) => n.startsWith('$f-')));
    for (final r in [...ark.records.everyone('audio')]) {
      if (r.kind != 'audio' || _of(r)?['on'] != false) continue;
      await _off(r.id);
      if (_of(ark.records['audio/${r.id}']) != null) return; // it still can't
    }
  }

  /// Takes the sound off this device; it's in the cloud.
  Future<void> leave(Recorded c) async {
    if (!has(c.id)) return;
    if (ark.player.id == c.id) await ark.player.stop();
    await ark.vault.dropFile(c.file);
    notifyListeners();
  }

  void close() {
    _closed = true;
    _again?.cancel();
    _full?.cancel();
    _hang();
  }
}
