import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/dart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'jw/backup.dart';
import 'jw/place.dart';
import 'marking.dart';
import 'look.dart' show serif;
import 'native.dart';
import 'reader/bible.dart';
import 'reader/shelf.dart';
import 'reader/words.dart';
import 'scripture.dart';
import 'study.dart';
import 'vault/change.dart';
import 'vault/intake.dart';
import 'vault/keys.dart';
import 'vault/relay.dart';
import 'vault/sync.dart';
import 'vault/vault.dart';

/// Where the key lives: Android's Keystore, or Windows' own protection.
class KeyPlace {
  const KeyPlace();
  // Never throw the key away because reading it failed once.
  static const _store = FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: false));
  Future<String?> read() => _store.read(key: 'ark');
  Future<void> write(String v) => _store.write(key: 'ark', value: v);
}

enum Stage { starting, fresh, needsKey, open, failed }

/// A backup that was opened and checked, but not taken in yet.
class Opened {
  const Opened(this.bytes, this.name, this.made, this.holding);
  final Uint8List bytes;
  final String name;
  final DateTime made;
  final Holding holding;

  /// Which JW Library it is, by its device's name.
  String get source => 'jw${[for (final b in const DartSha256().hashSync(utf8.encode(name)).bytes.take(5)) b.toRadixString(16).padLeft(2, '0')].join()}';
}

/// A JW Library whose backups came in here.
class Source {
  const Source(this.id, this.name, this.made, this.taken, this.raw, this.ours);
  final String id, name, raw;
  final DateTime made, taken;

  /// The one on this very device.
  final bool ours;
}

/// Where a note goes: a verse or paragraph as [block], or the whole of [place].
class Put {
  const Put(this.place, {this.block, this.title = '', this.mark, this.colour = 0});
  final Place? place;
  final List<int>? block;

  /// The document's name, for one Ark hasn't met.
  final String title;

  /// The highlight a new note hangs on, and its colour.
  final String? mark;
  final int colour;
  Put on(String mark, int colour) => Put(place, block: block, title: title, mark: mark, colour: colour);
}

class Read {
  const Read(this.at, this.title);
  final Place at;
  final String title;
}

/// Everything the screens need, on top of the vault.
class Ark extends ChangeNotifier {
  Ark({this.keys = const KeyPlace(), this.native = const Native(), this.folder, this.host, this._shelf});

  final KeyPlace keys;
  final Native native;
  final String? host; // another mailbox, for tests
  String? folder;

  Stage stage = Stage.starting;
  String problem = '';
  Vault? _vault;
  Secret? _secret;
  Bible? bible;
  double? fetching;

  Shelf? _shelf;
  Shelf get shelf => _shelf ??= Shelf('$folder/publications')..room = room;

  Vault get vault => _vault!;
  Records get records => vault.records;
  String get recoveryKey => _secret!.recoveryKey;
  File get _file => File('$folder/ark.vault');

  Study? _study;
  Study get study => _study ??= Study.from(records);
  List<Conflict>? _questions;
  List<Conflict> get questions => _questions ??= records.conflicts;

  void _changed() {
    _study = _questions = null;
    notifyListeners();
  }

  // Opening

  Future<void> start() async {
    try {
      folder ??= (await getApplicationSupportDirectory()).path;
      await Directory(folder!).create(recursive: true);
      final there = await _file.exists();
      final saved = await keys.read();
      if (saved == null) return _to(there ? Stage.needsKey : Stage.fresh);
      final k = jsonDecode(saved) as Map<String, Object?>, secret = Secret(base64Decode(k['secret']! as String));
      // The key without its file: a new beginning, so a new name too. Two
      // devices must never write under one.
      await _open(secret, there ? k['device']! as String : null);
    } on VaultError catch (e) {
      _fail(e.message);
    } catch (e) {
      _fail('Ark couldn\'t open its storage. Close it and open it again; nothing was deleted. ($e)');
    }
  }

