import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:cryptography/dart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import 'audio.dart' show megabytes;
import 'clouds.dart';
import 'awake.dart';
import 'evening.dart';
import 'mend.dart';
import 'wrong.dart';
import 'jw/backup.dart';
import 'jw/lists.dart';
import 'jw/folder.dart';
import 'jw/place.dart';
import 'marking.dart';
import 'look.dart' show serif;
import 'native.dart';
import 'near.dart' show Lately;
import 'reader/bible.dart';
import 'reader/jwpub.dart';
import 'reader/own.dart';
import 'reader/quote.dart';
import 'delve.dart';
import 'reader/shelf.dart';
import 'reader/words.dart';
import 'rich.dart' show Picture;
import 'scripture.dart';
import 'search.dart' show realWord;
import 'sound.dart';
import 'ears.dart';
import 'm4a.dart';
import 'said.dart';
import 'scribe.dart';
import 'spell.dart';
import 'daily.dart';
import 'reminder.dart';
import 'catching.dart';
import 'copies.dart';
import 'podium.dart';
import 'study.dart';
import 'recount.dart';
import 'taking_out.dart' show clearTakenOut;
import 'update.dart';
import 'vault/change.dart';
import 'vault/intake.dart';
import 'vault/join.dart';
import 'vault/keys.dart';
import 'vault/relay.dart';
import 'vault/sync.dart';
import 'vault/vault.dart';

/// Where the key lives: Android's Keystore, or Windows' own protection.
class KeyPlace {
  const KeyPlace();
  // Never throw the key away because reading it failed once.
  static const _store = FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: false), iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device));
  Future<String?> read() => _store.read(key: 'ark');
  Future<void> write(String v) => _store.write(key: 'ark', value: v);
}

enum Stage { starting, fresh, needsKey, open, failed }

/// A backup that was opened and checked, but not taken in yet.
class Opened {
  const Opened(this.bytes, this.name, this.made, this.holding, [this._id, this.called]);
  final Uint8List bytes;
  final String name;
  final DateTime made;
  final Holding holding;

  /// Which JW Library it is: the one Luca said, or by its device's name.
  String get source => _id ?? sourceOf(name);
  final String? _id;

  /// What the file calls its device, if it goes by another name here. Since
  /// January 2027 every Android one is "Android".
  final String? called;
  Opened as(String id, String name) => Opened(bytes, name, made, holding, id, called ?? this.name);
}

String sourceOf(String name) => 'jw${[for (final b in const DartSha256().hashSync(utf8.encode(name)).bytes.take(5)) b.toRadixString(16).padLeft(2, '0')].join()}';

/// A JW Library whose backups came in here.
class Source {
  const Source(this.id, this.name, this.made, this.taken, this.raw, this.ours);
  final String id, name, raw;
  final DateTime made, taken;

  /// The one on this very device.
  final bool ours;
}

/// A recording, or a sound file that was added.
class Recorded {
  const Recorded(this.id, this.title, this.type, this.file, this.on, this.size, this.length, this.made, [this.wave = '', this.star = false]);
  final String id, title, type, file, on;

  /// How loud each part of it is, in digits; empty if that isn't known.
  final String wave;
  final int size;
  final Duration length;
  final DateTime made;
  final bool star;
  String get mime => const {'mp3': 'audio/mpeg', 'm4a': 'audio/mp4', 'mp4': 'audio/mp4', 'aac': 'audio/aac', 'wav': 'audio/wav', 'ogg': 'audio/ogg', 'opus': 'audio/ogg', 'flac': 'audio/flac'}[type] ?? 'audio/mpeg';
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

/// What a place is called.
String putName(Put p) {
  final at = p.place;
  if (at == null) return 'On its own';
  if (at.isBible) return '${books[at.book! - 1].name}${at.chapter == null ? '' : ' ${at.chapter}'}${p.block == null ? '' : ':${p.block![1]}'}';
  return p.title.isEmpty ? publicationNameOf(at) : p.title;
}

String publicationNameOf(Place at) => publicationName(at.publication);

class Steps extends ChangeNotifier {
  void tell() => notifyListeners();
}

class Read {
  const Read(this.at, this.title, {this.when = 0, this.name = ''});
  final Place at;
  final String title;

  /// When, in ms; 0 if it was before Ark kept that.
  final int when;

  /// How it was written, where it was linked to.
  final String name;
}

/// Whatever is being written now: saves it, and throws if that didn't work.
final openWriters = <Future<void> Function()>{};

/// When the last letter was typed, while whatever it's in is still open.
DateTime? typedAt;
Future<void> saveAll() => Future.wait([for (final w in openWriters.toList()) w()]);

/// Everything the screens need, on top of the vault.
class Ark extends ChangeNotifier {
  Ark({this.keys = const KeyPlace(), this.native = const Native(), this.folder, this.host, this._shelf, this._rooms, Sound? sound}) : sound = sound ?? Sound();

  final Sound sound;
  late final updates = Updates(this);
  late final Rooms rooms = _rooms ?? RelayRooms(host: host ?? Relay.home);
  final Rooms? _rooms;
  late final copies = Copies(this);
  late JwFolder folderOfJw = JwFolder(this);

  final KeyPlace keys;
  final Native native;
  final String? host; // another mailbox, for tests
  String? folder;

  Stage stage = Stage.starting;
  String problem = '';
  Vault? _vault;
  Secret? _secret;
  double? fetching;

  /// The Bibles on this device, by language. Only those in use are open.
  final _bibles = <String, Bible>{};
  List<String> keptBibles = const [];
  String get bibleCode => choice('bible', Bible.english);
  Bible? get bible => _bibles[bibleCode];

  /// The one the verse box shows: its own choice, or the same as the reader's.
  String get boxCode => choice('box bible', '');
  Bible? get boxBible => _bibles[boxCode] ?? bible;

  Map<String, String> _tongues = const {};
  String bibleName(String code) => _tongues[code] ?? switch (code) { Bible.english => 'English', Bible.old => 'English, 1984', _ => code };

  Future<void> _openBibles() async {
    keptBibles = await Bible.kept(folder!);
    _tongues = await Bible.named(folder!).onError((_, _) => const {});
    for (final c in {bibleCode, boxCode}) {
      if (c.isEmpty || _bibles.containsKey(c)) continue;
      final b = await Bible.load(folder!, c);
      if (b != null) _bibles[c] = b;
    }
    _bibles.removeWhere((c, _) => c != bibleCode && c != boxCode);
    _refs.clear();
    notifyListeners();
    unawaited(_learnBibles().onError((_, _) {}));
  }

  /// Reads in [code] from now on; fetched first if it isn't here yet. Says
  /// what went wrong, or null.
  Future<String?> readIn(String code, {bool box = false}) async {
    final no = _picked[box] = (_picked[box] ?? 0) + 1;
    if (code.isNotEmpty && !keptBibles.contains(code)) {
      final wrong = await fetchBible(code);
      if (wrong != null) return wrong;
      // Another one was picked while this one came.
      if (no != _picked[box]) return null;
    }
    await choose(box ? 'box bible' : 'bible', code);
    try {
      await _openBibles();
      return null;
    } catch (_) {
      return 'That Bible couldn\'t be opened. Remove it in Settings, Downloads, and get it again.';
    }
  }

  final _picked = <bool, int>{};

  Shelf? _shelf;
  Shelf get shelf {
    final s = _shelf ??= Shelf('$folder/publications')..room = room;
    s.hands.saves ??= native.sparing;
    return s;
  }

  /// Gets the words of publications ready to be searched: lib/delve.dart.
  Delve? _delve;
  Delve get delve => _delve ??= Delve(shelf, keep: (names) => _closed || _vault == null ? null : _keep({'look into': names}).ignore());

  /// The words of what was opened before, and of his own files; once.
  late final Future<void> sayings = shelf.catchUp();

  Vault get vault => _vault!;
  Records get records => vault.records;
  String get recoveryKey => _secret!.recoveryKey;
  File get _file => File('$folder/ark.vault');

  /// Spelling, and what's taken for right.
  final words = Speller();
  Future<void>? _wordsOpen;
  static const _mine = 'word:';
  void _tellWords() => words.set(
        spelling: choice('spelling', true),
        grammar: choice('grammar', true),
        fixSpelling: choice('spelling', true) && choice('fix spelling', false),
        fixGrammar: choice('grammar', true) && choice('fix grammar', false),
        mine: {for (final r in records.of('setting')) if (r.id.startsWith(_mine) && r['on'] == true) r.id.substring(_mine.length)},
        ignored: {...choice('ignored words', '').split('\n')}..remove(''),
      );

  /// Left as it's written, without it becoming a word of the dictionary. Only
  /// on this device.
  Future<void> ignoreWord(String word, {bool on = true}) {
    final all = words.ignored.toSet(), w = Speller.leaves(word);
    on ? all.add(w) : all.remove(w);
    return choose('ignored words', all.join('\n'));
  }

