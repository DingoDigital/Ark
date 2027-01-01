import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/dart.dart';
import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:typed_data/typed_buffers.dart';

import '../vault/change.dart';
import '../vault/intake.dart';
import 'lists.dart';
import 'place.dart';

/// Everything that knows JW Library's file format is here (docs/FORMAT.md).
/// It works in memory: nothing readable is ever put on the disk.

/// The one database version Ark has been checked against. Others are refused,
/// never guessed at.
const knownSchema = 16;

class BackupError implements Exception {
  const BackupError(this.message);
  final String message;
  @override
  String toString() => message;
}

class Backup {
  Backup._(this.manifest, this._files, this.database);

  final Map<String, Object?> manifest;
  final Map<String, Uint8List> _files; // the rest of the zip, as it came
  final Uint8List database;

  Map<String, Object?> get _info => manifest['userDataBackup']! as Map<String, Object?>;
  String get deviceName => _info['deviceName'] as String? ?? 'JW Library';
  DateTime get made => DateTime.parse(manifest['creationDate']! as String);

  /// Opens and checks a `.jwlibrary` file.
  factory Backup.open(List<int> bytes) {
    final Map<String, Uint8List> files;
    try {
      files = {for (final f in ZipDecoder().decodeBytes(bytes, verify: true)) if (f.isFile) f.name: f.readBytes()!};
    } catch (_) {
      throw const BackupError('This isn\'t a JW Library backup, or it\'s damaged.');
    }
    final m = files.remove('manifest.json');
    if (m == null) throw const BackupError('This isn\'t a JW Library backup.');
    try {
      final manifest = jsonDecode(utf8.decode(m)) as Map<String, Object?>, info = manifest['userDataBackup']! as Map<String, Object?>;
      final schema = info['schemaVersion'];
      if (schema != knownSchema) throw BackupError('This backup is from a JW Library version Ark doesn\'t know yet (format $schema). Nothing was changed. Ark needs an update first.');
      final db = files.remove(info['databaseName']! as String);
      if (db == null) throw const BackupError('This backup has no notes database in it.');
      if (_hash(db) != (info['hash']! as String).toLowerCase()) throw const BackupError('This backup is damaged: its contents don\'t match its own seal.');
      return Backup._(manifest, files, db).._check();
    } on BackupError {
      rethrow;
    } catch (_) {
      throw const BackupError('This backup isn\'t laid out the way Ark expects. Nothing was changed.');
    }
  }

  static String _hash(List<int> bytes) => [for (final b in const DartSha256().hashSync(bytes).bytes) b.toRadixString(16).padLeft(2, '0')].join();

  void _check() => DateTime.parse(manifest['creationDate']! as String);

  /// What it holds, in the form the vault takes in.
  Holding read() => _with(database, (db) => _read(db)).$1;

  /// What a database alone holds.
  static Holding holdingOf(Uint8List database) => _with(database, _read).$1;

  /// A database as JW Library has it open, with what's still in its log
  /// worked in. [log] is the file ending in -wal; a half-written end of it
  /// doesn't count, just as SQLite itself would see it.
  static Uint8List settled(Uint8List database, Uint8List log) {
    if (database.length < 100 || String.fromCharCodes(database.take(15)) != 'SQLite format 3') throw const BackupError('JW Library\'s notes can\'t be opened from outside on this PC.');
    final disk = InMemoryFileSystem(name: 'ark-${_disks++}');
    disk.fileData['/user.db'] = Uint8Buffer()..addAll(database);
    if (log.isNotEmpty) disk.fileData['/user.db-wal'] = Uint8Buffer()..addAll(log);
    sqlite3.registerVirtualFileSystem(disk);
    try {
      final db = sqlite3.open('/user.db', vfs: disk.name);
      try {
        // Alone with it, SQLite needs no shared memory for the log.
        db.execute('pragma locking_mode = exclusive; pragma temp_store = memory');
        final schema = db.userVersion;
        if (schema != knownSchema) throw BackupError('This JW Library is a version Ark doesn\'t know yet (format $schema). Nothing was changed. Ark needs an update first.');
        if (db.select('pragma integrity_check').first.values.first != 'ok') throw const BackupError('JW Library\'s notes didn\'t pass the check. Nothing was changed.');
        db.execute('pragma journal_mode = delete');
      } finally {
        db.close();
      }
      final out = Uint8List.fromList(disk.fileData['/user.db']!);
      out[18] = database[18];
      out[19] = database[19];
      return out;
    } finally {
      sqlite3.unregisterVirtualFileSystem(disk);
    }
  }

