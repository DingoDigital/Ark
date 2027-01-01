import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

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
  final _fetched = <String, List<Uint8List?>>{};
  final _stop = <String>{};
  Store? _store;
  Timer? _again;
  bool _busy = false, _closed = false;
  int _misses = 0;

  Future<Store> _box() async => _store ??= await (open ?? (s) => Relay.open(s, host: ark.host ?? Relay.home, box: 'recordings'))(ark.secret);

  static Map<String, Object?>? _of(Record? r) => r?['cloud'] is Map ? (r!['cloud']! as Map).cast<String, Object?>() : null;
  bool has(String id) => _of(ark.records['audio/$id'])?['on'] == true;
  Whereabouts where(Recorded c) => ark.vault.holds(c.file) ? Whereabouts.here : has(c.id) ? Whereabouts.cloud : Whereabouts.elsewhere;

  /// What they take up there, also those that were deleted and could come back.
  int get used => [for (final r in ark.records.all) if (r.kind == 'audio' && _of(r) != null) r['size'] as int? ?? 0].fold(0, (a, b) => a + b);

  // What's on its way: which letters of it are there already.
  Map<String, Object?> get _waiting => {...?(ark.vault.local('cloud up') as Map?)?.cast<String, Object?>()};
  bool waits(String id) => _waiting.containsKey(id);
  Future<void> _keep(String id, Map<String, Object?>? how) {
    final all = _waiting;
    how == null ? all.remove(id) : all[id] = how;
    return ark.vault.write(const [], local: {'cloud up': all});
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
    if (used + c.size > room) return 'There\'s no room for it in the cloud. Take another one out first.';
    await _keep(c.id, const {'epoch': '', 'at': <int>[]});
    notifyListeners();
    unawaited(go());
    return null;
  }

  Future<void> _mark(String id, Map<String, Object?>? cloud) => ark.save([(kind: 'audio', id: id, fields: {'cloud': cloud})]);

  /// Sends what's waiting, one after the other.
  Future<void> go() async {
    if (_busy || _closed || _waiting.isEmpty) return;
    _busy = true;
    _again?.cancel();
    try {
      while (_waiting.isNotEmpty && !_closed) {
        final id = _waiting.keys.first, r = ark.records['audio/$id'], file = '${r?['file'] ?? ''}';
        if (r == null || r.gone || !await ark.vault.hasFile(file)) {
          await _keep(id, null);
          continue;
        }
        await _up(id, file);
      }
      _misses = 0;
    } catch (e) {
      if (_closed) return;
      _misses = min(_misses + 1, 8);
      for (final id in _waiting.keys) {
        trouble[id] = e is Refused && e.full ? 'The cloud is full' : 'Goes up once there\'s a connection';
      }
      _hang();
      _again = Timer(Duration(seconds: min(1800, 15 << _misses)), go);
    } finally {
      _busy = false;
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

  Future<void> _up(String id, String file) async {
    final had = (_waiting[id]! as Map).cast<String, Object?>();
    var epoch = had['epoch']! as String, at = [...(had['at']! as List).cast<int>()];
    trouble.remove(id);
    final bytes = await ark.vault.file(file), of = (bytes.length / piece).ceil();
    _step(id, true, at.length / of);
    final store = await _box(), key = await ark.secret.key('recordings');
    while (at.length < of) {
      final i = at.length, sealed = await seal(Uint8List.sublistView(bytes, i * piece, min(bytes.length, (i + 1) * piece)), key, _about(file, i, of));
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

  /// Brings the sound here. Says what's wrong, or null. Each is whole in memory
  /// till it's here, so as many as are asked for come two at a time; the one
  /// he wants to hear [now] goes first.
  Future<String?> fetch(Recorded c, {bool now = false}) {
    if (now) _hands.hurry(c.id);
    if (_coming[c.id] == null && !ark.vault.holds(c.file) && has(c.id)) _step(c.id, false, 0);
    return _coming[c.id] ??= _hands.take<String?>(() async => _closed ? null : await _fetch(c), key: c.id, first: now).whenComplete(() {
      _coming.remove(c.id); // not given back: it would wait for itself
    });
  }

  final _hands = Hands(), _coming = <String, Future<String?>>{};
  Future<String?> _fetch(Recorded c) async {
    if (ark.vault.holds(c.file)) return null;
    final cloud = _of(ark.records['audio/${c.id}']);
    if (cloud == null || cloud['on'] != true) return 'The sound of this recording is on ${ark.nameOf(c.on)}, and not in the cloud.';
    final at = (cloud['at']! as List).cast<int>(), parts = _fetched[c.id] ??= List.filled(at.length, null);
    _step(c.id, false, parts.nonNulls.length / at.length);
    try {
      final store = await _box(), key = await ark.secret.key('recordings');
      for (var i = 0; i < at.length; i++) {
        if (parts[i] != null) continue;
        final got = await store.after(at[i] - 1);
        if (_closed) return null;
        if (got.epoch != cloud['epoch']) return _lost(c, 'It isn\'t in the cloud any more. Put it there again from ${ark.nameOf(c.on)}.');
        for (final l in got.letters) {
          final n = at.indexOf(l.number);
          if (n >= 0) parts[n] ??= await unseal(l.sealed, key, _about(c.file, n, at.length));
        }
        if (parts[i] == null) return _lost(c, 'It isn\'t whole in the cloud any more. Put it there again from ${ark.nameOf(c.on)}.');
        _step(c.id, false, parts.nonNulls.length / at.length);
      }
      final all = BytesBuilder(copy: false);
      parts.nonNulls.forEach(all.add);
      // Its name is made from what's in it.
      if (await ark.vault.keepFile(all.takeBytes()) != c.file) return _lost(c, 'What came from the cloud is damaged.');
      _fetched.remove(c.id);
      return null;
    } on VaultError catch (e) {
      return e.message;
    } catch (_) {
      _hang();
      return 'No connection. Tap it again once there is one; it goes on where it stopped.';
    } finally {
      going.remove(c.id);
      if (!_closed) notifyListeners();
    }
  }

  String _lost(Recorded c, String why) {
    _fetched.remove(c.id);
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
    if (!_closed) notifyListeners();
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
    for (final r in [...ark.records.all]) {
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
    _hang();
  }
}
