import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';


import 'package:cryptography/cryptography.dart' show SecretKey;

import '../version.dart';
import 'change.dart';
import 'keys.dart';
import 'vault.dart';

typedef Letters = ({
  /// Changes if the mailbox was ever emptied or replaced.
  String epoch,
  List<({int number, Uint8List sealed})> letters,

  /// The newest number in the box.
  int newest,
});

/// Where devices leave sealed letters for each other. It numbers and keeps
/// them, and can read nothing. The real one will be Dingo's Cloudflare.
abstract interface class Mailbox {
  /// Letters numbered above [number], in order, as many as fit one answer.
  Future<Letters> after(int number);

  /// Returns the epoch, once all of [sealed] is stored for good, and the
  /// newest number in the box after it.
  Future<({String epoch, int newest})> post(List<Uint8List> sealed);
}

/// A mailbox that can let go of letters. The one for the notes never does: every
/// device counts on all of them being there. Recordings have one of their own.
abstract interface class Store implements Mailbox {
  /// Whether they're gone. One that doesn't know how says no.
  Future<bool> clear(List<int> numbers);
}

class Round {
  int received = 0, sent = 0;

  /// Pictures that came in.
  int files = 0;

  /// Letters that don't open: not ours, or spoiled.
  int unreadable = 0;

  /// Changes that build on something the mailbox hasn't delivered yet.
  int waiting = 0;

  /// Another device holding the same changes came to a different result, or
  /// two changes share a number. Should never happen; must be shown if it does.
  bool disagree = false;

  /// The Ark the other devices have, when it's too new for this one. Then
  /// nothing past that point is read, and nothing is posted: what's written
  /// here waits in the vault until this Ark is updated.
  int? newer;
}

/// Brings one vault and the mailbox level. Every step can be cut off anywhere
/// and simply run again: getting a letter twice changes nothing.
class Sync {
  Sync(this.vault, this.mailbox, this.secret, {this.now = DateTime.now});
  final Vault vault;
  final Mailbox mailbox;
  final Secret secret;
  final DateTime Function() now;

  int get format => vault.format;

  /// A letter in a newer format doesn't even open in an older Ark. What says
  /// so is itself a letter of the first kind, which every Ark reads.
  static List<int> _about(int format) => utf8.encode('ark letter ${format == firstFormat ? 1 : format}');
  static const _perLetter = 200;
  late final _key = secret.key('letters');

  Map<String, Object?> _names(Set<String> boxed) {
    final most = (vault.local('sync files') as List?)?.cast<String>().toSet(), last = (vault.local('sync files new') as List?) ?? const [];
    final more = most == null || !boxed.containsAll(most) ? null : boxed.difference(most);
    if (more == null || more.length >= 50) return {'sync files': [...boxed], if (last.isNotEmpty) 'sync files new': const <String>[]};
    return {if (more.length != last.length) 'sync files new': [...more]};
  }

  /// Whether nobody looks at the device.
  bool Function()? rests;