  /// This backup with a newer [db] of the same JW Library in it: as if one had
  /// been made now. Null if that one has a picture this one doesn't.
  Uint8List? fresher(Uint8List db, DateTime now) {
    final wants = _with(db, (d) => [for (final r in d.select('select FilePath from IndependentMedia')) r['FilePath'] as String]).$1;
    if (!wants.every(_files.containsKey)) return null;
    final info = {..._info, 'hash': _hash(db), 'lastModifiedDate': _lastModified(db) ?? _info['lastModifiedDate']}, zip = Archive();
    void add(String name, List<int> b) => zip.addFile(ArchiveFile.bytes(name, b));
    add('manifest.json', utf8.encode(jsonEncode({...manifest, 'creationDate': _zoned(now), 'userDataBackup': info})));
    add(info['databaseName']! as String, db);
    _files.forEach(add);
    final out = ZipEncoder().encodeBytes(zip);
    return canonical(Backup.open(out).read()) == canonical(holdingOf(db)) ? out : null;
  }

  static (T, Uint8List) _with<T>(Uint8List database, T Function(CommonDatabase db) work) {
    final disk = InMemoryFileSystem(name: 'ark-${_disks++}');
    // The header says "write-ahead log", which needs a real disk. The backup
    // is complete without one, so it's opened as a plain file and set back.
    final bytes = Uint8List.fromList(database), mode = (bytes[18], bytes[19]);
    bytes[18] = bytes[19] = 1;
    disk.fileData['/user.db'] = Uint8Buffer()..addAll(bytes);
    sqlite3.registerVirtualFileSystem(disk);
    try {
      final db = sqlite3.open('/user.db', vfs: disk.name);
      final T result;
      try {
        db.execute('pragma journal_mode = memory; pragma temp_store = memory');
        result = work(db);
      } finally {
        db.close();
      }
      final out = Uint8List.fromList(disk.fileData['/user.db']!);
      out[18] = mode.$1;
      out[19] = mode.$2;
      return (result, out);
    } finally {
      sqlite3.unregisterVirtualFileSystem(disk);
    }
  }

  static int _disks = 0;

  static Place _place(Row l) => Place(
        symbol: l['KeySymbol'] as String?,
        issue: l['IssueTagNumber'] as int? ?? 0,
        language: l['MepsLanguage'] as int?,
        book: l['BookNumber'] as int?,
        chapter: l['ChapterNumber'] as int?,
        document: l['DocumentId'] as int?,
        track: l['Track'] as int?,
        type: l['Type'] as int,
      );

