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

final _ours = RegExp(r'watchtower|jw[ ._-]?library|org\.jw', caseSensitive: false);
final _kept = RegExp(r'^user[ _-]?data\w*\.(db|sqlite3?)$', caseSensitive: false);

// Thousands of files without a note in them.
final _dull = RegExp(r'^(publications?|media|images?|ac|tempstate|inetcache|.*cache2?|ebwebview)$', caseSensitive: false);

String _nameOf(FileSystemEntity f) => f.uri.pathSegments.lastWhere((s) => s.isNotEmpty, orElse: () => '');

/// What's in [d]. A folder that Windows keeps on another drive is a link here.
List<FileSystemEntity> _in(Directory d) {
  try {
    return [for (final f in d.listSync(followLinks: false)) f is! Link ? f : FileSystemEntity.isDirectorySync(f.path) ? Directory(f.path) : File(f.path)];
  } on FileSystemException {
    return const []; // Not ours to look into.
  }
}

/// JW Library's folders on this PC. As an app from the store it has one in
/// Packages ([roots]' first); made in the ordinary way, one beside that.
List<Directory> jwPlaces(List<String> roots) => [for (final r in roots) for (final d in _in(Directory(r))) if (d is Directory && _ours.hasMatch(_nameOf(d))) d];

/// Where JW Library may keep its notes, the last written first.
List<File> jwFolders(String packages, [List<String> others = const []]) {
  final out = <File>[];
  void into(Directory d, int deep) {
    for (final f in _in(d)) {
      final name = _nameOf(f);
      if (f is File && _kept.hasMatch(name)) out.add(f);
      if (f is Directory && deep > 0 && (!_dull.hasMatch(name) || name.toLowerCase() == 'localcache')) into(f, deep - 1);
    }
  }

  for (final d in jwPlaces([packages, ...others])) {
    into(d, 7);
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
  JwFolder(this.ark, {String? packages, List<String>? others, bool? possible, String? host, this.wait = const Duration(milliseconds: 700)})
      : possible = possible ?? Platform.isWindows,
        packages = packages ?? '${Platform.environment['LOCALAPPDATA']}\\Packages',
        others = others ?? (packages != null ? const [] : [for (final v in const ['LOCALAPPDATA', 'APPDATA', 'PROGRAMDATA']) ?Platform.environment[v], if (Platform.environment['LOCALAPPDATA'] case final l?) '$l\\Programs']),
        host = host ?? Platform.localHostname;
  final Ark ark;
  final bool possible;
  final String packages, host;

  /// Where else it may have a folder of its own.
  final List<String> others;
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
      final f = await Isolate.run(_finder(packages, others));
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
    final out = ['Ark, reading JW Library\'s folder'], all = await Isolate.run(_finder(packages, others));
    if (all.isEmpty) out.addAll(await Isolate.run(_looker(packages, others)));
    for (final path in all) {
      final f = File(path), watch = Stopwatch()..start();
      out.add('Found: ${_short(path, [packages, ...others])}');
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

  static List<String> Function() _looker(String packages, List<String> others) => () => jwLook(packages, others);
  static List<String> Function() _finder(String packages, List<String> others) => () => [for (final f in jwFolders(packages, others)) f.path];
}

/// Without what comes before, which has the name of who uses this PC in it.
String _short(String path, List<String> roots) {
  final at = (roots.where(path.startsWith).toList()..sort((a, b) => b.length - a.length)).firstOrNull;
  return at == null ? path.split(Platform.pathSeparator).last : path.substring(at.length + 1);
}

/// What there is instead, where no notes were found: folders, and files that
/// could be a database. No publication, no note.
List<String> jwLook(String packages, [List<String> others = const []]) {
  final roots = [packages, ...others], places = jwPlaces(roots), out = <String>[];
  if (places.isEmpty) return ['No folder of JW Library found${Directory(packages).existsSync() ? '' : ', and no Packages folder'}.'];
  out.add('No userData.db found. What is there:');
  void into(Directory d, int deep) {
    final all = _in(d), name = _nameOf(d), dull = _dull.hasMatch(name) && name.toLowerCase() != 'localcache';
    out.add('${_short(d.path, roots)}: ${all.whereType<Directory>().length} folders, ${all.whereType<File>().length} files');
    if (dull || deep == 0) return;
    for (final f in all.whereType<File>()) {
      final n = _nameOf(f);
      if (RegExp(r'\.(db|sqlite3?|dat|redb|realm)(-wal)?$', caseSensitive: false).hasMatch(n)) out.add('  $n, ${f.lengthSync()}');
    }
    final dirs = all.whereType<Directory>().toList();
    // Many alike are publications or the like: how many is enough.
    if (dirs.length > 12) return;
    for (final c in dirs) {
      into(c, deep - 1);
    }
  }

  for (final d in places) {
    try {
      into(d, 5);
    } on FileSystemException catch (e) {
      out.add('Not all could be looked at: ${e.osError?.message ?? 'not allowed'}');
    }
  }
  return out.length > 90 ? [...out.take(90), 'And ${out.length - 90} more lines.'] : out;
}