  Future<Round> round() async {
    await vault.settled();
    final round = Round(), key = await _key;
    var at = (vault.local('sync') as Map<String, Object?>?) ?? const {'epoch': '', 'upTo': 0, 'has': <String, Object?>{}};
    var epoch = at['epoch']! as String, upTo = at['upTo']! as int;
    // What the box is known to be written in. An older Ark may have passed over
    // letters it couldn't open: after an update they're all read once more.
    var level = at['level'] as int? ?? firstFormat;
    if (at['epoch'] != '' && (at['by'] as int? ?? firstFormat) != format) upTo = 0;
    // What the mailbox is known to have, from anyone.
    var has = (at['has']! as Map).cast<String, int>();

    final arrived = <(String, int), int>{}; // where a waiting change came from
    int? gap; // the first number the box skipped
    // Pictures the box has. An Ark from before there were any passed them by:
    // it reads the box from the top, once.
    // Most of their names in one list and the last few in another: what's kept
    // is only ever added to, and the whole list after every picture is a lot.
    var boxed = (vault.local('sync files') as List?)?.cast<String>().toSet()?..addAll([...?(vault.local('sync files new') as List?)?.cast<String>()]);
    if (boxed == null) upTo = 0;
    boxed ??= {};
    // When each device last said it was in step.
    final heard = {...?(vault.local('heard') as Map?)?.cast<String, int>()};
    Map<String, Object?> save() {
      // Never move past a letter whose changes aren't in yet: they are only
      // in memory, and must be fetched again if Ark closes now.
      final held = [for (final c in vault.records.waiting) arrived[(c.device, c.seq)]].nonNulls.toList();
      if (held.isNotEmpty && gap != null) held.add(gap);
      return {
        'sync': {'epoch': epoch, 'upTo': held.isEmpty ? upTo : min(upTo, held.reduce(min) - 1), 'has': has, if (format > firstFormat) 'by': format, if (level > firstFormat) 'level': level},
        if (heard.isNotEmpty) 'heard': heard,
        ..._names(boxed!),
      };
    }

    // Whether the box is still the same one. Nobody else left anything
    // meanwhile: then there's no need to read back what was just posted.
    Future<bool> post(Map<String, Object?> body, [int? as]) async {
      final to = await mailbox.post([await _seal(body, key, as ?? format)]);
      if (to.epoch != epoch) return false;
      if (to.newest == upTo + 1) upTo++;
      return true;
    }

    while (true) {
      final got = await mailbox.after(upTo);
      if (got.epoch != epoch || got.newest < upTo) {
        // A different or emptied box: read it from the top, and give it
        // whatever it lacks. Every device holds everything, so nothing is lost.
        final again = epoch != '' || upTo != 0;
        epoch = got.epoch;
        upTo = 0;
        has = {};
        boxed = {};
        level = firstFormat;
        if (again) continue;
      }
      if (got.letters.isEmpty) break;
      final changes = <Change>[];
      for (final l in got.letters) {
        final body = await _open(l.sealed, key, max(level, format)), theirs = <Change>[];
        var needs = body?['needs'] is int ? body!['needs']! as int : firstFormat;
        try {
          theirs.addAll([for (final j in (body?['c'] ?? const []) as List) Change.fromJson(j as Map<String, Object?>)]);
        } catch (_) {
          // It opens, so it's ours and whole, but it says something this Ark
          // has no idea of. Skipping it would lose it here for good.
          needs = format + 1;
        }
        if (needs > format) {
          round.newer = needs;
          break;
        }
        level = max(level, needs);
        if (l.number != upTo + 1) gap ??= upTo + 1;
        upTo = l.number;
        if (body == null) {
          round.unreadable++;
          continue;
        }
        for (final c in theirs) {
          changes.add(c);
          arrived[(c.device, c.seq)] = l.number;
        }
        if (body['f'] case {'name': final String name, 'data': final String data}) {
          // Its name is made from what's in it, so a spoiled one isn't it.
          final kept = await vault.hasFile(name) ? name : await vault.keepFile(base64Decode(data));
          boxed!.add(kept);
          round.files++;
        }
        if (body['check'] case final Map<String, Object?> check) {
          if (check case {'by': final String by, 'at': final int at}) heard[by] = max(heard[by] ?? 0, at);
          round.received += (await _receive(changes, save, () => has)).length;
          changes.clear();
          // Another format may count differently.
          if ((check['n'] ?? firstFormat) == format && canonical(check['seen']) == canonical(vault.records.seen)) {
            // Written on meanwhile: then it's no longer about the same.
            final (:seen, :digest) = await vault.records.digestBeside();
            if (canonical(check['seen']) == canonical(seen) && check['digest'] != digest) round.disagree = true;
          }
        }
      }
      round.received += (await _receive(changes, save, () => has)).length;
      if (round.newer != null) return round..waiting = vault.records.waiting.length;
    }

    Round held() => round..waiting = vault.records.waiting.length;
    // From here on older ones stop, instead of passing over what follows.
    if (level < format) {
      if (!await post({'needs': format}, firstFormat)) return held();
      level = format;
      await vault.receive(const [], local: save);
    }

    Future<bool> words() async {
      final missing = vault.unsent(has);
      for (var i = 0; i < missing.length;) {
        final part = <Change>[];
        // Many small changes to a letter, or a few long ones.
        for (var size = 0; i < missing.length && part.length < _perLetter && size < 400000; i++) {
          part.add(missing[i]);
          size += jsonEncode(missing[i]).length;
        }
        if (!await post({'c': part})) return false; // replaced just now: next round
        for (final c in part) {
          has[c.device] = c.seq;
        }
        round.sent += part.length;
        await vault.receive(const [], local: save);
      }
      return true;
    }

    // The words first: pictures and videos can take long on a poor line, and
    // what's written meanwhile goes in between.
    // What playlists show and play goes in pieces, each a file by itself.
    if (!await words()) return held();
    var pocket = 0;
    for (final name in [for (final p in vault.records.of('picture')) p.id, for (final m in vault.records.of('media')) ...((m['parts'] as List?) ?? const []).cast<String>()]) {
      if (boxed!.contains(name) || !await vault.hasFile(name)) continue;
      // In a pocket the last few still go along; hundreds wait.
      if ((rests?.call() ?? false) && ++pocket > 10) break;
      final bytes = await vault.file(name);
      if (bytes.length > 1000000) continue; // more than a letter holds; none is made so big
      if (!await post({'f': {'name': name, 'data': base64Encode(bytes)}})) return held();
      boxed.add(name);
      await vault.receive(const [], local: save);
      if (!await words()) return held();
    }

    // Once a day, say what we came to, so devices notice if they ever differ.
    final today = now().toUtc().toIso8601String().substring(0, 10);
    if (vault.local('checked') != '$epoch $today' && vault.records.seen.isNotEmpty) {
      await vault.settled();
      final (:seen, :digest) = await vault.records.digestBeside();
      if (!await post({'check': {'seen': seen, 'digest': digest, 'by': vault.device, 'at': now().millisecondsSinceEpoch, if (format > firstFormat) 'n': format}})) return held();
      await vault.receive(const [], local: () => {...save(), 'checked': '$epoch $today'});
    }
    round.waiting = vault.records.waiting.length;
    if (vault.records.clashes.isNotEmpty) round.disagree = true;
    return round;
  }