  static Holding _read(CommonDatabase db) {
    final out = <String, Map<String, Object?>>{}, places = <int, String>{};
    void put(String key, Map<String, Object?> v) => out[key] = {for (final e in v.entries) if (e.value != null) e.key: e.value};

    for (final l in db.select('select * from Location')) {
      final key = places[l['LocationId'] as int] = _place(l).key;
      if (l['Title'] case final String t when t.isNotEmpty) put('place/$key', {'title': t});
    }
    final ranges = <int, List<List<Object?>>>{};
    for (final r in db.select('select * from BlockRange order by BlockType, Identifier, StartToken, EndToken')) {
      (ranges[r['UserMarkId'] as int] ??= []).add([r['BlockType'], r['Identifier'], r['StartToken'], r['EndToken']]);
    }
    final marks = <int, String>{};
    for (final m in db.select('select * from UserMark')) {
      final id = m['UserMarkId'] as int, guid = marks[id] = m['UserMarkGuid'] as String;
      put('mark/$guid', {'colour': m['ColorIndex'], 'place': places[m['LocationId']], 'style': m['StyleIndex'], 'version': m['Version'], 'words': ranges[id] ?? const <Object?>[]});
    }
    final notes = <int, String>{};
    for (final n in db.select('select * from Note')) {
      final guid = notes[n['NoteId'] as int] = n['Guid'] as String;
      put('note/$guid', {
        'title': n['Title'] ?? '', 'text': n['Content'] ?? '', 'created': n['Created'], 'modified': n['LastModified'], //
        'mark': marks[n['UserMarkId']], 'place': places[n['LocationId']],
        if (n['BlockType'] != 0) 'block': [n['BlockType'], n['BlockIdentifier']],
      });
    }
    final tags = {for (final t in db.select('select * from Tag where Type = 1')) t['TagId'] as int: t['Name'] as String};
    for (final name in tags.values) {
      put('tag/$name', {'on': true});
    }
    for (final m in db.select('select TagId, NoteId from TagMap where NoteId is not null')) {
      if (tags[m['TagId']] case final String name) put('tagged/${notes[m['NoteId']]}|$name', {'on': true});
    }
    for (final b in db.select('select * from Bookmark')) {
      put('bookmark/${places[b['PublicationLocationId']]} ${b['Slot']}', {'place': places[b['LocationId']], 'title': b['Title'], 'snippet': b['Snippet'], if (b['BlockType'] != 0) 'block': [b['BlockType'], b['BlockIdentifier']]});
    }
    // An empty box is no answer.
    for (final f in db.select('select * from InputField')) {
      if (f['Value'] case final String t when t.trim().isNotEmpty) put(answerKey(places[f['LocationId']]!, f['TextTag'] as String), {'place': places[f['LocationId']], 'text': t});
    }
    readLists(db, places, out);
    return out;
  }

  /// The pictures and files the database speaks of, by their hash.
  Map<String, ({String name, String path, String type, Uint8List bytes})> media() => _with(database, (db) => {
        for (final m in db.select('select * from IndependentMedia'))
          if (_files[m['FilePath']] case final Uint8List b) '${m['Hash']}': (name: '${m['OriginalFilename']}', path: '${m['FilePath']}', type: '${m['MimeType']}', bytes: Uint8List.fromList(b)),
      }).$1;

  /// The media that playlists from other devices need and this one lacks.
  Set<String> lacks(Records records) => _with(database, (db) => mediaMissing(db, records)).$1;

  /// This backup with everything in [records] worked into it, as a new file
  /// for the same device. Its own favourites stay exactly as they are.
  /// [media]: what's here of the files that [lacks] named.
  ///
  /// Checked by opening it again; throws rather than hand over anything doubtful.
  (Uint8List, Holding) merged(Records records, DateTime now, [Map<String, Uint8List> media = const {}]) {
    if (records.conflicts.isNotEmpty) throw const BackupError('Some changes still need your answer first.');
    final had = read();
    final (more, db) = _with(database, (db) => _merge(db, records, now, media));

    final stamp = _lastModified(db);
    final day = now.toLocal().toIso8601String().substring(0, 10);
    final info = {..._info, 'hash': _hash(db), 'lastModifiedDate': stamp ?? _info['lastModifiedDate']};
    final m = {...manifest, 'name': 'UserdataBackup_${day}_Ark.jwlibrary', 'creationDate': _zoned(now), 'userDataBackup': info};
    final zip = Archive();
    void add(String name, List<int> b) => zip.addFile(ArchiveFile.bytes(name, b));
    add('manifest.json', utf8.encode(jsonEncode(m)));
    add(info['databaseName']! as String, db);
    _files.forEach(add);
    more.forEach(add);
    final out = ZipEncoder().encodeBytes(zip);

    final again = Backup.open(out), holds = again.read();
    _prove(had, holds, records);
    final all = {..._with(database, (db) => {for (final m in db.select('select Hash from IndependentMedia')) '${m['Hash']}'}).$1, ...media.keys};
    if (listsWrong(had, holds, records, all) case final String what) throw BackupError('The new file isn\'t right ($what), so it was not handed over. Nothing was changed.');
    if (again._files.length != _files.length + more.length || more.entries.any((e) => again._files[e.key]?.length != e.value.length)) throw const BackupError('The new file lost a picture. It was not handed over.');
    return (out, holds);
  }

