import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import 'ark.dart';
import 'vault/change.dart';
import 'vault/keys.dart';
import 'vault/vault.dart';

/// A backup Ark made: a sealed file, one for each day.
class Copy {
  const Copy(this.file, this.day);
  final File file;
  final DateTime day;

  static final _name = RegExp(r'ark-(\d{4})-(\d\d)-(\d\d)\.arkcopy$');
  static String named(DateTime d) => 'ark-${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}.arkcopy';

  /// Those in [dir], newest first.
  static Future<List<Copy>> all(Directory dir) async {
    if (!await dir.exists()) return const [];
    return [
      await for (final f in dir.list())
        if (f is File) if (_name.firstMatch(f.path) case final m?) Copy(f, DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!))),
    ]..sort((a, b) => b.day.compareTo(a.day));
  }

  /// Which to keep: the last seven days that have one, then one a week for a
  /// month, then one a month for half a year.
  static Set<Copy> kept(List<Copy> all) {
    final out = <Copy>{...all.take(7)}, weeks = <int>{}, months = <int>{};
    for (final c in all) {
      final week = DateTime.utc(c.day.year, c.day.month, c.day.day).difference(DateTime.utc(2024)).inDays ~/ 7, month = c.day.year * 12 + c.day.month;
      if (weeks.length < 4 && weeks.add(week)) out.add(c);
      if (months.length < 6 && months.add(month)) out.add(c);
    }
    return out;
  }
}

/// Makes a backup every day and keeps them tidy.
class Copies extends ChangeNotifier {
  Copies(this.ark);
  final Ark ark;
  List<Copy> all = const [];
  String wrong = '';
  bool busy = false;

  // Ark closes: what's being written is finished, and nothing after it.
  bool _shut = false;
  Future<void> _writing = Future.value();
  Future<void> close() async {
    _shut = true;
    await _writing.onError((_, _) {}); // said already
    dispose();
  }

  @override
  void notifyListeners() => _shut ? null : super.notifyListeners();

  Directory get _home => Directory('${ark.folder}/copies');
  bool get on => ark.choice('copies', true);

  /// A folder of one's own choice that gets them too, on a PC.
  String get away => ark.choice('copies folder', '');

  Future<void> begin() async {
    all = await Copy.all(_home);
    if (!on) return notifyListeners();
    await daily();
  }

  /// Asked every hour while Ark is open.
  Future<void> daily() async {
    final now = DateTime.now();
    if (on && !busy && (all.isEmpty || all.first.day != DateTime(now.year, now.month, now.day) || wrong.isNotEmpty)) await make();
    if (on && (proved == null || now.difference(proved!).inDays >= 7)) await prove();
  }

  Future<void> make() async {
    if (busy || _shut) return;
    busy = true;
    wrong = '';
    notifyListeners();
    try {
      final bytes = await ark.vault.copy(away: false);
      if (_shut) return;
      await (_writing = _put(_home, bytes));
      all = await Copy.all(_home);
      if (away.isNotEmpty && !_shut) {
        try {
          await _mirror(Directory(away));
        } on FileSystemException {
          wrong = 'The folder you chose can\'t be written to right now.';
        }
      }
    } catch (_) {
      wrong = 'Today\'s backup couldn\'t be made. Is there room left on this device?';
    }
    busy = false;
    notifyListeners();
  }

  /// When the newest one was last opened and found right.
  DateTime? get proved => switch (ark.choice('copy proved', 0)) { 0 => null, final at => DateTime.fromMillisecondsSinceEpoch(at) };
  bool proving = false;