  Future<List<Change>> _receive(List<Change> changes, Map<String, Object?> Function() save, Map<String, int> Function() has) => vault.receive([...changes], local: () {
        final h = has();
        for (final c in changes) {
          // Only what is in: `has` must not skip over one still waiting.
          if (c.seq <= vault.records.count(c.device)) h[c.device] = max(h[c.device] ?? 0, c.seq);
        }
        return save();
      });

  /// Rounded up in size, so the length says little about what's inside.
  static Future<Uint8List> _seal(Map<String, Object?> body, SecretKey key, int format) {
    // What makes it large: a picture, or many changes.
    final size = body.values.fold(0, (n, v) => n + (v is String ? v.length : v is List ? v.length * 300 : v is Map ? v.values.fold(0, (m, x) => m + (x is String ? x.length : 0)) : 0));
    return beside(size, key, (key) {
      final small = gzip.encode(utf8.encode(jsonEncode(body)));
      final padded = Uint8List(((small.length + 4) / 1024).ceil() * 1024)
        ..buffer.asByteData().setUint32(0, small.length)
        ..setAll(4, small);
      return seal(padded, key, _about(format));
    });
  }

  static Future<Map<String, Object?>?> _open(Uint8List sealed, SecretKey key, int most) => beside(sealed.length, key, (key) async {
        Uint8List? padded;
        for (var f = most; f >= firstFormat && padded == null; f--) {
          padded = await unseal(sealed, key, _about(f));
        }
        if (padded == null) return null;
        final size = ByteData.sublistView(padded).getUint32(0);
        return jsonDecode(utf8.decode(gzip.decode(Uint8List.sublistView(padded, 4, 4 + size)))) as Map<String, Object?>;
      });
}