  /// What was typed in one box: a page of a publication, and the box on it.
  static String answerKey(String place, String box) => 'answer/$place $box';

  static String? _lastModified(Uint8List db) => _with(db, (d) => d.select('select LastModified from LastModified').firstOrNull?['LastModified'] as String?).$1;

  static String _zoned(DateTime t) {
    final l = t.toLocal(), o = l.timeZoneOffset, m = o.inMinutes.abs();
    String two(int n) => '$n'.padLeft(2, '0');
    return '${l.toIso8601String().split('.').first}${o.isNegative ? '-' : '+'}${two(m ~/ 60)}:${two(m % 60)}';
  }

  /// The way JW Library writes times.
  static String stamp(DateTime t) => '${t.toUtc().toIso8601String().split('.').first}Z';

  static Map<String, Uint8List> _merge(CommonDatabase db, Records records, DateTime now, Map<String, Uint8List> media) {
    db.execute('pragma foreign_keys = off; begin');
    final places = <String, int>{for (final l in db.select('select * from Location')) _place(l).key: l['LocationId'] as int};
    int place(String key) => places[key] ??= () {
          final p = Place.parse(key);
          db.execute('insert into Location (BookNumber, ChapterNumber, DocumentId, Track, IssueTagNumber, KeySymbol, MepsLanguage, Type, Title) values (?,?,?,?,?,?,?,?,?)',
              [p.book, p.chapter, p.document, p.track, p.issue, p.symbol, p.language, p.type, records['place/$key']?['title']]);
          return db.lastInsertRowId;
        }();

    // Highlights, before the notes that hang on them.
    final marks = <String, int>{for (final m in db.select('select UserMarkId, UserMarkGuid from UserMark')) m['UserMarkGuid'] as String: m['UserMarkId'] as int};
    final there = _read(db);
    for (final r in records.all.where((r) => r.kind == 'mark' && !_apart(records, r))) {
      final id = marks[r.id];
      if (r.gone) {
        if (id == null) continue;
        db
          ..execute('update Note set UserMarkId = null where UserMarkId = ?', [id])
          ..execute('delete from BlockRange where UserMarkId = ?', [id])
          ..execute('delete from UserMark where UserMarkId = ?', [id]);
        marks.remove(r.id);
      } else if (id == null) {
        db.execute('insert into UserMark (ColorIndex, LocationId, StyleIndex, UserMarkGuid, Version) values (?,?,?,?,?)', [r['colour'], place(r['place']! as String), r['style'] ?? 0, r.id, r['version'] ?? 1]);
        marks[r.id] = db.lastInsertRowId;
        _ranges(db, marks[r.id]!, r);
      } else {
        // Its place never moves. A colour chosen in Ark goes in, and other
        // words only where a new highlight in Ark took some of them.
        if (r.cutInArk && canonical(there['mark/${r.id}']!['words']) != canonical(r['words'])) {
          db.execute('delete from BlockRange where UserMarkId = ?', [id]);
          _ranges(db, id, r);
        }
        if (there['mark/${r.id}']!['colour'] != r['colour']) db.execute('update UserMark set ColorIndex = ? where UserMarkId = ?', [r['colour'], id]);
      }
    }

    // A coloured note without highlighted words hangs on a highlight that
    // covers none: that's the only place JW Library has for its colour.
    int? tinted(Record r) {
      final t = _tint(r, records);
      if (t == null) return null;
      final id = marks[t.$1];
      if (id != null) {
        db.execute('update UserMark set ColorIndex = ? where UserMarkId = ?', [t.$2, id]);
        return id;
      }
      db.execute('insert into UserMark (ColorIndex, LocationId, StyleIndex, UserMarkGuid, Version) values (?,?,0,?,1)', [t.$2, place(r['place']! as String), t.$1]);
      return marks[t.$1] = db.lastInsertRowId;
    }

    final notes = <String, int>{for (final n in db.select('select NoteId, Guid from Note')) n['Guid'] as String: n['NoteId'] as int};
    for (final r in records.all.where((r) => r.kind == 'note' && !_apart(records, r))) {
      final id = notes[r.id];
      if (r.gone) {
        if (id == null) continue;
        db
          ..execute('delete from TagMap where NoteId = ?', [id])
          ..execute('delete from Note where NoteId = ?', [id]);
        notes.remove(r.id);
        continue;
      }
      final modified = r['modified'] ?? stamp(now);
      if (id == null) {
        final block = _block(r), at = r['place'] as String?;
        db.execute('insert into Note (Guid, UserMarkId, LocationId, Title, Content, LastModified, Created, BlockType, BlockIdentifier) values (?,?,?,?,?,?,?,?,?)',
            [r.id, marks[r['mark']] ?? tinted(r), at == null ? null : place(at), r['title'] ?? '', r['text'] ?? '', modified, r['created'] ?? modified, block?[0] ?? 0, block?[1]]);
        notes[r.id] = db.lastInsertRowId;
      } else {
        final was = there['note/${r.id}']!;
        if (was['title'] != (r['title'] ?? '') || was['text'] != (r['text'] ?? '')) {
          db.execute('update Note set Title = ?, Content = ?, LastModified = ? where NoteId = ?', [r['title'] ?? '', r['text'] ?? '', modified, id]);
        }
        // Only a note that was given another place in Ark goes there.
        // Its highlight stays where it was, and it hangs on the one it was given there, if any.
        final on = records['mark/${r['mark']}']?.gone ?? true ? null : r['mark'];
        if (r.placedInArk && (was['place'] != r['place'] || canonical(was['block']) != canonical(_block(r)) || on != was['mark'] && _tint(r, records) == null)) {
          final block = _block(r), at = r['place'] as String?;
          db.execute('update Note set LocationId = ?, UserMarkId = ?, BlockType = ?, BlockIdentifier = ?, LastModified = ? where NoteId = ?', [at == null ? null : place(at), marks[on], block?[0] ?? 0, block?[1], modified, id]);
        }
        // Here it lost its highlight, or has another: Ark's is the one.
        if (!r.placedInArk && was['place'] == r['place'] && canonical(was['block']) == canonical(_block(r)) && r.names.contains('mark') && on != was['mark'] && _tint(r, records) == null) db.execute('update Note set UserMarkId = ? where NoteId = ?', [marks[on], id]);
        // One that an earlier file left without a verse gets it now.
        if (_onFirst(r) && was['block'] == null && was['place'] == r['place']) db.execute('update Note set BlockType = 2, BlockIdentifier = 1 where NoteId = ?', [id]);
        if (_tint(r, records) != null) db.execute('update Note set UserMarkId = ?, LastModified = ? where NoteId = ?', [tinted(r), modified, id]);
      }
    }

    final tags = <String, int>{for (final t in db.select('select TagId, Name from Tag where Type = 1')) t['Name'] as String: t['TagId'] as int};
    int tag(String name) => tags[name] ??= () {
          db.execute('insert into Tag (Type, Name) values (1, ?)', [name]);
          return db.lastInsertRowId;
        }();
    for (final r in records.of('tag')) {
      tag(r.id);
    }
    final gone = <String>{for (final r in records.all) if (r.kind == 'tag' && r.gone) r.id};
    for (final r in records.all.where((r) => r.kind == 'tagged' && !_apart(records, r))) {
      final i = r.id.indexOf('|'), note = notes[r.id.substring(0, i)], name = r.id.substring(i + 1);
      if (note == null) continue;
      final on = there.containsKey('tagged/${r.id}'), want = !r.gone && !gone.contains(name);
      if (want && !on) {
        final t = tag(name);
        db.execute('insert into TagMap (NoteId, TagId, Position) values (?1, ?2, (select coalesce(max(Position), -1) + 1 from TagMap where TagId = ?2))', [note, t]);
      } else if (!want && on) {
        db.execute('delete from TagMap where NoteId = ? and TagId = ?', [note, tags[name]]);
      }
    }
    for (final name in gone) {
      if (tags[name] case final int id) {
        db
          ..execute('delete from TagMap where TagId = ?', [id])
          ..execute('delete from Tag where TagId = ?', [id]);
      }
    }
    // A box has room for one answer, so one that Ark never took in is never
    // written over: _prove would refuse the file.
    for (final r in records.all.where((r) => r.kind == 'answer' && !_apart(records, r))) {
      final i = r.id.lastIndexOf(' '), box = r.id.substring(i + 1), was = there[r.key]?['text'];
      if (r.gone) {
        if (was != null) db.execute('delete from InputField where LocationId = ? and TextTag = ?', [place(r.id.substring(0, i)), box]);
      } else if (was != r['text']) {
        db.execute('insert or replace into InputField (LocationId, TextTag, Value) values (?,?,?)', [place(r.id.substring(0, i)), box, r['text']]);
      }
    }
    // Bookmarks are the device's own business, except where Luca chose one.
    for (final r in _chosen(records)) {
      final i = r.id.lastIndexOf(' '), slot = int.parse(r.id.substring(i + 1)), was = there[r.key];
      if (canonical(was) == canonical(_bookmark(r))) continue;
      final publication = place(r.id.substring(0, i));
      db.execute('delete from Bookmark where PublicationLocationId = ? and Slot = ?', [publication, slot]);
      if (_bookmark(r) case final b?) {
        final block = b['block'] as List?;
        db.execute('insert into Bookmark (LocationId, PublicationLocationId, Slot, Title, Snippet, BlockType, BlockIdentifier) values (?,?,?,?,?,?,?)', [place(b['place']! as String), publication, slot, b['title'] ?? '', b['snippet'], block?[0] ?? 0, block?[1]]);
      }
    }
    final more = writeLists(db, records, there, place, {for (final e in places.entries) e.value: e.key}, media);
    db.execute('update LastModified set LastModified = ?', [stamp(now)]);
    db.execute('commit');
    if (db.select('pragma foreign_key_check').isNotEmpty || db.select('pragma integrity_check').first.values.first != 'ok') {
      throw const BackupError('The new file didn\'t pass its check. It was not handed over.');
    }
    return more;
  }