  void _to(Stage s) {
    stage = s;
    notifyListeners();
  }

  void _fail(String why) {
    problem = why;
    _to(Stage.failed);
  }

  Future<void> _open(Secret secret, String? device) async {
    final id = device ?? [for (final b in randomBytes(5)) b.toRadixString(16).padLeft(2, '0')].join();
    final v = await Vault.open(_file.path, secret, device: id);
    if (device == null) await keys.write(jsonEncode({'secret': base64Encode(secret.bytes), 'device': id}));
    _vault = v;
    _secret = secret;
    if (records['setting/from:$id'] == null) {
      await v.write([(kind: 'setting', id: 'from:$id', fields: {'name': Platform.isWindows ? 'Windows' : 'Phone'})]);
    }
    locked = lock;
    _study = _questions = null;
    _to(Stage.open);
    unawaited(Bible.load(folder!).then((b) {
      bible = b;
      notifyListeners();
    }, onError: (_) {}));
    if (syncing) syncNow();
  }

  /// A new, empty Ark. This device decides what can't be merged.
  Future<void> create() async {
    await _open(Secret.fresh(), null);
    await save([(kind: 'setting', id: 'primary', fields: {'device': vault.device})]);
  }

  /// Joins the Ark that [key] belongs to, or opens this device's own again.
  /// Says what's wrong, or null.
  Future<String?> useKey(String key) async {
    final secret = Secret.parse(key);
    if (secret == null) return 'That key has a typing mistake in it.';
    final joining = !await _file.exists();
    try {
      await _open(secret, null);
    } on VaultError catch (e) {
      return e.message;
    }
    if (joining) await setSync(true);
    return null;
  }

  // Saving

  Future<void> save(List<Edit> edits) async {
    if (edits.isEmpty) return;
    await vault.write(edits);
    _changed();
    _syncSoon();
  }

  Future<void> _keep(Map<String, Object?> local) async {
    await vault.write(const [], local: local);
    notifyListeners();
  }