  /// His own dictionary, the same on every device.
  Future<void> ownWord(String word, {bool on = true}) => save([(kind: 'setting', id: '$_mine${word.trim().toLowerCase().replaceAll('’', "'")}', fields: {'on': on})]);

  /// Learns the words of an article that no dictionary has. Those of his own
  /// files are only known while Ark is open.
  Future<void> learnFrom(String publication, int document, Iterable<String> text) async {
    await _wordsOpen;
    final his = isOwn(publication);
    await words.learn(his ? 'own $document' : '$publication $document', text.toList(), keep: !his);
  }

  Future<void> _learnBibles() async {
    await _wordsOpen;
    for (final b in _bibles.values.toList()) {
      if (b.english84 && !words.knowsSource('bible ${b.code}')) await words.learn('bible ${b.code}', b.everything);
    }
  }

  Study? _study;
  Daily? _daily;

  /// What's being written this moment. It shows already: nobody waits for the
  /// disk. One that couldn't be written keeps showing, so the words can still
  /// be copied; it's tried again until it is, whoever did it ([unsaved]).
  final _onWay = <List<Edit>>[];
  final _stuck = <(List<Edit>, Future<void> Function(List<Edit>))>[];
  Timer? _retry;

  /// Why something that was done isn't on the disk yet; empty if all is.
  final unsaved = ValueNotifier('');

  void _stays(Object e) {
    unsaved.value = plainly(e);
    _retry?.cancel();
    if (!_closed) _retry = Timer(const Duration(seconds: 10), () => saveStuck().ignore());
  }

  /// Tries again what couldn't be saved, in the order it was done.
  Future<void> saveStuck() async {
    _retry?.cancel();
    // Something newer is being written: that one first says if it works now.
    if (_onWay.any((e) => e.isNotEmpty && !_stuck.any((s) => identical(s.$1, e)))) return _stays(const FileSystemException());
    try {
      while (_stuck.isNotEmpty) {
        final (edits, write) = _stuck.first;
        if (edits.isNotEmpty) await write([...edits]);
        _stuck.removeWhere((s) => identical(s.$1, edits));
        _onWay.removeWhere((e) => identical(e, edits));
      }
      unsaved.value = '';
      _changed();
      _syncSoon();
    } catch (e) {
      _stays(e);
    }
  }

  Future<void> _through(List<Edit> edits, Future<void> Function(List<Edit> edits) write) async {
    _onWay.add(edits = [...edits]);
    _study = _daily = null;
    notifyListeners();
    try {
      await write([...edits]);
    } catch (e) {
      _stuck.add((edits, write));
      _stays(e);
      rethrow;
    }
    // What failed before and is said anew by this one is made good; the rest
    // of it is still to be written.
    final now = {for (final e in edits) for (final f in e.fields.keys) (e.kind, e.id, f)}, at = _onWay.indexWhere((e) => identical(e, edits));
    for (final had in _onWay.take(max(at, 0))) {
      final left = [for (final e in had) if ({for (final f in e.fields.entries) if (!now.contains((e.kind, e.id, f.key))) f.key: f.value} case final f when f.isNotEmpty) (kind: e.kind, id: e.id, fields: f)];
      had..clear()..addAll(left);
    }
    _onWay.removeWhere((e) => identical(e, edits) || e.isEmpty);
    _stuck.removeWhere((s) => s.$1.isEmpty);
    // There's room again, so the others needn't wait.
    _stuck.isEmpty ? unsaved.value = '' : scheduleMicrotask(() => saveStuck().ignore());
  }

  Study get study => _study ??= Study.from(_onWay.isEmpty ? records : records.soon(_onWay.expand((e) => e), vault.device, primary: vault.isPrimary), own: {for (final f in own) for (final p in f.parts) p.document: p.title}, locked: (s) => lockOver(s) != null, shut: (s) => shutOver(s) != null);

  /// Daily reading: the plan and what was read (daily.dart).
  Daily get daily {
    final now = DateTime.now();
    if (_daily case final d? when d.today == dayOf(now) && identical(d.bible, bible)) return d;
    return _daily = Daily.from(_onWay.isEmpty ? records : records.soon(_onWay.expand((e) => e), vault.device, primary: vault.isPrimary), bible: bible, now: now);
  }

  DateTime _shownOn = dayOf(DateTime.now());

  /// Past midnight with Ark open: today's reading is another one.
  void newDay() {
    final now = dayOf(DateTime.now());
    if (now == _shownOn) return;
    _shownOn = now;
    notifyListeners();
  }

  /// Two devices each read a part of today: together it's all of it.
  Future<void> _lightUp() async {
    final d = daily;
    if (d.doneToday && !d.kept(d.today)) await save([(kind: 'setting', id: 'read ${dayKey(d.today)}', fields: {'whole': true})]);
  }

  Future<void> setPlan(Plan? p) async {
    await save([(kind: 'setting', id: 'reading', fields: p?.fields ?? const {'off': true})]);
    unawaited(learnMeetings(now: true));
  }

  late final reminder = Reminder(this);

  DateTime? _askedMeetings;

  /// Ark is getting the weeks' reading, or couldn't.
  bool askingMeetings = false, noMeetings = false;

  /// Which chapters this week's meeting and the next two have, from the
  /// workbook; only for who follows them. Kept with everything else, so
  /// another device knows them too.
  Future<void> learnMeetings({bool now = false}) async {
    final d = daily, t = DateTime.now();
    if (!d.weekly || askingMeetings || !now && _askedMeetings != null && t.difference(_askedMeetings!) < const Duration(minutes: 50)) return;
    final to = d.meetingAfter(d.today), mondays = [for (var i = 0; i < 3; i++) dayAfter(to, 1 - to.weekday + 7 * i)];
    if (mondays.every((m) => d.weeks.containsKey(dayKey(m)))) return;
    _askedMeetings = t;
    askingMeetings = true;
    noMeetings = false;
    notifyListeners();
    final found = <String, List<int>>{};
    for (final m in mondays) {
      if (d.weeks.containsKey(dayKey(m)) || found.containsKey(dayKey(m))) continue;
      try {
        final all = {for (final e in (await shelf.readings(m)).entries) dayKey(e.key): weekReading(e.value)};
        // A week without one has none; nothing anywhere means it wasn't understood.
        if (all.values.any((l) => l != null)) {
          found.addAll({for (final e in all.entries) if (e.key.compareTo(dayKey(mondays.first)) >= 0 && !d.weeks.containsKey(e.key)) e.key: e.value ?? const []});
        }
      } catch (_) {} // not out yet, or no connection
    }
    askingMeetings = false;
    noMeetings = !d.weeks.containsKey(dayKey(mondays.first)) && !found.containsKey(dayKey(mondays.first));
    if (found.isEmpty) return notifyListeners();
    await save([(kind: 'setting', id: 'meetings', fields: found)]);
  }

  /// [some] chapters were read on [day], or not after all.
  Future<void> markRead(Iterable<int> some, {DateTime? day, bool on = true, bool whole = false}) {
    final d = daily, at = day ?? d.today, p = d.plan;
    return save([
      (kind: 'setting', id: 'read ${dayKey(at)}', fields: d.mark(at, some, on: on, whole: whole)),
      if (on && p != null && some.any(p.had.contains) && dayKey(at) == dayKey(p.begun)) (kind: 'setting', id: 'reading', fields: p.again(some).fields),
    ]);
  }

  List<Conflict>? _questions;
  List<Conflict> get questions => _questions ??= [for (final c in records.conflicts) if (!hides(c.record)) c];

  void _changed() {
    _study = _daily = _questions = null;
    _tellWords();
    notifyListeners();
  }

  // Opening

  Future<void> start() async {
    try {
      folder ??= (await getApplicationSupportDirectory()).path;
      await Directory(folder!).create(recursive: true);
      native.tidy().ignore();
      final String? saved;
      lockedOut = false;
      try {
        saved = await keys.read();
      } catch (_) {
        lockedOut = await _file.exists();
        return _fail('This device doesn\'t give Ark its key right now. Your notes are all here, and nothing was changed. Try again, or start the device anew.${lockedOut ? ' If that doesn\'t help, your recovery key opens them.' : ''}');
      }
      if (saved != null) await _putBack();
      final there = await _file.exists();
      if (saved == null) return _to(there ? Stage.needsKey : Stage.fresh);
      final k = jsonDecode(saved) as Map<String, Object?>, secret = Secret(base64Decode(k['secret']! as String));
      // The key without its file: a new beginning, so a new name too. Two
      // devices must never write under one.
      await _open(secret, there ? k['device']! as String : null);
    } on NewerArk catch (e) {
      updates.behind = e.format;
      _fail(e.message);
    } on VaultError catch (e) {
      _fail(e.message);
    } catch (e) {
      _fail('Ark couldn\'t open its storage. Close it and open it again; nothing was deleted. ${plainly(e)}');
    }
  }

  /// Stopped just as a backup was being put in place ([openCopy]): what was
  /// here before is still beside it, and comes back.
  Future<void> _putBack() async {
    if (await _file.exists() || !await File('${_file.path}.part').exists()) return;
    final name = '${_file.uri.pathSegments.last}.aside-', all = <(int, File)>[
      await for (final f in Directory(folder!).list())
        if (f is File && f.uri.pathSegments.last.startsWith(name))
          if (int.tryParse(f.uri.pathSegments.last.substring(name.length)) case final int at) (at, f),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    if (all.isNotEmpty) await all.first.$2.rename(_file.path);
  }

  /// The notes are here, but the device keeps the key to itself.
  bool lockedOut = false;
  void typeKey() => _to(Stage.needsKey);

  void _to(Stage s) {
    stage = s;
    notifyListeners();
  }

  void _fail(String why) {
    problem = why;
    _to(Stage.failed);
  }

  Future<void> _open(Secret secret, String? device) async {
    final id = device ?? [for (final b in ids(5)) b.toRadixString(16).padLeft(2, '0')].join();
    final had = await _file.exists(), v = await Vault.open(_file.path, secret, device: id);
    if (device == null) {
      try {
        await keys.write(jsonEncode({'secret': base64Encode(secret.bytes), 'device': id}));
      } catch (_) {
        // A new file whose key nobody has could never be opened again.
        await v.close();
        if (!had) await _file.delete();
        throw const VaultError('This device wouldn\'t keep Ark\'s key. Nothing was lost. Start the device anew and try again.');
      }
    }
    _vault = v;
    _secret = secret;
    if (records['setting/from:$id'] == null) {
      await v.write([(kind: 'setting', id: 'from:$id', fields: {'name': Platform.isWindows ? 'Windows' : Platform.isIOS ? 'iPhone or iPad' : 'Phone'})]);
    }
    locked = lock;
    _study = _daily = _questions = null;
    _onWay.clear();
    _stuck.clear();
    unsaved.value = '';
    _ownChanged();
    _to(Stage.open);
    unawaited(_wordsOpen = words.open(folder!).then((_) {
      realWord = words.knows;
      _tellWords();
    }).onError((_, _) {}));
    unawaited(_openBibles().onError((_, _) {}));
    unawaited(keepBoth().onError((_, _) {}));
    unawaited(rescue().onError((_, _) {}));
    if ((vault.local('to hear') as List?)?.isNotEmpty ?? false) ears; // it goes on with what it was asked
    unawaited(_silence().onError((_, _) {}));
    unawaited(clouds.go());
    unawaited(clouds.tidy().onError((_, _) {}));
    unawaited(clearTakenOut(this));
    unawaited(recount().onError((_, _) {}));
    unawaited(_answers = _oldAnswers().onError((_, _) {}));
    unawaited(native.private(lock).onError((_, _) {}));
    unawaited(native.fast(fast).onError((_, _) {}));
    try {
      if (vault.local('icon') != 'boat 2' && native.freshIcon()) unawaited(_keep({'icon': 'boat 2'}));
    } catch (_) {} // the icon only
    unawaited(updates.begin());
    // What was asked for last time and didn't get here goes on by itself.
    final asked = [...?(vault.local('look into') as List?)?.cast<String>()];
    if (asked.isNotEmpty || _biblesWanted.isNotEmpty) {
      _later = Timer(const Duration(seconds: 8), () {
        if (asked.isNotEmpty) delve.resume(asked).ignore();
        _bringBibles();
      });
    }
    unawaited(copies.begin().onError((_, _) {}));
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
    await _through(edits, (e) => vault.write(e));
    _changed();
    _syncSoon();
  }

  Future<void> _keep(Map<String, Object?> local) async {
    await vault.write(const [], local: local);
    notifyListeners();
  }

  static String newId() => _guid(ids(16));

  /// Where new names come from; a test that must be the same each time has its own.
  @visibleForTesting
  static Uint8List Function(int) ids = randomBytes;
  static String _guid(Uint8List b) {
    b[6] = b[6] & 15 | 64;
    b[8] = b[8] & 63 | 128;
    final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  /// Saves what's different in a note. [knowing]: what the writer had seen,
  /// so a change from elsewhere meanwhile is a question, not lost.
  Future<void> saveNote(String id, {String? title, String? text, String? rich, String? before, bool forget = false, int? colour, String? mark, Put? put, Set<String> add = const {}, Set<String> drop = const {}, Map<String, int>? knowing}) async {
    // A form still open can hold a highlight that's gone by now.
    if (records['mark/$mark']?.gone ?? false) mark = standing(records, mark);
    final now = Backup.stamp(vault.now()), fresh = records['note/$id'] == null;
    final fields = <String, Object?>{
      if (fresh) ...{'title': '', 'text': '', 'created': now},
      'title': ?title, 'text': ?text, 'rich': ?rich, if (forget) 'before': null else 'before': ?before, //
      if (put != null) ...{'place': put.place?.key, 'block': put.block, if (!fresh) ...{'moved': true, 'mark': put.mark} else if (put.mark != null) 'mark': put.mark},
      if (colour != null && mark == null) 'tint': colour,
    };
    final at = put?.place, bare = mark != null && !hasWords(mark);
    // What only held the colour of a note stays where it was: the note takes
    // its colour along, and gets a new one in the next file.
    final left = put == null || fresh ? null : records['note/$id']?['mark'] as String?;
    if (left != null && !hasWords(left)) fields['tint'] = colour ?? records['mark/$left']?['colour'] ?? 0;
    // Plain again: then what only held the colour goes too.
    if (bare && colour == 0 && fields['mark'] == null) fields.addAll({'mark': null, 'tint': 0});
    await _write([
      if (at != null && put!.title.isNotEmpty && !at.isBible && !isOwn(at.publication) && records['place/${at.key}'] == null) (kind: 'place', id: at.key, fields: {'title': put.title}),
      if (fields.isNotEmpty) (kind: 'note', id: id, fields: {...fields, 'modified': now}),
      ..._tagging(id, add, drop),
      if (left != null && !hasWords(left) && records.of('note').where((n) => !n.gone && n['mark'] == left).length < 2) (kind: 'mark', id: left, fields: const {'gone': true}),
      if (colour != null && mark != null && !(bare && mark == left)) (kind: 'mark', id: mark, fields: bare && colour == 0 ? const {'gone': true} : {'colour': colour}),
    ], knowing);
  }

  /// Whether highlight [mark] is on words; else it only gives a note its colour.
  bool hasWords(String mark) => (records['mark/$mark']?['words'] as List?)?.isNotEmpty ?? true;

  /// What's typed in [box] on a page of a publication; empty clears it.
  Future<void> saveAnswer(Place at, String box, String text, {String title = '', Map<String, int>? knowing}) async {
    final id = '${at.key} $box', none = text.trim().isEmpty, had = records['answer/$id'];
    if (none ? had?.gone ?? true : !(had?.gone ?? true) && had!['text'] == text) return;
    await _write([
      if (title.isNotEmpty && !isOwn(at.publication) && records['place/${at.key}'] == null) (kind: 'place', id: at.key, fields: {'title': title}),
      (kind: 'answer', id: id, fields: none ? const {'gone': true} : {'place': at.key, 'text': text, 'gone': false}),
    ], knowing);
  }

  /// Settles boxes two devices filled in differently, by record: its text, or
  /// empty to clear it.
  Future<void> settleAnswers(Map<String, String> texts) => save([
        for (final MapEntry(key: id, value: text) in texts.entries)
          (kind: 'answer', id: id, fields: text.trim().isEmpty ? const {'gone': true} : {'place': id.substring(0, id.lastIndexOf(' ')), 'text': text, 'gone': false}),
      ]);

  /// Marks words in [colour]. Gives back the highlight's id.
  Future<String> highlight(Put put, List<Words> words, int colour, {Map<int, List<bool>> solid = const {}, bool keep = true}) async {
    final at = put.place!, plan = marking(marks: records.of('mark'), notes: records.of('note'), place: at.key, words: words, colour: colour, solid: solid);
    await _write([
      if (put.title.isNotEmpty && !at.isBible && !isOwn(at.publication) && records['place/${at.key}'] == null) (kind: 'place', id: at.key, fields: {'title': put.title}),
      ...plan.edits,
    ], null);
    if (keep && ink != colour) await choose('ink', colour);
    return plan.id;
  }

  /// Highlights made before Ark counted words just as JW Library does are put
  /// on the words that were chosen (recount.dart). One article after another,
  /// quietly; what can't be read now is tried again another time.
  Future<void> recount({bool again = false}) {
    if (again) _recounted.clear();
    return _recounting ??= _recount(again).whenComplete(() => _recounting = null);
  }

  Future<void> _recount(bool again) async {
    if (_vault == null) return;
    final old = OldWords(records);
    for (final MapEntry(key: at, value: marks) in old.places.entries) {
      if (_closed || !_recounted.add('$at ${marks.map((m) => m.id).join(' ')}')) continue;
      final place = Place.parse(at);
      if (place.document == null) continue;
      try {
        final a = await shelf.hands.take(() async => shelf.article(await shelf.open(place.publication), place.document!), first: again);
        await _write(old.edits(at, {for (final b in a.blocks) if (b.pid case final n? when b.runs.isNotEmpty) n: (text: b.text, skip: b.skip)}, counting.count), null);
      } catch (_) {
        // No connection, or a file that's on another device: the next start,
        // or when it's asked for.
      }
    }
  }

  Future<void>? _recounting;
  final _recounted = <String>{};

  /// The colour used last.
  int get ink => choice('ink', 1);
  Future<void> recolour(String mark, int colour) async {
    if (records['mark/$mark']?['colour'] != colour) await save([(kind: 'mark', id: mark, fields: {'colour': colour})]);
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
    // Words still being written take the place of the last ones (vault.dart).
    final on = edits.length == 1 && _writing && const {'note', 'page', 'answer'}.contains(edits.single.kind) && edits.single.fields['gone'] != true;
    await _through(edits, (e) => on && e.length == 1 ? vault.writeOn(e.single, knowing: knowing) : vault.write(e, knowing: knowing));
    _changed();
    _syncSoon();
    if (knowing != null) await keepBoth();
  }

  Future<void> savePage(String id, {String? title, String? text, String? rich, String? section, String? under, bool? sticky, int? colour, Set<String> add = const {}, Set<String> drop = const {}, Map<String, int>? knowing}) {
    final fields = {'title': ?title, 'text': ?text, 'rich': ?rich, 'section': ?section, 'under': ?under, 'sticky': ?sticky, 'tint': ?colour};
    return _write([
      if (fields.isNotEmpty) (kind: 'page', id: id, fields: {...fields, 'modified': Backup.stamp(vault.now())}),
      ..._tagging(id, add, drop),
    ], knowing);
  }

  // Pictures: made small enough to travel, sealed, and sent to the other
  // devices like the words are.

  final pictures = Lately();

  /// The picture itself. Fails while it hasn't come from another device yet.
  Future<Uint8List> picture(String file) => pictures.get(file, () => vault.file(file));

  /// Keeps a picture. Throws a [VaultError] when it isn't one.
  Future<Picture> addPicture(Uint8List bytes) async {
    final ui.Image shown;
    try {
      // The device's own reader: it knows the camera's kind, and which way up.
      final data = await ui.ImmutableBuffer.fromUint8List(bytes), about = await ui.ImageDescriptor.encoded(data);
      final long = max(about.width, about.height), by = long > 1800 ? 1800 / long : 1.0;
      final codec = await about.instantiateCodec(targetWidth: max(1, (about.width * by).round()), targetHeight: max(1, (about.height * by).round()));
      shown = (await codec.getNextFrame()).image;
      codec.dispose();
      about.dispose();
      data.dispose();
    } catch (_) {
      throw const VaultError('That isn\'t a picture Ark can open.');
    }
    final w = shown.width, h = shown.height, raw = (await shown.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!.buffer.asUint8List();
    shown.dispose();
    final small = await _pack(raw, w, h), file = await vault.keepFile(small);
    if (records['picture/$file'] == null) await save([(kind: 'picture', id: file, fields: {'on': true})]);
    return Picture(file, w.toDouble(), h.toDouble());
  }

  /// Without what a camera adds, such as where it was taken.
  static Future<Uint8List> _pack(Uint8List raw, int w, int h) => Isolate.run(() {
        var p = img.Image.fromBytes(width: w, height: h, bytes: raw.buffer, bytesOffset: raw.offsetInBytes, numChannels: 4);
        var clear = false;
        for (var i = 3; i < raw.length && !clear; i += 4) {
          clear = raw[i] < 255;
        }
        for (;;) {
          if (clear) {
            final b = img.encodePng(p);
            if (b.length <= 900000) return b;
          } else {
            for (final q in const [86, 74]) {
              final b = img.encodeJpg(p, quality: q);
              if (b.length <= 900000) return b;
            }
          }
          p = img.copyResize(p, width: max(1, p.width * 3 ~/ 4), interpolation: img.Interpolation.average);
        }
      });

  Future<void> delete(String kind, String id) => save([(kind: kind, id: id, fields: {'gone': true})]);
  Future<void> restore(String kind, String id) => save([(kind: kind, id: id, fields: {'gone': false})]);
  Future<void> bringBack(Record r) => save([(kind: r.kind, id: r.id, fields: {'gone': false})]);

  /// Deleted notes and pages, last deleted first.
  List<({Record record, DateTime when})> get bin => [
        for (final r in records.all)
          if (r.gone && const {'note', 'page', 'audio'}.contains(r.kind) && r['erased'] != true) (record: r, when: DateTime.fromMillisecondsSinceEpoch(r.goneAt ?? 0)),
      ]..sort((a, b) => b.when.compareTo(a.when));

  /// Does [edits] as one thing. Gives back what undoes them.
  Future<Future<void> Function()> apply(List<Edit> edits) async {
    final undo = undoing(records, edits), now = Backup.stamp(vault.now());
    Future<void> put(List<Edit> all) async {
      await vault.write([
        for (final e in all) const {'note', 'page'}.contains(e.kind) && e.fields.keys.any(const {'title', 'text'}.contains) ? (kind: e.kind, id: e.id, fields: {...e.fields, 'modified': now}) : e,
      ], decided: true);
      _changed();
      _syncSoon();
    }

    await put(edits);
    return () => put(undo);
  }

  /// Backups of this very device, for when its own file no longer opens.
  Future<List<Copy>> get spare => Copy.all(Directory('$folder/copies'));

  /// Opens a backup in place of what's here, which is only moved aside. [key]
  /// is the recovery key it was made with; null for this device's own. [files]:
  /// the folder with its pictures and recordings. Says what's wrong, or null.
  Future<String?> openCopy(Uint8List bytes, {String? key, Directory? files}) async {
    try {
      final saved = await keys.read(), had = saved == null ? null : jsonDecode(saved) as Map<String, Object?>;
      final secret = key != null ? Secret.parse(key) : had == null ? null : Secret(base64Decode(had['secret']! as String));
      if (secret == null) return 'That key has a typing mistake in it.';
      final held = await Vault.readCopy(bytes, secret), was = key == null ? had!['device']! as String : null;
      final part = File('${_file.path}.part');
      await part.writeAsBytes(bytes, flush: true);
      if (await _file.exists()) await _file.rename('${_file.path}.aside-${DateTime.now().millisecondsSinceEpoch}');
      await part.rename(_file.path);
      if (files != null && await files.exists()) {
        final to = await Directory('${_file.path}.files').create(recursive: true);
        await for (final f in files.list()) {
          final name = f.uri.pathSegments.last;
          if (f is File && RegExp(r'^[\w-]{43}$').hasMatch(name) && !await File('${to.path}/$name').exists()) await f.copy('${to.path}/$name');
        }
      }
      // It writes under a new name: what this device wrote after the backup
      // may still come back from the others.
      await _open(secret, null);
      final name = held['setting/from:$was']?['name'];
      if (name != null) await save([(kind: 'setting', id: 'from:${vault.device}', fields: {'name': name})]);
      if (held['setting/primary']?['device'] == was || !syncing) await becomePrimary();
      return null;
    } on VaultError catch (e) {
      return e.message;
    } on FileSystemException {
      return 'The backup couldn\'t be put in place. Is there room left on this device?';
    }
  }

  Future<void> settle(Conflict c, Object? value) async {
    await vault.settle(c, value);
    // Kept, and then it has two texts after all.
    if (c.field == 'gone') await keepBoth();
    _changed();
    _syncSoon();
  }

  /// Two devices gave one note other words: both stay, as two notes. Every
  /// device works out the very same ones, so it's no matter who's first.
  Future<void> keepBoth() async {
    final mended = mending(records);
    if (mended.isNotEmpty) {
      await vault.write(mended);
      _changed();
      _syncSoon();
    }
    final both = <Record, List<Conflict>>{};
    for (final c in records.conflicts) {
      if (const {'note', 'page'}.contains(c.record.kind) && const {'title', 'text'}.contains(c.field)) (both[c.record] ??= []).add(c);
    }
    if (both.isEmpty) return;
    final edits = <Edit>[], tags = records.of('tagged').toList();
    for (final MapEntry(key: r, value: all) in both.entries) {
      final others = <String, Map<String, Held>>{};
      for (final c in all) {
        for (final h in c.choices) {
          if (canonical(h.value) != canonical(r[c.field])) (others[h.from.device] ??= {})[c.field] = h;
        }
        edits.add((kind: r.kind, id: r.id, fields: {c.field: r[c.field]}));
      }
      // Each keeps the looks, pictures and all that came with its own words.
      final looks = r.apart('rich');
      Object? look(Change? c) => looks.where((h) => identical(h.from, c)).firstOrNull?.value;
      if (looks.length > 1) {
        if (look(r.whoSet('text')) case final Object mine) edits.add((kind: r.kind, id: r.id, fields: {'rich': mine}));
      }
      for (final o in others.values) {
        final title = o['title']?.value ?? r['title'], text = o['text']?.value ?? r['text'], id = _derived('${r.key}|${canonical(title)}|${canonical(text)}');
        if (records['${r.kind}/$id'] != null) continue;
        final mark = records['mark/${r['mark']}'], when = o.values.first.from.at;
        edits.add((kind: r.kind, id: id, fields: {
          'title': title, 'text': text, 'created': r['created'], 'modified': Backup.stamp(DateTime.fromMillisecondsSinceEpoch(when)), //
          'rich': ?(looks.length > 1 ? look(o['text']?.from) : null) ?? r['rich'],
          for (final f in const ['place', 'block', 'section', 'under', 'sticky', 'tint']) f: ?r[f],
          if (mark != null && !mark.gone) 'tint': mark['colour'],
        }));
        for (final t in tags) {
          if (t.id.startsWith('${r.id}|')) edits.add((kind: 'tagged', id: '$id${t.id.substring(r.id.length)}', fields: {'on': true}));
        }
      }
    }
    await vault.write(edits);
    if (typedAt != null && DateTime.now().difference(typedAt!).inSeconds < 30) becameTwo.addAll(both.keys.map((r) => r.key));
    _changed();
    _syncSoon();
  }

  /// What became two while there was writing, until it's said (writing.dart).
  final becameTwo = <String>{};

  static String _derived(String from) => _guid(Uint8List.fromList(const DartSha256().hashSync(utf8.encode(from)).bytes.sublist(0, 16)));

  /// Bookmarks another device set differently. The main device decides.
  List<({Record record, Change other})> get bookmarksApart => [
        for (final r in records.all)
          if (r.kind == 'bookmark')
            for (final device in {for (final c in r.suggestions) c.device})
              if (r.suggestions.lastWhere((c) => c.device == device) case final c when _apart(r, c)) (record: r, other: c),
      ];

  static bool _apart(Record r, Change c) => (c.fields['gone'] == true) != (r['gone'] == true || r.names.isEmpty) || c.fields.entries.any((e) => const {'place', 'block'}.contains(e.key) && canonical(e.value) != canonical(r[e.key]));

  /// All of it as that device had it: [c] may only say what changed.
  static Map<String, Object?> _said(Record r, Change c) => {
        for (final s in r.suggestions)
          if (s.device == c.device && s.seq <= c.seq) ...s.fields,
      };

  /// [other] null keeps what the main device has.
  Future<void> pickBookmark(Record r, Change? other) => save([
        (kind: 'bookmark', id: r.id, fields: other == null
            ? {...r.values, 'gone': r['gone'] == true}
            : switch (_said(r, other)) {
                // An Ark up to 0.15.1 wrote down only what changed: the rest is as it was here.
                final said => {'gone': false, for (final f in const ['place', 'title', 'snippet', 'block']) f: said.containsKey('place') || said['gone'] == true ? null : r[f], ...said, 'chosen': true},
              }),
      ]);

  /// The publication a place is in, as JW Library files its bookmarks.
  static Place filed(Place at) => Place(symbol: at.symbol, issue: at.issue, language: at.language ?? 0, type: 1);

  /// What a bookmark says that is put at [p].
  Map<String, Object?> bookmarkAt(Put p) {
    final at = p.place!, v = p.block?[0] == 2 ? p.block![1] : null;
    return {'place': at.key, 'title': putName(p), 'snippet': at.isBible && v != null ? bible?.chapter(at.book!, at.chapter!)[v]?.replaceAll('\n', ' ') : null, 'block': p.block};
  }

  /// Changes bookmark [id], or makes it. Luca did it himself, so it counts from
  /// any device, and goes into the file for JW Library.
  Future<void> setBookmark(String id, Map<String, Object?> fields) => _decide([(kind: 'bookmark', id: id, fields: {...?records['bookmark/$id']?.values, ...fields, 'gone': false, 'chosen': true})]);
  Future<void> dropBookmark(String id) => _decide([(kind: 'bookmark', id: id, fields: const {'gone': true, 'chosen': true})]);

  Future<void> _decide(List<Edit> edits) async {
    await vault.write(edits, decided: true);
    _changed();
    _syncSoon();
  }

  // Tags

  /// Every tag, and how many notes and studies it's on.
  Map<String, int> get tagUse {
    final all = {for (final r in records.of('tag')) r.id: 0};
    for (final t in [for (final n in study.notes) ...n.tags, for (final p in study.pages) ...p.tags]) {
      all[t] = (all[t] ?? 0) + 1;
    }
    return all;
  }

  Future<void> newTag(String t) => save([(kind: 'tag', id: t, fields: const {'on': true, 'gone': false})]);

  /// The notes and studies a tag is on, by the start of their records' names.
  List<String> _on(String t) => [for (final r in records.of('tagged')) if (r.id.substring(r.id.indexOf('|') + 1) == t) r.id.substring(0, r.id.indexOf('|'))];

  /// Everything on [t] gets [to] instead. Hands back what undoes it.
  Future<Future<void> Function()> renameTag(String t, String to) async {
    final on = _on(t), had = {..._on(to)}, was = tagUse.containsKey(to);
    await save([
      (kind: 'tag', id: to, fields: const {'on': true, 'gone': false}),
      for (final id in on) ...[(kind: 'tagged', id: '$id|$to', fields: const {'on': true, 'gone': false}), (kind: 'tagged', id: '$id|$t', fields: const {'gone': true})],
      (kind: 'tag', id: t, fields: const {'gone': true}),
    ]);
    return () => save([
          (kind: 'tag', id: t, fields: const {'on': true, 'gone': false}),
          for (final id in on) ...[(kind: 'tagged', id: '$id|$t', fields: const {'on': true, 'gone': false}), if (!had.contains(id)) (kind: 'tagged', id: '$id|$to', fields: const {'gone': true})],
          if (!was) (kind: 'tag', id: to, fields: const {'gone': true}),
        ]);
  }

  Future<Future<void> Function()> dropTag(String t) async {
    final on = _on(t);
    await save([for (final id in on) (kind: 'tagged', id: '$id|$t', fields: const {'gone': true}), (kind: 'tag', id: t, fields: const {'gone': true})]);
    return () => save([(kind: 'tag', id: t, fields: const {'on': true, 'gone': false}), for (final id in on) (kind: 'tagged', id: '$id|$t', fields: const {'on': true, 'gone': false})]);
  }

  // Folders for pages: "Talks", and in it "Talks/Public talks"

  /// Every folder by its path, also empty ones, in order.
  List<String> get folders {
    final all = <String>{for (final r in records.of('folder')) r.id, for (final p in study.every) if (p.section.isNotEmpty) p.section};
    for (final f in [...all]) {
      if (f.contains('/')) all.add(f.split('/').first);
    }
    return all.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  // A locked folder: what's in it is in no list, search or Home, and the folder
  // asks for a finger each time. The lock goes to the other devices.

  final _opened = <String>{};
  bool lockedFolder(String path) => switch (records['folder/$path']) { final Record r => !r.gone && r['locked'] == true, _ => false };

  /// The locked folder [section] is in, or is.
  String? lockOver(String section) => section.isEmpty ? null : lockedFolder(section) ? section : section.contains('/') && lockedFolder(section.split('/').first) ? section.split('/').first : null;

  /// The same, but only if it's closed.
  String? shutOver(String section) => switch (lockOver(section)) { final String f when !_opened.contains(f) => f, _ => null };

  /// Whether [r] may not be shown or named now.
  bool hides(Record r) => r.kind == 'page' && shutOver('${r['section'] ?? ''}') != null;
  Future<void> lockFolder(String path, bool on) async {
    // He's in it: it closes when it's left.
    on ? _opened.add(path) : _opened.remove(path);
    await save([(kind: 'folder', id: path, fields: {'on': true, 'gone': false, 'locked': on})]);
  }

  void openFolder(String path) {
    if (_opened.add(path)) _changed();
  }

  /// All of them, but for the one he's in.
  void closeFolders({String but = ''}) {
    final keep = lockOver(but), n = _opened.length;
    _opened.removeWhere((f) => f != keep);
    if (_opened.length != n) _changed();
  }

  static String tidyFolder(String s) => s.split('/').map((p) => p.trim()).where((p) => p.isNotEmpty).take(2).join('/');

  Future<void> addFolder(String path) => save([(kind: 'folder', id: path, fields: {'on': true, 'gone': false})]);

  /// Another name, for everything in it too. Merges with one of that name.
  Future<void> renameFolder(String from, String to) => _refolder(from, (path) => '$to${path.substring(from.length)}');

  /// The folder goes; what's in it moves up, never away.
  Future<void> dropFolder(String path) => _refolder(path, (_) => path.contains('/') ? path.split('/').first : '');

  Future<void> _refolder(String from, String Function(String path) to) {
    bool inside(String p) => p == from || p.startsWith('$from/');
    return save([
      for (final f in folders)
        if (inside(f)) ...[
          (kind: 'folder', id: f, fields: {'on': true, 'gone': true}),
          if (tidyFolder(to(f)) case final n when n.isNotEmpty) (kind: 'folder', id: n, fields: {'on': true, 'gone': false, if (to(f).isNotEmpty && lockedFolder(f)) 'locked': true}),
        ],
      for (final p in study.every)
        if (inside(p.section)) (kind: 'page', id: p.id, fields: {'section': tidyFolder(to(p.section))}),
    ]);
  }

  // JW Library's backups

  List<Source> get sources => [
        for (final e in ((vault.local('sources') ?? const <String, Object?>{}) as Map<String, Object?>).entries)
          if (e.value case {'name': final String name, 'made': final int made, 'taken': final int taken, 'raw': final String raw, 'ours': final bool ours})
            Source(e.key, name, DateTime.fromMillisecondsSinceEpoch(made), DateTime.fromMillisecondsSinceEpoch(taken), raw, ours),
      ]..sort((a, b) => a.ours == b.ours ? a.name.compareTo(b.name) : a.ours ? -1 : 1);

  /// Which JW Library [b] is from, if that's certain. Null: Luca has to say.
  Future<Source?> whose(Opened b) async {
    final said = ((vault.local('jw called') as Map?)?[b.name] as List?) ?? const [], all = sources.where((s) => s.id == b.source || said.contains(s.id));
    final fits = [for (final s in all) if (!await stranger(vault, source: s.id, holding: b.holding)) s];
    return fits.length == 1 ? fits.single : null;
  }

  /// A new JW Library, under a name that isn't taken yet.
  Opened unknown(Opened b) {
    for (var n = 1;; n++) {
      final name = n == 1 ? b.name : '${b.name} $n', id = sourceOf(name);
      if (!sources.any((s) => s.id == id || s.name == name)) return b.as(id, name);
    }
  }

  /// Reads and checks a backup. Throws a [BackupError] that says what's wrong.
  static Future<Opened> look(Uint8List bytes) async {
    final (name, made, holding) = await Isolate.run(() {
      final b = Backup.open(bytes);
      return (b.deviceName, b.made, b.read());
    });
    return Opened(bytes, name, made, holding);
  }

  /// Backups from before Ark knew about typed answers and playlists are looked
  /// at once more.
  Future<void> _answers = Future.value();
  Future<void> _oldAnswers() async {
    var any = false;
    for (final s in sources) {
      if (vault.local('source ${s.id}') case {'answers': true, 'lists': true}) continue;
      final raw = await vault.file(s.raw);
      await _keepMedia(raw);
      await takeLater(vault, source: s.id, holding: await _holdingOf(raw));
      any = true;
    }
    if (!any) return;
    _changed();
    _syncSoon();
  }

  static Future<Holding> _holdingOf(Uint8List raw) => Isolate.run(() => Backup.open(raw).read());
  static Future<Map<String, ({String name, String path, String type, Uint8List bytes})>> _mediaIn(Uint8List raw) => Isolate.run(() {
        final b = Backup.open(raw), used = {for (final e in b.read().entries) if (e.key.startsWith('listed/')) ...mediaOf(e.value)};
        return b.media()..removeWhere((h, _) => !used.contains(h));
      });

  /// The pictures and files of the playlists in a backup, for the other devices.
  Future<void> _keepMedia(Uint8List raw) async {
    final all = await _mediaIn(raw), edits = <Edit>[];
    var room = mostMedia - records.of('media').fold(0, (n, r) => n + (r['parts'] == null ? 0 : r['size'] as int? ?? 0));
    for (final MapEntry(key: hash, value: m) in all.entries) {
      if (records['media/$hash'] != null) continue;
      final size = m.bytes.length, goes = size <= largestMedia && size <= room;
      if (goes) room -= size;
      edits.add((kind: 'media', id: hash, fields: {
        'name': m.name, 'path': m.path, 'type': m.type, 'size': size, //
        if (goes) 'parts': [for (var i = 0; i < size; i += mediaPiece) await vault.keepFile(Uint8List.sublistView(m.bytes, i, min(size, i + mediaPiece)))],
      }));
    }
    if (edits.isNotEmpty) await vault.write(edits);
  }

  /// Every playlist, with what to show of it.
  Future<List<({String name, List<PlaylistItem> items})>> playlists() async => [
        for (final e in listsOf(records).entries)
          (name: e.key, items: [for (final r in e.value) await _listed(r)]),
      ];

  Future<PlaylistItem> _listed(Record r) async {
    Map<String, Object?>? first(String f) => ((r[f] as List?) ?? const []).firstOrNull as Map<String, Object?>?;
    final file = first('files'), at = first('at'), ticks = at?['BaseDurationTicks'] ?? file?['DurationTicks'], picture = r['picture'];
    String? trouble;
    for (final h in mediaOf(r.values)) {
      final m = records['media/$h'], parts = (m?['parts'] as List?)?.cast<String>();
      if (m != null && parts == null) trouble = 'Too large to send to your other devices (${megabytes(m['size']! as int)})';
      if (parts != null && !(await Future.wait(parts.map(vault.hasFile))).every((x) => x)) trouble ??= 'Its file is still on its way';
    }
    final kept = records['media/${file?['hash']}'], length = ticks is int && ticks > 0 ? Duration(microseconds: ticks ~/ 10) : null;
    return PlaylistItem('${(r['item'] as Map?)?['Label'] ?? ''}', picture is String ? picture : null, at?['place'] is String ? Place.parse(at!['place']! as String) : null, '${kept?['type'] ?? ''}', length,
        trouble: trouble, file: file?['hash'] as String?, fileName: '${kept?['name'] ?? kept?['path'] ?? ''}');
  }

  final _covers = Lately(room: 12 << 20);

  /// The little picture of something in a playlist. Fails while it isn't here.
  Future<Uint8List> coverOf(String hash) => _covers.get(hash, () async => await media(hash) ?? (throw const VaultError('It isn\'t here yet.')));

  /// A picture or file of a playlist, or null while it isn't here.
  Future<Uint8List?> media(String hash) async {
    final parts = (records['media/$hash']?['parts'] as List?)?.cast<String>();
    if (parts == null) return null;
    final out = BytesBuilder(copy: false);
    for (final p in parts) {
      if (!await vault.hasFile(p)) return null;
      out.add(await vault.file(p));
    }
    return out.takeBytes();
  }

  // One backup at a time: two at once would both be compared with the one before.
  Future<void> _taking = Future.value();
  Future<Intake> _inTurn(Future<Intake> Function() work) {
    final mine = _taking.then((_) => work());
    _taking = mine.then((_) {}, onError: (_) {});
    return mine;
  }

  Map<String, Object?> get _sources => (vault.local('sources') ?? const <String, Object?>{}) as Map<String, Object?>;

  Future<Intake> take(Opened b, {required bool ours, bool sure = false}) => _inTurn(() async {
        await _answers;
        final all = _sources;
        final done = await takeIn(vault, source: b.source, made: b.made, holding: b.holding, sure: sure, ours: ours, also: () async {
          await _keepMedia(b.bytes);
          final said = (vault.local('jw called') as Map?)?.cast<String, Object?>() ?? const <String, Object?>{};
          return {
            if (b.called case final c?) 'jw called': {...said, c: {...?(said[c] as List?), b.source}.toList()},
            'sources': {..._sources, b.source: {'name': b.name, 'made': b.made.millisecondsSinceEpoch, 'taken': DateTime.now().millisecondsSinceEpoch, 'raw': await vault.keepFile(b.bytes), 'ours': ours, 'was': ?_rawOf(all[b.source])}},
          };
        });
        if (done.result != IntakeResult.done) return done;
        return _taken(b.source, b.name, all, done);
      });

  Future<Intake> _taken(String id, String name, Map<String, Object?> then, Intake done) async {
    await vault.write([(kind: 'setting', id: 'from:${vault.device}.$id', fields: {'name': name})]);
    await _oneBack(then, id);
    await keepBoth();
    _changed();
    _syncSoon();
    return done;
  }

  static String? _rawOf(Object? source) => source is Map ? source['raw'] as String? : null;

  /// Of each JW Library the last file is needed, and the one before it is kept
  /// to be safe. What was before that goes: each is all of it over again.
  Future<void> _oneBack(Map<String, Object?> then, String id) async {
    final old = then[id] is Map ? (then[id]! as Map)['was'] : null;
    if (old is! String) return;
    final now = _sources;
    if (now.values.any((s) => s is Map && (s['raw'] == old || s['was'] == old))) return;
    try {
      await vault.dropFile(old);
    } on FileSystemException {
      // It only takes up room.
    }
  }

  /// Takes in what JW Library has on this PC right now. If its last backup is
  /// here, that one is brought up to date as well, where that can be done
  /// whole.
  Future<Intake> takeFolder(Taken t, {required String id, required String name, bool sure = false}) => _inTurn(() async {
        await _answers;
        final now = DateTime.now(), all = _sources, s = sources.where((s) => s.id == id).firstOrNull;
        final done = await takeIn(vault, source: id, made: now, holding: t.holding, sure: sure, also: () async {
          if (s == null) return const {};
          // Gone when Ark was put back from an older backup of itself.
          final whole = !await vault.hasFile(s.raw) ? null : await _fresher(await vault.file(s.raw), t.database, now).onError((_, _) => null);
          // A file made from the old one would put old things back there.
          if (whole == null) return {'sources': {..._sources, id: {..._sources[id]! as Map<String, Object?>, 'behind': true}}};
          await _keepMedia(whole);
          return {
            'sources': {..._sources, id: {'name': s.name, 'made': now.millisecondsSinceEpoch, 'taken': now.millisecondsSinceEpoch, 'raw': await vault.keepFile(whole), 'ours': true, 'was': s.raw}},
          };
        });
        if (done.result != IntakeResult.done) return done;
        return _taken(id, name, all, done);
      });

  /// A file for [s] with everything merged in. Checked before it's returned.
  Future<({String name, Uint8List bytes, Future<void> Function() given})> make(Source s) async {
    await _answers;
    await vault.settled();
    if (_sources[s.id] case {'behind': true}) {
      throw const BackupError('Since its last backup, this JW Library got a picture or a file that only a full backup brings along. Make a backup in JW Library and open it in Ark, then a file can be made.');
    }
    final raw = await vault.file(s.raw), now = DateTime.now(), knowing = records.seen;
    final needs = {for (final h in await _lacks(raw, records)) h: ?await media(h)};
    final (bytes, holding) = await _merge(raw, records, now, needs);
    return (name: 'Ark_${_day(now)}.jwlibrary', bytes: bytes, given: () => handed(vault, source: s.id, holding: holding, knowing: knowing));
  }

  static Future<Set<String>> _lacks(Uint8List raw, Records records) => Isolate.run(() => Backup.open(raw).lacks(records));
  static Future<Uint8List?> _fresher(Uint8List raw, Uint8List db, DateTime now) => Isolate.run(() => Backup.open(raw).fresher(db, now));
  static Future<(Uint8List, Holding)> _merge(Uint8List raw, Records records, DateTime now, Map<String, Uint8List> media) => Isolate.run(() {
        try {
          return Backup.open(raw).merged(records, now, media);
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

  /// What [s]'s last backup has beyond notes and highlights.
  Future<Extras> extras(Source s) async {
    final raw = await vault.file(s.raw);
    return Isolate.run(() => Backup.open(raw).extras());
  }

  /// Asks jw.org what the publications are called that this Ark has no name for.
  Future<void> askNames() async {
    final odd = {for (final p in study.used) if (!isOwnPlace(p) && p.split('|').first.isNotEmpty && !hasName(p)) p.split('|').first};
    if (odd.isEmpty) return;
    final got = await shelf.called(odd);
    if (got.keys.every(laterNames.containsKey)) return;
    laterNames = got;
    _study = null; // sorted by name
    _changed();
  }

  /// Files in [s]'s last backup, by their place in it: pictures up to 60 MB, or
  /// the one that's asked for. Only ever in memory.
  Future<Map<String, Uint8List>> filesOf(Source s, {String? only}) async {
    final raw = await vault.file(s.raw);
    return Isolate.run(() => Backup.open(raw).files(only: only));
  }

  // Files of one's own, to read like any publication. The file, its name and
  // its headings stay on this device: only what's marked and written on it
  // goes to the others.

  List<OwnFile> get own => _own ??= _vault == null ? const [] : [for (final j in [...?(vault.local('own files') as List?), ...vault.locals(_ownFile).values]) OwnFile.fromJson(j as Map<String, Object?>)];
  List<OwnFile>? _own;
  static const _ownFile = 'own file ';
  /// Whether JW Library can open it: jw.org's own, also as a file of one's own.
  bool inJw(String publication) => !isOwn(publication) || !isOwnPlace(publication) && own.any((o) => o.key == publication && o.jw);
  bool isOwn(String publication) => isOwnPlace(publication) || ownNames.containsKey(publication);

  void _ownChanged() {
    _own = _study = null;
    ownNames = {for (final f in own) f.key: f.name};
    shelf
      ..own = {for (final f in own) f.key: f}
      ..ownBytes = vault.file
      ..ownSaid = _ownSaid
      ..keepOwnSaid = _keepOwnSaid;
  }

  /// Whether that stored file is one of his own, or its words: those go nowhere.
  bool staysHere(String stored) => own.any((o) => o.file == stored) || _ownWords.containsValue(stored);

  // The words of one's own files, sealed like the files are and as local: else
  // each start would read all of them through again. By file, and by how
  // they're read: another number here, and it's done anew.
  static const _ownSays = 'own words 1 ';
  late final _ownWords = vault.locals(_ownSays).cast<String, String>();
  Future<Uint8List?> _ownSaid(String file) async {
    final name = _ownWords[file];
    if (name == null || !await vault.hasFile(name)) return null;
    return vault.file(name);
  }

  Future<void> _keepOwnSaid(String file, Uint8List words) async {
    final name = await vault.keepFile(words);
    if (!own.any((o) => o.file == file)) return vault.dropFile(name); // gone meanwhile
    _ownWords[file] = name;
    await vault.write(const [], local: {'$_ownSays$file': name});
  }

  Future<void> _dropOwnSaid(String file) async {
    final name = _ownWords.remove(file);
    if (name == null) return;
    await vault.write(const [], local: {'$_ownSays$file': null});
    if (!_ownWords.containsValue(name)) await vault.dropFile(name);
  }

  Future<void> _keepOwn(List<OwnFile> all, String changed) async {
    // Only the one that changed. An Ark before 0.15.4 had them in one list.
    final old = (vault.local('own files') as List?)?.isNotEmpty ?? false, now = all.where((f) => f.key == changed).firstOrNull;
    await vault.write(const [], local: {
      if (old) 'own files': const <Object>[],
      if (old) for (final f in all) '$_ownFile${f.key}': f.toJson(),
      '$_ownFile$changed': now?.toJson(),
    });
    _ownChanged();
    shelf.forget(changed);
    notifyListeners();
  }

  static Future<String> _printOf(Uint8List b) => Isolate.run(() => OwnFile.printOf(b));
  static Future<OwnFile> _readOwn(String name, Uint8List b) => Isolate.run(() => OwnFile.read(name, b));

  /// Adds a file. Gives back what it is called on the shelf; a [ShelfError]
  /// says why it can't be.
  Future<String> addOwn(String name, Uint8List bytes) => _ownInTurn(() => _addOwn(name, bytes));

  // One after the other: each writes the whole list, and two at once would lose one.
  Future<void> _ownTurn = Future.value();
  Future<T> _ownInTurn<T>(Future<T> Function() work) {
    final mine = _ownTurn.then((_) => work());
    _ownTurn = mine.then((_) {}, onError: (_) {});
    return mine;
  }

  Future<String> _addOwn(String name, Uint8List bytes) async {
    if (name.toLowerCase().endsWith('.jwpub') && !JwPub.can) throw const ShelfError('This copy of Ark can\'t read .jwpub files.');
    // A PDF has a thread of its own, which must be the one that shows it later.
    final f = name.toLowerCase().endsWith('.pdf') ? await OwnFile.read(name, bytes, print: await _printOf(bytes)) : await _readOwn(name, bytes), file = await vault.keepFile(bytes);
    if (own.where((o) => o.file == file).firstOrNull case final OwnFile o) return o.key;
    var key = f.key;
    if (f.jw) {
      // Notes JW Library made in it say what it's called there.
      final ids = {for (final p in f.parts) p.document}, seen = <String, int>{};
      for (final r in records.all) {
        final at = r['place'];
        if (at is! String) continue;
        final p = Place.parse(at);
        if (p.symbol != null && ids.contains(p.document)) seen[p.publication] = (seen[p.publication] ?? 0) + 1;
      }
      if (seen.isNotEmpty) key = (seen.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    }
    // The same publication again is its newer copy; another one of that name isn't.
    final before = own.where((o) => o.key == key).firstOrNull;
    if (before != null && !before.parts.any((p) => f.parts.any((q) => q.document == p.document))) key = 'own-${file.replaceAll(RegExp('[^A-Za-z0-9]'), '').substring(0, 12)}|0';
    await _keepOwn([for (final o in own) if (o.key != key) o, f.filed(key, file)], key);
    if (before != null && before.key == key) {
      await vault.dropFile(before.file);
      await _dropOwnSaid(before.file);
    }
    return key;
  }

  /// Takes the file off this device. What was marked on it stays.
  Future<void> dropOwn(OwnFile f) => _ownInTurn(() => _dropOwn(f));
  Future<void> _dropOwn(OwnFile f) async {
    await _keepOwn([for (final o in own) if (o.key != f.key) o], f.key);
    await vault.dropFile(f.file);
    await _dropOwnSaid(f.file);
    await _keep({
      'reading': [for (final r in reading) if (r.at.publication != f.key) [r.at.key, r.title, r.when]],
      'linked': [for (final r in linked) if (r.at.publication != f.key) [r.at.key, r.title, r.name, r.when]],
    });
  }

  // Recordings: encrypted files on this device. Their names go to the others,
  // the sound itself only when he puts it in the cloud (clouds.dart).
  late final clouds = Clouds(this);

  late final Player player = Player(sound)
    ..onLength = (id, d) {
      final r = records['audio/$id'];
      if (r != null && (r['ms'] as int? ?? 0) == 0) unawaited(save([(kind: 'audio', id: id, fields: {'ms': d.inMilliseconds})]));
    };
  late final Tape tape = Tape(sound, folder!, (t) => addAudio(t.bytes, [if (t.of.isNotEmpty) t.of else ?t.said.title, _recordingName(DateTime.now())].join(', '), 'm4a', length: t.length, wave: t.wave, id: t.id, said: t.said), awake: native.recording, ears: () => choice('live words', true) ? ears : null, newId: newId, dropped: (id) async {
    // A study may hold it: there it says what became of it.
    if (records.of('page').any((r) => '${r['rich'] ?? ''}'.contains(id))) await save([(kind: 'audio', id: id, fields: {'title': 'Thrown away', 'gone': true, 'erased': true})]);
  });

  /// What writes down what's said: see ears.dart.
  late Ears ears = Ears('${folder!}/ears')..look().then((_) => _closed ? null : scribe.back()).ignore();
  /// What's said in a recording; null if nobody listened to it yet.
  Said? saidIn(String id) {
    final r = records['audio/$id'];
    if (r == null) return null;
    final had = _saidIn[id];
    if (had != null && had.$1 == r.turn) return had.$2;
    final s = Said.of(r), now = s == null || s.isEmpty ? null : s;
    _saidIn[id] = (r.turn, now);
    return now;
  }

  /// Whether [q] is in the name of [c] or said in it, and there what's around it.
  String? heardIn(Recorded c, String q) {
    final hit = saidIn(c.id)?.find(q).firstOrNull;
    if (hit != null) {
      final ((t, w), n) = hit;
      final words = saidIn(c.id)!.turns[t].words, a = max(0, w - 6), z = min(words.length, w + n + 14);
      return '${a > 0 ? '…' : ''}${words.sublist(a, z).join(' ')}${z < words.length ? '…' : ''}';
    }
    return [for (final w in q.toLowerCase().split(RegExp(r'\s+'))) if (w.isNotEmpty) w].every((w) => c.title.toLowerCase().contains(w)) ? '' : null;
  }

  final _saidIn = <String, (int, Said?)>{};
  late final Scribe scribe = Scribe(this);

  List<Recorded> get clips => [
        for (final r in records.of('audio'))
          Recorded(r.id, '${r['title'] ?? ''}', '${r['type'] ?? 'm4a'}', '${r['file'] ?? ''}', '${r['on'] ?? ''}', r['size'] as int? ?? 0, Duration(milliseconds: r['ms'] as int? ?? 0), DateTime.tryParse('${r['made']}') ?? DateTime(2027), '${r['wave'] ?? ''}', r['star'] == true),
      ]..sort((a, b) => a.star != b.star ? (a.star ? -1 : 1) : b.made.compareTo(a.made));

  static String _recordingName(DateTime t) => 'Recording, ${t.day} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][t.month - 1]} ${t.hour}:${'${t.minute}'.padLeft(2, '0')}';

  /// Plays [c], or holds it, or goes on; [from] is a place in it. Says what's
  /// wrong, or null.
  Future<String?> playClip(Recorded c, {Duration? from}) async {
    final p = player;
    if (p.id == c.id && !p.ended) {
      if (from != null) await p.seek(from);
      if (from == null || !p.playing) await (p.playing ? p.hold() : p.on());
      return null;
    }
    if (!vault.holds(c.file)) {
      if (!clouds.has(c.id)) return 'The sound is only on ${nameOf(c.on)}. Put it in the cloud there, and it plays here too.';
      final wrong = await clouds.fetch(c, now: true);
      // Something else may have been put on meanwhile.
      if (wrong != null || !vault.holds(c.file) || p.playing) return wrong;
    }
    try {
      p.gaps = saidIn(c.id)?.gaps ?? const [];
      await p.play(c.id, await vault.file(c.file), c.mime, c.length);
      if (from != null) await p.seek(from);
    } on VaultError catch (e) {
      return e.message;
    } catch (_) {
      await p.stop();
      return 'This device can\'t play that kind of file.';
    }
    return null;
  }

  Future<String> addAudio(Uint8List bytes, String title, String type, {Duration length = Duration.zero, String wave = '', String id = '', Said said = Said.empty}) async {
    if (bytes.isEmpty) throw const VaultError('There was nothing in it.');
    final file = await vault.keepFile(bytes);
    final to = id.isEmpty ? newId() : id, words = said.since();
    await save([(kind: 'audio', id: to, fields: {...words, 'title': title, 'type': type, 'file': file, 'on': vault.device, 'size': bytes.length, 'ms': length.inMilliseconds, if (wave.isNotEmpty) 'wave': wave, 'made': DateTime.now().toUtc().toIso8601String()})]);
    return to;
  }

  /// Keeps what was said as [now]; only what changed is written.
  Future<void> sayIn(String id, Said now) async {
    final more = now.since(saidIn(id) ?? Said.empty);
    if (more.isNotEmpty) await save([(kind: 'audio', id: id, fields: more)]);
  }

  Future<void> eraseAudio(Record r) async {
    final words = Said.of(r, all: true);
    final file = '${r['file'] ?? ''}';
    if (r['cloud'] != null || clouds.waits(r.id)) await clouds.erase(r.id);
    await save([(kind: 'audio', id: r.id, fields: {'erased': true, if (words != null) ...Said.empty.since(words)})]);
    if (file.isNotEmpty) await _silence();
  }

  /// The sound of recordings deleted for good, on whichever device: gone here.
  Future<void> _silence() async {
    final all = [for (final r in records.all) if (r.kind == 'audio') r], kept = {for (final r in all) if (r['erased'] != true) r['file']}; // the same sound may have been added twice
    for (final m in records.of('media')) {
      kept.addAll((m['parts'] as List?) ?? const []);
    }
    for (final f in {for (final r in all) if (r['erased'] == true) r['file']}) {
      if (f is String && vault.holds(f) && !kept.contains(f)) await vault.dropFile(f);
    }
  }

  /// Recordings that couldn't be kept, or that Ark was closed in the middle of.
  Future<void> rescue() async {
    await for (final f in Directory(folder!).list()) {
      if (f is! File || !Tape.file.hasMatch(f.uri.pathSegments.last) || f.path == tape.path) continue;
      try {
        final b = await f.readAsBytes(), day = await f.lastModified();
        var whole = false;
        for (var i = 0; i + 8 <= b.length;) {
          final size = b[i] << 24 | b[i + 1] << 16 | b[i + 2] << 8 | b[i + 3];
          if (String.fromCharCodes(b.sublist(i + 4, i + 8)) == 'moov') whole = true;
          if (size < 8) break;
          i += size;
        }
        final name = RegExp(r'^recording-\d+-(.+)\.aac$').firstMatch(f.uri.pathSegments.last)?[1] ?? '';
        if (f.path.endsWith('.aac')) {
          final made = intoM4a(b);
          if (made != null) await addAudio(made.bytes, _recordingName(day), 'm4a', length: made.length, id: name);
        } else if (whole) { // without its end nothing can play it: then it goes, but not at once
          await addAudio(b, _recordingName(day), 'm4a');
        } else if (DateTime.now().difference(day).inDays < 30) {
          continue;
        }
        await f.delete();
      } catch (_) {} // the others all the same; this one waits for the next time
    }
  }

  // Devices in step

  bool get syncing => vault.local('sync on') == true;
  String syncState = '';
  bool syncTrouble = false;

  /// The mailbox couldn't be reached; what's saved here goes across later.
  bool offline = false;

  /// How many pictures and files came in since Ark opened.
  int filesIn = 0;

  /// Something is going across this moment. Not while it only waits: without a
  /// connection the boat in the title bar would sail all day.
  bool get onItsWay => _busy;
  bool _busy = false, _again = false, _closed = false;
  bool get closed => _closed;
  int _misses = 0;
  Timer? _soon, _came, _later;
  Relay? _relay;
  StreamSubscription<int>? _news;

  /// Not on the screen. A phone then lets go of the line, which would wake its
  /// radio every minute; [back] catches up.
  bool _away = false;

  /// How often the line that brings news was dropped soon after it was made.
  int _drops = 0;

  Future<void> setSync(bool on) async {
    await _keep({'sync on': on});
    if (on) return syncNow();
    _soon?.cancel();
    await _hangUp();
    syncState = '';
    syncTrouble = offline = false;
    notifyListeners();
    steps.tell();
  }

  Future<void> _hangUp() async {
    // Let go of at once: closing can take a while on a dead line, and a round
    // that begins meanwhile makes a line of its own.
    final n = _news, relay = _relay;
    _news = null;
    _relay = null;
    _came?.cancel();
    relay?.close();
    await n?.cancel();
  }

  /// What's written goes across once the writing has stopped for a moment:
  /// every round wakes the radio, and each pause between two sentences is a save.
  void _syncSoon([Duration? wait]) {
    if (_vault == null || !syncing || _closed) return;
    _soon?.cancel();
    if (wait == null) _asked ??= DateTime.now();
    _soon = Timer(wait ?? const Duration(seconds: 2), wait == null ? _whenStill : syncNow);
  }

  DateTime? _asked;
  void _whenStill() {
    final more = stillFor(DateTime.now(), typedAt, _asked);
    more == Duration.zero ? syncNow() : _soon = Timer(more, _whenStill);
  }

  /// How much longer to wait: until 8 seconds after the last letter, and never
  /// more than a minute and a half after it was first [asked] for.
  static Duration stillFor(DateTime now, DateTime? typed, DateTime? asked) {
    if (typed == null) return Duration.zero;
    final quiet = typed.add(const Duration(seconds: 8)), latest = (asked ?? now).add(const Duration(seconds: 90)), until = quiet.isBefore(latest) ? quiet : latest;
    return until.isAfter(now) ? until.difference(now) : Duration.zero;
  }

  bool get _writing => typedAt != null && DateTime.now().difference(typedAt!) < const Duration(seconds: 10);

  /// Ark goes to the background: what's waiting goes across now.
  void leaving() {
    typedAt = null;
    _away = native.phone;
    // In a pocket nothing is fetched that can wait.
    _shelf?.hands.resting = _away;
    if (_away) _bibleAgain?.cancel();
    if (_vault != null) clouds.resting = _away;
    if (_vault != null) {
      tape.unseen = true;
      scribe.resting = true;
    }
    final waits = (_soon?.isActive ?? false) || _vault?.tail != null;
    if (waits) return _syncSoon(const Duration(milliseconds: 500));
    if (_away && !_busy) unawaited(_hangUp());
  }

  /// It's looked at again.
  void back() {
    newDay();
    _away = false;
    _misses = _drops = 0;
    _shelf?.hands.resting = false;
    if (_vault != null) clouds.resting = false;
    if (_vault != null) {
      tape.unseen = false;
      scribe.resting = false;
    }
    _bringBibles();
    if (_delve case final d? when d.busy) d.back();
    unawaited(syncNow());
    if (_vault != null) unawaited(clouds.go());
  }

  /// A page that was written on is closed.
  void wrote() => _vault?.tail == null ? null : _syncSoon(const Duration(seconds: 2));

  /// How far syncing is, apart from everything else: it says nothing about
  /// the notes, so the pages needn't be drawn again for it.
  final steps = Steps();

  Future<void> syncNow() async {
    if (_vault == null || !syncing || _closed) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    _asked = null;
    var came = false;
    final before = '${records.seen}';
    if (syncState.isEmpty) syncState = 'Checking…';
    steps.tell();
    try {
      final relay = _relay ??= await Relay.open(_secret!, host: host ?? Relay.home);
      final r = await (Sync(vault, relay, _secret!)..rests = (() => _away)).round();
      came = r.files > 0;
      filesIn += r.files;
      _misses = 0;
      offline = false;
      await keepBoth();
      syncTrouble = r.disagree || r.unreadable > 0 || records.clashes.isNotEmpty;
      // By the hour is enough: each time is a piece more in the file.
      if (r.newer == null && (lastSync == null || DateTime.now().difference(lastSync!).inMinutes >= 60)) await _keep({'synced': DateTime.now().millisecondsSinceEpoch});
      final now = DateTime.now(), at = '${now.hour}:${'${now.minute}'.padLeft(2, '0')}';
      updates.behind = r.newer;
      syncState = r.newer != null
          ? 'Waiting for an update. Another device has a newer Ark (0.${r.newer}). What you write is saved here and goes across after.'
          : syncTrouble
          ? 'Two devices don\'t agree. Nothing was lost; both versions are kept. Tell Claude about it.'
          : r.waiting > 0
              ? 'Waiting for the rest from another device'
              : 'In step at $at';
      _away ? await _hangUp() : _listen(relay);
    } catch (e) {
      _misses = min(_misses + 1, 10);
      offline = true;
      await _hangUp();
      syncState = switch (e) {
        Refused(full: true) => 'The place where your devices meet is full. Everything is saved here. Tell Claude about it.',
        Refused(:final status) => 'The place where your devices meet doesn\'t answer well just now ($status). Everything is saved here and goes across later.',
        VaultError() => '$e',
        FileSystemException() => 'What came from your other devices couldn\'t be stored here. Is there room left on this device?',
        _ => 'No connection. Everything is saved here and goes across later.',
      };
      // Asking without a connection costs nothing, so it's found soon after
      // it's back. A server in trouble is left alone longer each time.
      if (!_away) _syncSoon(Duration(seconds: min(e is Refused || e is VaultError || e is FileSystemException ? 1800 : 60, 15 * pow(2, _misses).toInt())));
    } finally {
      _busy = false;
      // Nothing new: the screens needn't be worked out again.
      if (!_closed) {
        if ('${records.seen}' != before || came) {
          _changed();
          unawaited(recount().onError((_, _) {}));
          unawaited(_lightUp().onError((_, _) {}));
          unawaited(_silence().onError((_, _) {}));
        }
        steps.tell();
      }
    }
    if (_again) {
      _again = false;
      unawaited(syncNow());
    }
  }

  void _listen(Relay relay) {
    if (_news != null) return;
    final since = DateTime.now();
    void dropped() {
      _news = null;
      // Some networks never let it be: then it's tried less and less.
      _drops = DateTime.now().difference(since) > const Duration(minutes: 5) ? 0 : min(_drops + 1, 6);
      if (!_away) _syncSoon(Duration(seconds: 15 << _drops));
    }

    _news = relay.news().listen(_heard, onError: (_) => dropped(), onDone: dropped, cancelOnError: true);
  }

  /// Letter [n] was left: this device's own, most of the time.
  void _heard(int n) {
    _came?.cancel();
    _came = Timer(const Duration(milliseconds: 300), () {
      if (_busy) return _heard(n);
      if (_closed || _vault == null || n > 0 && n <= ((vault.local('sync') as Map?)?['upTo'] as int? ?? 0)) return;
      syncNow();
    });
  }

  // Settings

  // Is everything safe? (`safe.dart`)

  Secret get secret => _secret!;
  List<int> get secretBytes => _secret!.bytes;

  /// When this device was last in step.
  DateTime? get lastSync => switch (vault.local('synced')) { final int at => DateTime.fromMillisecondsSinceEpoch(at), _ => null };

  /// When each other device last said so, or last wrote something.
  Map<String, DateTime> heard() {
    if (_heardAt != '${records.seen}') {
      _wrote.clear();
      for (final c in records.since(const {})) {
        if (!c.device.contains('.') && c.at > (_wrote[c.device] ?? 0)) _wrote[c.device] = c.at;
      }
      _heardAt = '${records.seen}';
    }
    final said = (vault.local('heard') as Map?)?.cast<String, int>() ?? const <String, int>{};
    return {for (final d in {..._wrote.keys, ...said.keys}) d: DateTime.fromMillisecondsSinceEpoch(max(_wrote[d] ?? 0, said[d] ?? 0))};
  }

  String _heardAt = '';
  final _wrote = <String, int>{};

  /// A device or a JW Library that isn't used any more: nothing is asked about it.
  Future<void> leaveOut(String id, {bool library = false}) => library ? choose('libraries left', [...?(choice<Object?>('libraries left', null) as List?), id]) : save([(kind: 'setting', id: 'from:$id', fields: {'retired': DateTime.now().millisecondsSinceEpoch})]);

  String get deviceName => nameOf(vault.device);
  String nameOf(String writer) => '${records['setting/from:$writer']?['name'] ?? 'another device'}';
  Future<void> rename(String name) => save([(kind: 'setting', id: 'from:${vault.device}', fields: {'name': name})]);
  String? get primary => records['setting/primary']?['device'] as String?;
  Future<void> becomePrimary() => save([(kind: 'setting', id: 'primary', fields: {'device': vault.device})]);

  /// Choices for this device alone.
  T choice<T>(String name, T usual) => _vault != null && vault.local('choice $name') is T ? vault.local('choice $name') as T : usual;
  /// What no page shows, such as how far a clock is: nothing is drawn for it.
  Future<void> chooseQuietly(String name, Object value) => vault.write(const [], local: {'choice $name': value});
  Future<void> choose(String name, Object value) async {
    await _keep({'choice $name': value});
    _tellWords();
  }

  /// The size of the letters you read and write, as it was chosen. [letters]
  /// takes out the app's own size, so the two don't touch each other.
  double get textSize => choice('letters', 19.0);
  double get appSize => choice('app size', 1.0);
  double get letters => textSize / appSize;
  String get palette => choice('palette', 'Lilac');
  String get tint => choice('tint', 'Purple');
  double get spacing => choice('spacing', 1.5);
  String get face => choice('face', serif);

  /// Notes and studies can have letters of their own.
  String get noteFace => switch (choice('note face', '')) { '' => face, final f => f };
  double get noteLetters => letters * choice('note size', 1.0);

  /// How large the floating boxes are, and the words in them.
  double get boxScale => choice('box scale', 1.0).clamp(.75, 2.0);
  final podium = Podium();
  double get boxLetters => max(letters * .95 * boxScale, (podium.letters ?? 0) * .9);
  bool get notesBeside => choice('beside', true);

  /// Notes in a chapter or article, or only its text.
  bool get notesShown => choice('notes shown', true);

  /// A PDF as it looks, or only its words.
  bool get pdfAsPage => choice('pdf page', true);

  /// How wide the editor may get.
  double get sheet => const {'Full': double.infinity, 'Medium': 900.0, 'Narrow': 680.0}[choice('sheet', 'Full')] ?? double.infinity;
  /// Cited scriptures as bubbles under the line, instead of links in it.
  /// The same on every device, unlike the choices above.
  bool get bubbles => records['setting/bubbles']?['on'] as bool? ?? choice('bubbles', true);
  /// Whether the references under notes are open, as they were last left by
  /// hand. Null until then: a long list starts closed.
  bool? get citesOpen => switch (choice('cites open', 0)) { 1 => true, -1 => false, _ => null };
  Future<void> openCites(bool on) => choose('cites open', on ? 1 : -1);
  Future<void> setBubbles(bool on) => save([(kind: 'setting', id: 'bubbles', fields: {'on': on})]);
  /// Everything a text refers to, in order: scriptures, and places in other
  /// publications.
  List<({int start, int end, Object to})> refs(String text) {
    // Nothing without a number refers to anything.
    if (!_digit.hasMatch(text)) return const [];
    if (_refs.length > 3000) _refs.clear();
    return _refs[text] ??= _refsIn(text);
  }

  static final _digit = RegExp(r'\d');
  final _refs = <String, List<({int start, int end, Object to})>>{};
  List<({int start, int end, Object to})> _refsIn(String text) {
    final verses = cites(text);
    return [
      for (final c in verses) (start: c.start, end: c.end, to: c),
      for (final p in pubsIn(text)) if (verses.every((c) => c.end <= p.start || c.start >= p.end)) (start: p.start, end: p.end, to: p),
    ]..sort((a, b) => a.start.compareTo(b.start));
  }

  bool _reading = false;

  /// What's written elsewhere about the verses of a chapter. The first time a
  /// long shelf of notes is read through for it, that's done beside the screen.
  Map<int, List<Object>> mentions(int book, int chapter) {
    final now = study, more = now.uncited;
    if (more.isNotEmpty && more.length <= 40) {
      more.forEach((o, t) => Study.learn(o, citesIn(t)));
      more.clear();
    } else if (more.isNotEmpty && !_reading) {
      _reading = true;
      final all = more.keys.toList();
      _citesOf(more.values.toList()).then((c) {
        for (final (i, o) in all.indexed) {
          Study.learn(o, c[i]);
        }
      }, onError: (_) {}).whenComplete(() {
        _reading = false;
        _study = null;
        notifyListeners();
      });
    }
    return now.mentions(book, chapter);
  }

  static Future<List<List<Cite>>> _citesOf(List<String> all) => Isolate.run(() => [for (final t in all) citesIn(t)]);

  List<Cite> cites(String text) => citesIn(text, last: bible == null ? null : (b, c) => bible!.chapter(b, c).keys.lastOrNull ?? 176);

  /// Where the formatting buttons are, if that was ever chosen.
  bool? get toolsBelow => _vault?.local('choice tools below') as bool?;
  int get room => choice('room', 300);
  Future<void> setRoom(int mb) async {
    await choose('room', mb);
    shelf.room = mb;
    await shelf.tidy(sure: true);
  }

  /// What was read last: chapters and articles, newest first.
  List<Read> get reading => [
        for (final r in (vault.local('reading') as List?) ?? const [])
          if (r case [final String key, final String title, ...final more]) Read(Place.parse(key), title, when: more.firstOrNull as int? ?? 0),
      ];
  void reads(Place at, String title) => _noted(() {
    if (reading.firstOrNull?.at.key == at.key) return null;
    final all = [[at.key, title, DateTime.now().millisecondsSinceEpoch], for (final r in reading) if (r.at.key != at.key) [r.at.key, r.title, r.when]];
    return {'reading': all.take(40).toList()};
  });

  /// One after another: two right after each other would start from the same
  /// list, and the first of them be forgotten.
  void _noted(Map<String, Object?>? Function() what) => unawaited(_noting = _noting.then((_) async {
        if (what() case final w?) await _keep(w);
      }).onError((_, _) {}));
  Future<void> _noting = Future.value();

  /// What was linked to last, newest first. Only on this device, as [reading].
  List<Read> get linked => [
        for (final r in (vault.local('linked') as List?) ?? const [])
          if (r case [final String key, final String title, final String name, final int at]) Read(Place.parse(key), title, when: at, name: name),
      ];
  void links(Place at, String title, String name) => _noted(() {
    final all = [[at.key, title, name, DateTime.now().millisecondsSinceEpoch], for (final r in linked) if (r.at.key != at.key || r.name != name) [r.at.key, r.title, r.name, r.when]];
    return {'linked': all.take(40).toList()};
  });

  /// How JW Library counts words, going by the highlights here themselves.
  ({Count count, int placed, int of}) get counting {
    final b = bible;
    if (b == null) return (count: Count.usual, placed: 0, of: 0);
    // It's the text that decides, so one highlight more changes nothing: with
    // many of them it's only looked at again once a tenth is new.
    final n = study.marks.length;
    if (_counted case final c? when identical(_countedOn, b) && (n < 60 ? identical(_countedIn, study) : (n - _countedOf).abs() * 10 < _countedOf)) return c;
    _countedOn = b;
    _countedIn = study;
    _countedOf = n;
    return _counted = Count.best([
      for (final m in study.marks) if (b.same(m.symbol, m.language)) (text: b.chapter(m.book, m.chapter)[m.verse] ?? '', start: m.start, end: m.end),
    ]);
  }

  ({Count count, int placed, int of})? _counted;
  Bible? _countedOn;
  Study? _countedIn;
  int _countedOf = 0;

  /// Dark after sunset, light after sunrise.
  bool get sunset => _vault != null && vault.local('theme') == 'sunset';
  Future<void> followSun() => _keep({'theme': 'sunset'});
  late final evening = Evening(this);
  late final awake = Awake(this);
  late final catching = Catching(this);
  ThemeMode get theme => _vault == null ? ThemeMode.system : sunset ? (evening.dark ? ThemeMode.dark : ThemeMode.light) : ThemeMode.values.asNameMap()[vault.local('theme')] ?? ThemeMode.system;
  Future<void> setTheme(ThemeMode m) => _keep({'theme': m.name});

  bool locked = false;
  bool get lock => vault.local('lock') == true;
  Future<void> setLock(bool on) async {
    await _keep({'lock': on});
    unawaited(native.private(on).onError((_, _) {}));
  }

  /// As many pictures a second as the screen can show.
  bool get fast => choice('fast', true);
  Future<void> setFast(bool on) async {
    await choose('fast', on);
    unawaited(native.fast(on).onError((_, _) {}));
  }

  /// Seconds away before it locks.
  int get lockAfter => choice('lock after', 60);
  void lockNow() {
    if (_vault == null) return;
    closeFolders();
    if (!lock || locked) return;
    locked = true;
    notifyListeners();
  }

  void unlocked() {
    locked = false;
    notifyListeners();
  }

  /// Says what went wrong, or null.
  Future<String?> fetchBible([String? code]) async {
    final which = code ?? bibleCode;
    // As many as are asked for, one after the other.
    if (!_fetches.containsKey(which)) _wantBible(which, true);
    return _fetches[which] ??= (_lastFetch = _lastFetch.then((_) => shelf.hands.take(() async => _closed ? null : await _fetchBible(which), first: true))).whenComplete(() {
      _fetches.remove(which);
    });
  }

  /// Asked for and not here yet, also after Ark was closed.
  late final _biblesWanted = {...?(vault.local('bibles wanted') as List?)?.cast<String>()};
  void _wantBible(String code, bool on) {
    if (_vault == null || !(on ? _biblesWanted.add(code) : _biblesWanted.remove(code))) return;
    _keep({'bibles wanted': [..._biblesWanted]}).ignore();
  }

  String _bibleLater() {
    _bibleAgain?.cancel();
    if (!_away && !_closed) _bibleAgain = Timer(Duration(minutes: 1 << min(5, _bibleMisses++)), _bringBibles);
    return 'No connection. The Bible comes once there is one.';
  }

  Timer? _bibleAgain;
  int _bibleMisses = 0;
  void _bringBibles() {
    _bibleAgain?.cancel();
    for (final code in _vault == null ? const <String>[] : [..._biblesWanted]) {
      keptBibles.contains(code) ? _wantBible(code, false) : fetchBible(code).ignore();
    }
  }

  final _fetches = <String, Future<String?>>{};
  Future<String?> _lastFetch = Future.value();

  /// Waits for its turn.
  bool bibleWaits(String code) => _fetches.containsKey(code) && _fetchingNow != code;
  bool bibleComes(String code) => _fetchingNow == code && fetching != null;
  String? _fetchingNow;
  Future<String?> _fetchBible(String which) async {
    if (_vault != null && !_biblesWanted.contains(which)) return null; // not after all
    _fetchingNow = which;
    fetching = 0;
    notifyListeners();
    try {
      final got = await Bible.fetch(folder!, (p) {
        if (p - fetching! < .01) return;
        fetching = p;
        notifyListeners();
      }, which);
      if (_vault != null && !_biblesWanted.contains(which)) {
        await Bible.drop(folder!, which);
        return null;
      }
      _bibleMisses = 0;
      if (which == bibleCode || which == boxCode) _bibles[which] = got;
      _refs.clear();
      unawaited(_learnBibles().onError((_, _) {}));
      keptBibles = await Bible.kept(folder!);
      _wantBible(which, false);
      return null;
    } on FormatException {
      _wantBible(which, false);
      return 'jw.org doesn\'t have the Bible in that language as text yet.';
    } on IOException catch (e) {
      if (e is FileSystemException) {
        _wantBible(which, false);
        return 'There\'s no room for it on this device.';
      }
      return _bibleLater();
    } on TimeoutException {
      return _bibleLater();
    } catch (_) {
      _wantBible(which, false);
      return 'The Bible couldn\'t be downloaded. Check the connection and try again.';
    } finally {
      fetching = _fetchingNow = null;
      if (!_closed) notifyListeners();
    }
  }

  Future<void> dropBible([String? code]) async {
    final which = code ?? bibleCode;
    _wantBible(which, false);
    await Bible.drop(folder!, which);
    _bibles.remove(which);
    keptBibles = await Bible.kept(folder!);
    if (which == boxCode) await choose('box bible', '');
    if (which == bibleCode && keptBibles.isNotEmpty) return readIn(keptBibles.contains(Bible.english) ? Bible.english : keptBibles.first).then((_) {});
    notifyListeners();
  }

  Future<void> close() async {
    if (_closed) return;
    if (_stuck.isNotEmpty) await saveStuck();
    _closed = true;
    _retry?.cancel();
    _soon?.cancel();
    _came?.cancel();
    _later?.cancel();
    _bibleAgain?.cancel();
    _delve?.dispose();
    clouds.close();
    updates.dispose();
    folderOfJw.dispose();
    await _hangUp();
    await _vault?.close();
    // Things that can be made again: nobody waits long for those.
    await Future.wait([copies.close(), words.close(), ?_shelf?.close()]).timeout(const Duration(seconds: 1), onTimeout: () => const []);
  }
}