  /// On a file of one's own, which JW Library doesn't have: it isn't told.
  static bool _apart(Records records, Record r) => switch (r.kind) {
        'tagged' => switch (records['note/${r.id.substring(0, r.id.indexOf('|'))}']) { final Record n => _apart(records, n), _ => false },
        _ => !r.gone && isOwnPlace(r['place']),
      };

  /// Half an emoji can't be kept in a database: it becomes a \uFFFD there.
  static Object? _whole(Object? v) => v is String ? utf8.decode(utf8.encode(v)) : v;

  static Iterable<Record> _chosen(Records records) => records.all.where((r) => r.kind == 'bookmark' && r['chosen'] == true && !isOwnPlace(r.id));

  /// A chosen bookmark as it should be in the file; null is none.
  static Map<String, Object?>? _bookmark(Record r) => r['gone'] == true || r['place'] == null ? null : {for (final f in const ['place', 'title', 'snippet', 'block']) if (r[f] != null) f: r[f]};

  /// The pictures in it, up to 60 MB together, or the one file at [only].
  Map<String, Uint8List> files({String? only}) {
    if (only != null) return {if (_files[only] case final b?) only: Uint8List.fromList(b)};
    var room = 60000000;
    return {
      for (final f in extras().files)
        if (f.type.startsWith('image') && f.size > 0 && (room -= f.size) > 0) f.path: Uint8List.fromList(_files[f.path]!),
    };
  }