  /// Opens the newest backup with the key, as a new device would, and compares
  /// every change in it with what's here. One that isn't right is made again.
  Future<void> prove() async {
    if (proving || busy || _shut || all.isEmpty) return;
    proving = true;
    notifyListeners();
    try {
      for (var again = false;; again = true) {
        final right = await _right(all.first.file.path, ark.secretBytes, ark.records.since(const {}));
        if (_shut) break;
        if (right) {
          if (wrong == _bad) wrong = '';
          await ark.choose('copy proved', DateTime.now().millisecondsSinceEpoch);
          break;
        }
        if (again) {
          wrong = _bad;
          break;
        }
        await make();
        if (wrong.isNotEmpty) break;
      }
    } finally {
      proving = false;
      notifyListeners();
    }
  }

  static const _bad = 'It was made, but doesn\'t open as it should. Is there room left on this device?';

  static Future<bool> _right(String path, List<int> key, List<Change> mine) => Isolate.run(() async {
        try {
          final held = await Vault.readCopy(await File(path).readAsBytes(), Secret(key)), seen = held.seen;
          final here = {for (final c in mine) if (c.seq <= (seen[c.device] ?? 0)) (c.device, c.seq): canonical(c.toJson())}, there = held.since(const {});
          return there.isNotEmpty == mine.isNotEmpty && there.length == here.length && there.every((c) => here[(c.device, c.seq)] == canonical(c.toJson()));
        } catch (_) {
          return false;
        }
      });

  static Future<void> _put(Directory dir, Uint8List bytes) async {
    await dir.create(recursive: true);
    final to = File('${dir.path}/${Copy.named(DateTime.now())}'), part = File('${to.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    if (!listEquals(await part.readAsBytes(), bytes)) throw const FileSystemException('Not written whole');
    await part.rename(to.path);
    final all = await Copy.all(dir), keep = Copy.kept(all);
    for (final c in all) {
      if (!keep.contains(c)) await c.file.delete();
    }
  }

  /// The chosen folder also gets the pictures and recordings, sealed as they
  /// lie here, and nothing else that's stored: not JW Library's backups, which
  /// would pile up, and never a file of one's own or its words.
  Future<void> _mirror(Directory dir) async {
    if (!await dir.exists()) throw const FileSystemException('Gone');
    await _put(dir, await ark.vault.copy(away: true));
    final from = Directory('${ark.folder}/ark.vault.files'), to = Directory('${dir.path}/files');
    if (!await from.exists()) return;
    await to.create(recursive: true);
    final r = ark.records, goes = <String>{
      for (final p in r.everyone('picture')) p.id,
      for (final a in r.everyone('audio')) if (a['file'] case final String f) f,
      for (final m in r.everyone('media')) ...?(m['parts'] as List?)?.cast<String>(),
    };
    await for (final f in from.list()) {
      final name = f.uri.pathSegments.last, there = File('${to.path}/$name');
      if (ark.staysHere(name)) {
        // An Ark before 0.15.4 did put them there.
        if (await there.exists()) await there.delete();
        continue;
      }
      if (f is! File || !goes.contains(name) || await there.exists()) continue;
      await (await f.copy('${there.path}.part')).rename(there.path);
    }
  }
}

// History. The vault never forgets a change, so any earlier state can be
// worked out, and going back is itself only another change.

/// What goes back together with a day.
const goesBack = {'note', 'page', 'answer', 'mark', 'tag', 'tagged', 'bookmark', 'audio', 'folder'};

/// What would bring [now] back to how [then] was.
List<Edit> backTo(Records now, Records then) => [
      for (final r in now.all)
        if (goesBack.contains(r.kind) && r['erased'] != true)
          if (r.back(then[r.key]) case final f when f.isNotEmpty) (kind: r.kind, id: r.id, fields: f),
    ];

/// What undoes [edits] again, from how things stand in [now].
List<Edit> undoing(Records now, List<Edit> edits) => [
      for (final e in edits)
        (kind: e.kind, id: e.id, fields: {
          for (final f in e.fields.keys) f: f == 'gone' ? now['${e.kind}/${e.id}']?.gone ?? true : now['${e.kind}/${e.id}']?[f],
        }),
    ];

/// One way a note or a study has been.
class Version {
  const Version(this.when, this.device, this.values);
  final DateTime when;
  final String device;
  final Map<String, Object?> values;
}

/// The ways [key] has been, newest first. What one device wrote within ten
/// minutes counts as one.
List<Version> versions(Records all, String key) {
  final out = <Version>[], mine = [for (final c in all.since(const {})) if (c.key == key) c];
  final of = Record(key.substring(0, key.indexOf('/')), key.substring(key.indexOf('/') + 1));
  for (final c in mine) {
    of.take(c);
    if (!c.fields.keys.any(const {'title', 'text', 'rich'}.contains)) continue;
    final v = Version(DateTime.fromMillisecondsSinceEpoch(c.at), c.device, {...of.values});
    if (out.isNotEmpty) {
      final l = out.last;
      if (canonical([l.values['title'], l.values['text'], l.values['rich']]) == canonical([v.values['title'], v.values['text'], v.values['rich']])) continue;
      if (l.device == v.device && v.when.difference(l.when).abs() < const Duration(minutes: 10)) out.removeLast();
    }
    out.add(v);
  }
  return out.reversed.toList();
}

/// Something that was done lately, and what undoes it.
class Done {
  const Done(this.record, this.when, this.device, this.what, this.undo);
  final Record record;
  final DateTime when;
  final String device, what;

