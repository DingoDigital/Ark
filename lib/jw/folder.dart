import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:cryptography/dart.dart';
import 'package:flutter/foundation.dart';

import '../ark.dart';
import '../vault/intake.dart';
import 'backup.dart';

/// JW Library's own notes on this PC. Ark never writes there, never opens the
/// database in place, and never keeps a file of it open: the bytes are copied
/// into memory, twice, until both copies are the same, and only then read.

/// What was read: the whole database, settled, and what it holds.
class Taken {
  const Taken(this.database, this.holding, this.mark, this.log);
  final Uint8List database;
  final Holding holding;

  /// The same as long as nothing changes there.
  final String mark;

  /// How large what wasn't in the database yet was.
  final int log;
}

/// Where JW Library may keep its notes, the last written first.
List<File> jwFolders(String packages) {
  final out = <File>[], root = Directory(packages);
  void into(Directory d, int deep) {
    try {
      for (final f in d.listSync(followLinks: false)) {
        final name = f.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
        if (f is File && name.toLowerCase() == 'userdata.db') out.add(f);
        if (f is Directory && deep > 0) into(f, deep - 1);
      }
    } on FileSystemException {
      // Not ours to look into.
    }
  }

  try {
    for (final d in root.listSync(followLinks: false)) {
      if (d is! Directory || !d.path.toLowerCase().contains('watchtowerbible')) continue;
      for (final part in const ['LocalState', 'LocalCache']) {
        into(Directory('${d.path}${Platform.pathSeparator}$part'), 3);
      }
    }
  } on FileSystemException {
    return const [];
  }
  DateTime at(File f) {
    try {
      return f.lastModifiedSync();
    } on FileSystemException {
      return DateTime(1970);
    }
  }

  return out..sort((a, b) => at(b).compareTo(at(a)));
}

/// Reads the database at [path]. Null: the same as [known], so not looked into.
Future<Taken?> readFolder(String path, {String? known, Duration wait = const Duration(milliseconds: 700)}) => Isolate.run(() async {
      final db = File(path), wal = File('$path-wal');
      Future<(Uint8List, Uint8List)> once() async => (await db.readAsBytes(), await wal.exists() ? await wal.readAsBytes() : Uint8List(0));
      try {
        for (var i = 0; i < 6; i++) {
          final a = await once();
          await Future<void>.delayed(wait ~/ 4);
          final b = await once();
          if (listEquals(a.$1, b.$1) && listEquals(a.$2, b.$2)) {
            final mark = base64Url.encode(const DartSha256().hashSync([...const DartSha256().hashSync(a.$1).bytes, ...const DartSha256().hashSync(a.$2).bytes]).bytes);
            if (mark == known) return null;
            final whole = Backup.settled(a.$1, a.$2);
            return Taken(whole, Backup.holdingOf(whole), mark, a.$2.length);
          }
          await Future<void>.delayed(wait);
        }
      } on BackupError {
        rethrow;
      } on FileSystemException {
        throw const BackupError('JW Library\'s notes couldn\'t be read just now. Ark tries again later.');
      } catch (_) {
        throw const BackupError('JW Library\'s notes aren\'t laid out the way Ark expects. Nothing was changed.');
      }
      throw const BackupError('JW Library is writing at the moment. Ark tries again later.');
    });

/// A glance at the database at [path]: different whenever anything was written
/// there. What's new stands in the small file beside it first; the large one
/// counts its own changes at its start.
Future<String> glance(String path) => Isolate.run(() async {
      final db = File(path), wal = File('$path-wal'), from = await db.open();
      try {
        final head = await from.read(100), beside = await wal.exists() ? await wal.readAsBytes() : Uint8List(0);
        return [await from.length(), (await db.lastModified()).microsecondsSinceEpoch, base64Url.encode(head), base64Url.encode(const DartSha256().hashSync(beside).bytes)].join(' ');
      } finally {
        await from.close();
      }
    });

/// Looks into JW Library's folder now and then, and says if there's something
/// new. Nothing comes in until it's asked for.
class JwFolder extends ChangeNotifier {
  JwFolder(this.ark, {String? packages, bool? possible, String? host, this.wait = const Duration(milliseconds: 700)})
      : possible = possible ?? Platform.isWindows,
        packages = packages ?? '${Platform.environment['LOCALAPPDATA']}\\Packages',
        host = host ?? Platform.localHostname;
  final Ark ark;
  final bool possible;
  final String packages, host;
  final Duration wait;

  // How it was when it was last read whole, and when that was.
  String? _glanced;
  DateTime? _read;

  Difference? news;
  Taken? _taken;
  DateTime? looked;

  /// How often it was read whole.
  int reads = 0;
  bool busy = false;

  /// From the press on Take in until it's all there.
  bool taking = false;

  /// What went wrong at the last look.
  String wrong = '';

  /// Every so many minutes; 0 is never.
  int get every => ark.choice('jw folder', 15);