  /// What JW Library has beyond what Ark takes in: only to look at. Read
  /// loosely, since nothing is ever written from it.
  Extras extras() => _with(database, (db) {
        final tables = {for (final t in db.select("select name from sqlite_master where type = 'table'")) t['name'] as String};
        List<Row> all(String table, [String rest = '']) => tables.contains(table) ? db.select('select * from "$table" $rest').toList() : const [];
        final places = {for (final l in all('Location')) l['LocationId'] as int: (_place(l), '${l['Title'] ?? ''}')};
        final media = {for (final m in all('IndependentMedia')) m['IndependentMediaId'] as int: m};
        final maps = all('TagMap', 'order by TagId, Position');
        return Extras(
          favourites: [for (final t in all('Tag', 'where Type = 0')) for (final m in maps) if (m['TagId'] == t['TagId'] && places[m['LocationId']] != null) places[m['LocationId']]!],
          files: [for (final m in media.values) (name: '${m['OriginalFilename']}', type: '${m['MimeType']}', size: _files['${m['FilePath']}']?.length ?? 0, path: '${m['FilePath']}')],
        );
      }).$1;

  /// A note Luca put on a whole chapter in Ark. JW Library shows a note in the
  /// Bible only with a verse, so in its file it's on the first one. What JW
  /// Library made itself stays as it is.
  static bool _onFirst(Record r) {
    if (r.kind != 'note' || r.gone || r['block'] != null || r['place'] == null || isOwnPlace(r['place'])) return false;
    final at = Place.parse(r['place']! as String);
    if (!at.isBible || at.chapter == null) return false;
    // A JW Library writes as `device.source`, Ark as its device alone.
    final first = r.writers.entries.reduce((a, b) => b.value < a.value ? b : a).key;
    return r['moved'] == true || !first.contains('.');
  }