  /// Null once it was changed again since, or can't be undone here.
  final Edit? undo;
}

/// The last things done to notes, scrolls, highlights and recordings.
List<Done> lately(Records all, {int most = 60, Duration back = const Duration(days: 30)}) {
  final since = DateTime.now().subtract(back).millisecondsSinceEpoch, every = all.since(const {}), was = <String, Record>{};
  final out = <String, ({Change last, Map<String, Object?> before, bool fresh, Set<String> fields})>{};
  for (final c in every) {
    if (!const {'note', 'page', 'mark', 'audio', 'answer'}.contains(c.kind)) continue;
    final r = was[c.key] ??= Record(c.kind, c.id);
    if (c.at >= since && !c.device.contains('.')) {
      final had = out[c.key], same = had != null && had.last.device == c.device && c.at - had.last.at < 600000;
      final before = same ? {...had.before} : <String, Object?>{};
      for (final f in c.fields.keys) {
        before.putIfAbsent(f, () => f == 'gone' ? r.gone : r[f]);
      }
      out[c.key] = (last: c, before: before, fresh: same ? had.fresh : r.writers.isEmpty, fields: {...?(same ? had.fields : null), ...c.fields.keys});
    }
    // A JW Library had the last word: that isn't undone here.
    if (c.device.contains('.')) out.remove(c.key);
    r.take(c);
  }
  final list = <Done>[];
  for (final MapEntry(:key, value: o) in out.entries) {
    final r = all[key]!;
    if (r['erased'] == true) continue;
    final gone = o.last.fields['gone'], quiet = o.fields.every(const {'modified', 'created', 'before', 'under', 'section', 'erased'}.contains);
    if (quiet) continue;
    final what = o.fresh ? (r.gone ? 'made and deleted' : 'made') : gone == true ? 'deleted' : o.fields.contains('gone') && gone == false ? 'brought back' : 'changed';
    // It's the last word on this record, so its fields are what stands now.
    final edit = o.fresh ? (kind: r.kind, id: r.id, fields: <String, Object?>{'gone': !r.gone}) : (kind: r.kind, id: r.id, fields: {for (final e in o.before.entries) if (!const {'modified', 'created', 'before'}.contains(e.key)) e.key: e.value});
    list.add(Done(r, DateTime.fromMillisecondsSinceEpoch(o.last.at), o.last.device, what, edit.fields.isEmpty ? null : edit));
  }
  return (list..sort((a, b) => b.when.compareTo(a.when))).take(most).toList();
}

/// A backup, opened with the key it was made with.
Future<Records> readCopy(Uint8List bytes, Secret secret) => Vault.readCopy(bytes, secret);