  /// Asked every minute while Ark is open, and when it comes to the front.
  Future<void> due({bool front = false}) async {
    if (!possible || every == 0 || busy || taking || ark.locked || ark.stage != Stage.open) return;
    final since = looked == null ? null : DateTime.now().difference(looked!);
    if (since == null || since >= Duration(minutes: front ? 1 : every)) await look();
  }

  /// This PC's JW Library: the one whose backups came from here, by its name.
  (String, String) get source {
    final ours = ark.sources.where((s) => s.ours).toList();
    final same = ours.where((s) => s.name.toLowerCase() == host.toLowerCase()).firstOrNull ?? (ours.length == 1 ? ours.single : null);
    return same == null ? (sourceOf(host), host) : (same.id, same.name);
  }

  Future<void> look({bool again = false}) async {
    if (busy) return;
    busy = true;
    if (again) notifyListeners();
    try {
      final f = await Isolate.run(_finder(packages));
      if (f.isEmpty) throw const BackupError('JW Library wasn\'t found on this PC.');
      // Reading all of it, twice, every quarter of an hour is a lot for nothing.
      final now = await glance(f.first).then<String?>((g) => '${f.first} $g').onError((_, _) => null);
      if (!again && now != null && now == _glanced && DateTime.now().difference(_read!).inHours < 24) {
        looked = DateTime.now();
        busy = false;
        if (ark.stage == Stage.open) notifyListeners();
        return;
      }
      _glanced = null;
      reads++;
      final known = ark.vault.local('jw folder seen') as String?, got = await readFolder(f.first, known: again ? null : _taken?.mark ?? known, wait: wait);
      wrong = '';
      if (got != null) {
        final d = await difference(ark.vault, source: source.$1, holding: got.holding);
        _taken = d.none ? null : got;
        news = d.none ? null : d;
        if (d.none) await ark.vault.write(const [], local: {'jw folder seen': got.mark});
      }
      _glanced = now; // from before it was read: what came since counts as new
      _read = DateTime.now();
    } on BackupError catch (e) {
      wrong = e.message;
    } catch (_) {
      wrong = 'JW Library\'s notes couldn\'t be read just now. Ark tries again later.';
    }
    looked = DateTime.now();
    busy = false;
    if (ark.stage == Stage.open) notifyListeners();
  }

  /// Not these; it asks again when something else changes there.
  Future<void> leave() async {
    final t = _taken;
    news = _taken = null;
    notifyListeners();
    if (t != null) await ark.vault.write(const [], local: {'jw folder seen': t.mark});
  }

  /// Takes in what's there right now.
  Future<Intake> take({bool sure = false}) async {
    if (taking) return const Intake(IntakeResult.done);
    taking = true;
    notifyListeners();
    try {
      await saveAll();
      await look(again: true);
      final t = _taken;
      if (wrong.isNotEmpty) throw BackupError(wrong);
      if (t == null) return const Intake(IntakeResult.done);
      final (id, name) = source;
      final done = await ark.takeFolder(t, id: id, name: name, sure: sure);
      if (done.result != IntakeResult.askFirst) {
        news = _taken = null;
        await ark.vault.write(const [], local: {'jw folder seen': t.mark});
      }
      return done;
    } finally {
      taking = false;
      if (ark.stage == Stage.open) notifyListeners();
    }
  }

  /// For finding out whether it works on this PC: names no note, no person.
  Future<String> report() async {
    final out = ['Ark, reading JW Library\'s folder'], all = await Isolate.run(_finder(packages));
    if (all.isEmpty) out.add('No userData.db found in ${Directory(packages).existsSync() ? 'any JW Library folder' : 'Packages: that folder isn\'t there'}.');
    for (final path in all) {
      final f = File(path), watch = Stopwatch()..start();
      out.add('Found: ${path.substring(packages.length + 1)}');
      try {
        out.add('Size ${f.lengthSync()}, written ${f.lastModifiedSync().toIso8601String().split('.').first}${[for (final end in const ['-wal', '-shm', '-journal']) if (File('$path$end').existsSync()) ', $end ${File('$path$end').lengthSync()}'].join()}');
        final t = (await readFolder(path, wait: wait))!, d = await difference(ark.vault, source: source.$1, holding: t.holding);
        int n(String kind) => t.holding.keys.where((k) => k.startsWith('$kind/')).length;
        out
          ..add('Read and checked in ${watch.elapsedMilliseconds} ms, format $knownSchema')
          ..add('Notes ${n('note')}, highlights ${n('mark')}, tags ${n('tag')}, bookmarks ${n('bookmark')}')
          ..add('Against Ark: ${d.added} new, ${d.changed} changed, ${d.gone} gone')
          ..add('The same device as a backup you brought in: ${ark.sources.any((s) => s.id == source.$1) ? 'yes' : 'no'}');
      } on BackupError catch (e) {
        out.add('Not read: ${e.message}');
      } on FileSystemException catch (e) {
        out.add('Not read: ${e.osError?.message ?? e.message}');
      }
    }
    return out.join('\n');
  }

  static List<String> Function() _finder(String packages) => () => [for (final f in jwFolders(packages)) f.path];
}