  static List? _block(Record r) => _onFirst(r) ? const [2, 1] : r['block'] as List?;

  /// The highlight without words that a coloured note needs, and its colour.
  /// The same on every device. Null: it has a highlight, no colour or no place.
  static (String, int)? _tint(Record r, Records records) {
    final colour = r['tint'], at = r['place'], mark = r['mark'];
    if (colour is! int || colour < 1 || at == null || mark != null && !(records['mark/$mark']?.gone ?? true)) return null;
    final h = [for (final b in const DartSha256().hashSync(utf8.encode('tint|${r.id}|$at')).bytes.take(16)) b.toRadixString(16).padLeft(2, '0')].join();
    return ('${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}', colour);
  }

  static void _ranges(CommonDatabase db, int mark, Record r) {
    for (final w in r['words']! as List) {
      final [type, ident, start, end] = w as List;
      db.execute('insert into BlockRange (BlockType, Identifier, StartToken, EndToken, UserMarkId) values (?,?,?,?,?)', [type, ident, start, end, mark]);
    }
  }

  /// Everything Ark holds is in the new file, and everything the device had is
  /// either still there, untouched, or was deleted on purpose.
  static void _prove(Holding had, Holding holds, Records records) {
    Never doubt(String what) => throw BackupError('The new file isn\'t right ($what), so it was not handed over. Nothing was changed.');
    const checked = {'title', 'text', 'mark', 'place', 'block', 'colour', 'words'};
    // Those that only hold a note's colour are checked with their note.
    final tints = {for (final r in records.of('note')) if (!_apart(records, r)) ?_tint(r, records)?.$1};
    for (final r in records.all) {
      if (r.kind == 'mark' && tints.contains(r.id)) continue;
      if (r.rule == Rule.primary || !const {'note', 'mark', 'tag', 'tagged', 'answer'}.contains(r.kind) || _apart(records, r)) continue;
      final now = holds[r.key];
      if (r.kind == 'tagged') {
        final i = r.id.indexOf('|'), note = records['note/${r.id.substring(0, i)}'], tag = records['tag/${r.id.substring(i + 1)}'];
        final want = !r.gone && note != null && !note.gone && !(tag?.gone ?? false);
        if (want != (now != null)) doubt('a tag');
        continue;
      }
      if (r.gone != (now == null)) doubt('a missing ${r.kind}');
      if (now == null) continue;
      final tint = r.kind == 'note' ? _tint(r, records) : null;
      if (tint != null && (now['mark'] != tint.$1 || holds['mark/${tint.$1}']?['colour'] != tint.$2 || canonical(holds['mark/${tint.$1}']!['words']) != '[]')) doubt('a note\'s colour');
      if (tint == null && r.placedInArk && now['mark'] != null && now['mark'] != r['mark']) doubt('a note on a highlight it left');
      if (_onFirst(r) && canonical(now['block']) != '[2,1]') doubt('a note on a chapter');
      for (final f in r.names.where(checked.contains)) {
        if (f == 'block' && _onFirst(r)) continue; // proven above
        // Another JW Library has it elsewhere, and who moved it hasn't been
        // heard of yet: here it stays where it was (proven below).
        if (r.kind == 'note' && (f == 'place' || f == 'block') && !r.placedInArk && had.containsKey(r.key)) continue;
        if (f == 'mark' && tint != null) continue; // proven above
        // And with its place its highlight stays.
        if (f == 'mark' && !r.placedInArk && had[r.key] != null && now['mark'] == had[r.key]!['mark'] && (now['place'] != r['place'] || canonical(now['block']) != canonical(_block(r)))) continue;
        if (f == 'mark' && (records['mark/${r[f]}']?.gone ?? true)) continue;
        if (canonical(_whole(r[f] ?? '')) != canonical(now[f] ?? '')) doubt('a changed ${r.kind}');
      }
    }
    for (final r in _chosen(records)) {
      if (canonical(holds[r.key]) != canonical(_bookmark(r))) doubt('a bookmark');
    }
    // Every answer the device had is still there, or Ark knows it and can
    // bring it back.
    final known = {for (final c in records.since(const {})) if (c.kind == 'answer') '${c.id} ${c.fields['text']}'};
    for (final e in had.entries) {
      final r = records[e.key], now = holds[e.key];
      if (e.key.startsWith('answer/') && canonical(now) != canonical(e.value) && !known.contains('${e.key.substring(7)} ${e.value['text']}')) doubt('an answer Ark doesn\'t know');
      if (now == null) {
        if (r != null && r.kind == 'bookmark' && r['chosen'] == true) continue; // proven above
        if (r != null && r.gone) continue;
        if (e.key.startsWith('tagged/')) continue; // proven above
        doubt('something of the device\'s own is missing');
      }
      if (e.key.startsWith('mark/') || e.key.startsWith('note/')) {
        for (final f in const ['place', 'block', 'words', 'created']) {
          if (f == 'words' && (r?.cutInArk ?? false)) continue; // proven above, on purpose
          if (e.key.startsWith('note/') && (f == 'place' || f == 'block') && (r?.placedInArk ?? false)) continue; // proven above, on purpose
          if (f == 'block' && e.value[f] == null && r != null && _onFirst(r)) continue; // proven above, on purpose
          if (canonical(e.value[f]) != canonical(now[f])) doubt('something moved');
        }
      } else if (e.key.startsWith('bookmark/') && r?['chosen'] != true && canonical(e.value) != canonical(now)) {
        doubt('a bookmark');
      }
    }
  }
}