  static String newId() {
    final b = randomBytes(16);
    b[6] = b[6] & 15 | 64;
    b[8] = b[8] & 63 | 128;
    final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  /// Saves what's different in a note. [knowing]: what the writer had seen,
  /// so a change from elsewhere meanwhile is a question, not lost.
  Future<void> saveNote(String id, {String? title, String? text, String? rich, String? before, int? colour, String? mark, Put? put, Set<String> add = const {}, Set<String> drop = const {}, Map<String, int>? knowing}) async {
    final now = Backup.stamp(DateTime.now()), fresh = records['note/$id'] == null;
    final fields = <String, Object?>{
      if (fresh) ...{'title': '', 'text': '', 'created': now},
      'title': ?title, 'text': ?text, 'rich': ?rich, 'before': ?before, //
      if (put != null) ...{'place': put.place?.key, 'block': put.block, if (!fresh) ...{'moved': true, 'mark': null} else if (put.mark != null) 'mark': put.mark},
      if (colour != null && mark == null) 'tint': colour,
    };
    final at = put?.place;
    await _write([
      if (at != null && put!.title.isNotEmpty && !at.isBible && records['place/${at.key}'] == null) (kind: 'place', id: at.key, fields: {'title': put.title}),
      if (fields.isNotEmpty) (kind: 'note', id: id, fields: {...fields, 'modified': now}),
      ..._tagging(id, add, drop),
      if (colour != null && mark != null) (kind: 'mark', id: mark, fields: {'colour': colour}),
    ], knowing);
  }

  /// Marks words in [colour]. Gives back the highlight's id.
  Future<String> highlight(Put put, List<Words> words, int colour, {Map<int, List<bool>> solid = const {}}) async {
    final at = put.place!, plan = marking(marks: records.of('mark'), notes: records.of('note'), place: at.key, words: words, colour: colour, solid: solid);
    await _write([
      if (put.title.isNotEmpty && !at.isBible && records['place/${at.key}'] == null) (kind: 'place', id: at.key, fields: {'title': put.title}),
      ...plan.edits,
    ], null);
    if (ink != colour) await choose('ink', colour);
    return plan.id;
  }

  /// The colour used last.
  int get ink => choice('ink', 1);
  Future<void> recolour(String mark, int colour) async {
    await save([(kind: 'mark', id: mark, fields: {'colour': colour})]);
    if (ink != colour) await choose('ink', colour);
  }

  Future<void> unmark(String mark) => save(unmarking(records['mark/$mark']!, records.of('note')));

  bool get moves => choice('moves', true);

  List<Edit> _tagging(String id, Set<String> add, Set<String> drop) => [
        for (final t in add) ...[
          if (records['tag/$t']?.gone ?? true) (kind: 'tag', id: t, fields: {'on': true, 'gone': false}),
          (kind: 'tagged', id: '$id|$t', fields: {'on': true, 'gone': false}),
        ],
        for (final t in drop) (kind: 'tagged', id: '$id|$t', fields: {'gone': true}),
      ];

  Future<void> _write(List<Edit> edits, Map<String, int>? knowing) async {
    if (edits.isEmpty) return;
    await vault.write(edits, knowing: knowing);
    _changed();
    _syncSoon();
  }

  Future<void> savePage(String id, {String? title, String? text, String? rich, String? section, Set<String> add = const {}, Set<String> drop = const {}, Map<String, int>? knowing}) {
    final fields = {'title': ?title, 'text': ?text, 'rich': ?rich, 'section': ?section};
    return _write([
      if (fields.isNotEmpty) (kind: 'page', id: id, fields: {...fields, 'modified': Backup.stamp(DateTime.now())}),
      ..._tagging(id, add, drop),
    ], knowing);
  }

  Future<void> delete(String kind, String id) => save([(kind: kind, id: id, fields: {'gone': true})]);
  Future<void> restore(String kind, String id) => save([(kind: kind, id: id, fields: {'gone': false})]);
  Future<void> bringBack(Record r) => save([(kind: r.kind, id: r.id, fields: {'gone': false})]);

  /// Deleted notes and pages, last deleted first.
  List<({Record record, DateTime when})> get bin => [
        for (final r in records.all)
          if (r.gone && const {'note', 'page'}.contains(r.kind)) (record: r, when: DateTime.fromMillisecondsSinceEpoch(r.goneAt ?? 0)),
      ]..sort((a, b) => b.when.compareTo(a.when));

  Future<void> settle(Conflict c, Object? value) async {
    await vault.settle(c, value);
    _changed();
    _syncSoon();
  }

  // JW Library's backups

  List<Source> get sources => [
        for (final e in ((vault.local('sources') ?? const <String, Object?>{}) as Map<String, Object?>).entries)
          if (e.value case {'name': final String name, 'made': final int made, 'taken': final int taken, 'raw': final String raw, 'ours': final bool ours})
            Source(e.key, name, DateTime.fromMillisecondsSinceEpoch(made), DateTime.fromMillisecondsSinceEpoch(taken), raw, ours),
      ]..sort((a, b) => a.ours == b.ours ? a.name.compareTo(b.name) : a.ours ? -1 : 1);

  /// Reads and checks a backup. Throws a [BackupError] that says what's wrong.
  static Future<Opened> look(Uint8List bytes) async {
    final (name, made, holding) = await Isolate.run(() {
      final b = Backup.open(bytes);
      return (b.deviceName, b.made, b.read());
    });
    return Opened(bytes, name, made, holding);
  }

  Future<Intake> take(Opened b, {required bool ours, bool sure = false}) async {
    final done = await takeIn(vault, source: b.source, made: b.made, holding: b.holding, sure: sure, ours: ours);
    if (done.result != IntakeResult.done) return done;
    final all = (vault.local('sources') ?? const <String, Object?>{}) as Map<String, Object?>;
    await vault.write([
      (kind: 'setting', id: 'from:${vault.device}.${b.source}', fields: {'name': b.name}),
    ], local: {
      'sources': {...all, b.source: {'name': b.name, 'made': b.made.millisecondsSinceEpoch, 'taken': DateTime.now().millisecondsSinceEpoch, 'raw': await vault.keepFile(b.bytes), 'ours': ours}},
    });
    _changed();
    _syncSoon();
    return done;
  }

  /// A file for [s] with everything merged in. Checked before it's returned.
  Future<({String name, Uint8List bytes, Future<void> Function() given})> make(Source s) async {
    final raw = await vault.file(s.raw), now = DateTime.now(), knowing = records.seen;
    final (bytes, holding) = await _merge(raw, records, now);
    return (name: 'Ark_${_day(now)}.jwlibrary', bytes: bytes, given: () => handed(vault, source: s.id, holding: holding, knowing: knowing));
  }

  static Future<(Uint8List, Holding)> _merge(Uint8List raw, Records records, DateTime now) => Isolate.run(() {
        try {
          return Backup.open(raw).merged(records, now);
        } on BackupError {
          rethrow;
        } catch (_) {
          throw const BackupError('The file couldn\'t be made. Nothing was changed.');
        }
      });

  /// The last backup from [s], exactly as it came.
  Future<Uint8List> original(Source s) => vault.file(s.raw);
  static String originalName(Source s) => 'Original_${_day(s.made)}.jwlibrary';
  static String _day(DateTime t) => t.toLocal().toIso8601String().substring(0, 10);

  // Devices in step

  bool get syncing => vault.local('sync on') == true;
  String syncState = '';
  bool syncTrouble = false;
  bool _busy = false, _again = false, _closed = false;
  int _misses = 0;
  Timer? _soon;
  Relay? _relay;
  StreamSubscription<void>? _news;

  Future<void> setSync(bool on) async {
    await _keep({'sync on': on});
    if (on) return syncNow();
    _soon?.cancel();
    await _hangUp();
    syncState = '';
    syncTrouble = false;
    notifyListeners();
  }

  Future<void> _hangUp() async {
    final n = _news;
    _news = null;
    await n?.cancel();
    _relay?.close();
    _relay = null;
  }

  void _syncSoon([Duration wait = const Duration(seconds: 2)]) {
    if (_vault == null || !syncing || _closed) return;
    _soon?.cancel();
    _soon = Timer(wait, syncNow);
  }

  Future<void> syncNow() async {
    if (_vault == null || !syncing || _closed) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    if (syncState.isEmpty) syncState = 'Checking…';
    notifyListeners();
    try {
      final relay = _relay ??= await Relay.open(_secret!, host: host ?? Relay.home);
      final r = await Sync(vault, relay, _secret!).round();
      _misses = 0;
      syncTrouble = r.disagree || r.unreadable > 0 || records.clashes.isNotEmpty;
      final now = DateTime.now(), at = '${now.hour}:${'${now.minute}'.padLeft(2, '0')}';
      syncState = syncTrouble
          ? 'Two devices don\'t agree. Nothing was lost; both versions are kept. Tell Claude about it.'
          : r.waiting > 0
              ? 'Waiting for the rest from another device'
              : 'In step at $at';
      _listen(relay);
    } catch (_) {
      _misses++;
      await _hangUp();
      syncState = 'No connection. Everything is saved here and goes across later.';
      _syncSoon(Duration(seconds: min(600, 15 * pow(2, _misses).toInt())));
    } finally {
      _busy = false;
      if (!_closed) _changed();
    }
    if (_again) {
      _again = false;
      unawaited(syncNow());
    }
  }

  void _listen(Relay relay) {
    void dropped() {
      _news = null;
      _syncSoon(const Duration(seconds: 30));
    }

    _news ??= relay.news().listen((_) => _syncSoon(const Duration(milliseconds: 300)), onError: (_) => dropped(), onDone: dropped, cancelOnError: true);
  }

  // Settings

  String get deviceName => nameOf(vault.device);
  String nameOf(String writer) => '${records['setting/from:$writer']?['name'] ?? 'another device'}';
  Future<void> rename(String name) => save([(kind: 'setting', id: 'from:${vault.device}', fields: {'name': name})]);
  String? get primary => records['setting/primary']?['device'] as String?;
  Future<void> becomePrimary() => save([(kind: 'setting', id: 'primary', fields: {'device': vault.device})]);

  /// Choices for this device alone.
  T choice<T>(String name, T usual) => _vault != null && vault.local('choice $name') is T ? vault.local('choice $name') as T : usual;
  Future<void> choose(String name, Object value) => _keep({'choice $name': value});

  double get letters => choice('letters', 19.0);
  double get spacing => choice('spacing', 1.5);
  String get face => choice('face', serif);
  bool get notesBeside => choice('beside', true);

  /// How wide the editor may get.
  double get sheet => const {'Full': double.infinity, 'Medium': 900.0, 'Narrow': 680.0}[choice('sheet', 'Full')] ?? double.infinity;
  /// Cited scriptures as bubbles under the line, instead of links in it.
  bool get bubbles => choice('bubbles', false);
  List<Cite> cites(String text) => citesIn(text, last: bible == null ? null : (b, c) => bible!.chapter(b, c).keys.last);
  bool get toolsBelow => choice('tools below', false);
  int get room => choice('room', 300);
  Future<void> setRoom(int mb) async {
    await choose('room', mb);
    shelf.room = mb;
    await shelf.tidy();
  }

  /// What was read last: chapters and articles, newest first.
  List<Read> get reading => [
        for (final r in (vault.local('reading') as List?) ?? const [])
          if (r case [final String key, final String title]) Read(Place.parse(key), title),
      ];
  void reads(Place at, String title) {
    if (reading.firstOrNull?.at.key == at.key) return;
    final all = [[at.key, title], for (final r in reading) if (r.at.key != at.key) [r.at.key, r.title]];
    unawaited(_keep({'reading': all.take(12).toList()}));
  }

  /// How JW Library counts words, going by the highlights here themselves.
  ({Count count, int placed, int of}) get counting {
    final b = bible;
    if (b == null) return (count: Count.usual, placed: 0, of: 0);
    if (_counted case final c? when c.of == study.marks.length && identical(_countedOn, b)) return c;
    _countedOn = b;
    return _counted = Count.best([
      for (final m in study.marks) (text: b.chapter(m.book, m.chapter)[m.verse] ?? '', start: m.start, end: m.end),
    ]);
  }

  ({Count count, int placed, int of})? _counted;
  Bible? _countedOn;

  ThemeMode get theme => _vault == null ? ThemeMode.system : ThemeMode.values.asNameMap()[vault.local('theme')] ?? ThemeMode.system;
  Future<void> setTheme(ThemeMode m) => _keep({'theme': m.name});

  bool locked = false;
  bool get lock => vault.local('lock') == true;
  Future<void> setLock(bool on) => _keep({'lock': on});
  void lockNow() {
    if (_vault == null || !lock || locked) return;
    locked = true;
    notifyListeners();
  }

  void unlocked() {
    locked = false;
    notifyListeners();
  }

  /// Says what went wrong, or null.
  Future<String?> fetchBible() async {
    if (fetching != null) return null;
    fetching = 0;
    notifyListeners();
    try {
      bible = await Bible.fetch(folder!, (p) {
        if (p - fetching! < .01) return;
        fetching = p;
        notifyListeners();
      });
      return null;
    } catch (_) {
      return 'The Bible couldn\'t be downloaded. Check the connection and try again.';
    } finally {
      fetching = null;
      notifyListeners();
    }
  }

  Future<void> dropBible() async {
    await Bible.drop(folder!);
    bible = null;
    notifyListeners();
  }

  Future<void> close() async {
    _closed = true;
    _soon?.cancel();
    await _hangUp();
    await _vault?.close();
  }
}