/// Things only JW Library makes: its favourites and files.
class Extras {
  const Extras({this.favourites = const [], this.files = const []});
  final List<(Place, String)> favourites;
  final List<({String name, String type, int size, String path})> files;
}

class PlaylistItem {
  const PlaylistItem(this.name, this.cover, this.at, this.type, this.length, {this.trouble, this.file, this.fileName = ''});
  final String name, type;
  /// Where its little picture is kept: only opened once it's looked at.
  final String? cover;
  final Place? at;
  final Duration? length;

  /// Why it can't go to every device yet.
  final String? trouble;

  /// The file of his own that it shows or plays, and what that's called.
  final String? file;
  final String fileName;

  bool get isPicture => file != null && type.startsWith('image');
  bool get isVideo => type.startsWith('video') || file == null && at?.type == 3;
  bool get isAudio => type.startsWith('audio') || file == null && at?.type == 2;

  /// Where jw.org plays it. A file of his own isn't there.
  Uri? get link {
    final p = at;
    if (file != null || p == null || !isVideo && !isAudio) return null;
    final issue = p.issue == 0 ? '' : '_${p.issue % 100 == 0 ? p.issue ~/ 100 : p.issue}', n = p.track ?? 1;
    final name = p.document != null && p.document != 0 ? 'docid-${p.document}' : p.symbol == null ? null : 'pub-${p.symbol}$issue';
    return name == null ? null : Uri.https('www.jw.org', '/finder', {'srcid': 'share', 'wtlocale': 'E', 'lank': '${name}_${n}_${isVideo ? 'VIDEO' : 'AUDIO'}'});
  }
}
