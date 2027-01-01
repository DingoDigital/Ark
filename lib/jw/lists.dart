import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/dart.dart';
import 'package:sqlite3/common.dart';

import '../vault/change.dart';
import '../vault/intake.dart';

/// JW Library's playlists. An item has no name of its own that's the same
/// everywhere, so it goes by what it is: its label, what it plays and how it's
/// cut. Additions on two devices are both kept, a removal goes everywhere, and
/// nothing has to be asked. Columns are carried as they come, whatever they
/// are called.
///
/// Records: `list/<name>` with the order, `listed/<name>|<print>` for an item,
/// and `media/<hash>` for a picture or file, whose pieces lie in the vault.

/// A file larger than this stays on the device that has it, and so does what
/// comes after [mostMedia] altogether: the mailbox has only so much room.
const largestMedia = 40000000, mostMedia = 200000000, mediaPiece = 700000;

List<Map<String, Object?>> _all(CommonDatabase db, String table, [String rest = '', List<Object?> values = const []]) =>
    db.select("select 1 from sqlite_master where type = 'table' and name = ?", [table]).isEmpty ? const [] : [for (final r in db.select('select * from "$table" $rest', values)) {...r}];

Map<String, Object?> _but(Map<String, Object?> row, Set<String> ids) => {for (final e in row.entries) if (e.value != null && !ids.contains(e.key)) e.key: e.value};

String _print(Object? v) => [for (final b in const DartSha256().hashSync(utf8.encode(canonical(v))).bytes.take(10)) b.toRadixString(16).padLeft(2, '0')].join();

/// Every playlist in [db], added to [out]. Returns which row each item is.
Map<String, int> readLists(CommonDatabase db, Map<int, String> places, Holding out) {
  final rows = <String, int>{}, media = _all(db, 'IndependentMedia'), hash = {for (final m in media) m['IndependentMediaId']: m['Hash']}, byPath = {for (final m in media) m['FilePath']: m['Hash']};
  Map<Object?, List<Map<String, Object?>>> of(String table, String by) {
    final all = <Object?, List<Map<String, Object?>>>{};
    for (final r in _all(db, table)) {
      (all[r[by]] ??= []).add(r);
    }
    return all;
  }

  final files = of('PlaylistItemIndependentMediaMap', 'PlaylistItemId'), at = of('PlaylistItemLocationMap', 'PlaylistItemId'), marks = of('PlaylistItemMarker', 'PlaylistItemId');
  final verses = of('PlaylistItemMarkerBibleVerseMap', 'PlaylistItemMarkerId'), paragraphs = of('PlaylistItemMarkerParagraphMap', 'PlaylistItemMarkerId');
  List<Object?> sorted(Iterable<Map<String, Object?>> all) => all.toList()..sort((a, b) => canonical(a).compareTo(canonical(b)));
  final items = {
    for (final i in _all(db, 'PlaylistItem'))
      i['PlaylistItemId']: {
        'item': _but(i, const {'PlaylistItemId', 'ThumbnailFilePath'}),
        if (byPath[i['ThumbnailFilePath']] case final String h) 'picture': h,
        'files': sorted([for (final f in files[i['PlaylistItemId']] ?? const <Map<String, Object?>>[]) {..._but(f, const {'PlaylistItemId', 'IndependentMediaId'}), 'hash': hash[f['IndependentMediaId']]}]),
        'at': sorted([for (final l in at[i['PlaylistItemId']] ?? const <Map<String, Object?>>[]) {..._but(l, const {'PlaylistItemId', 'LocationId'}), 'place': places[l['LocationId']]}]),
        'marks': sorted([
          for (final m in marks[i['PlaylistItemId']] ?? const <Map<String, Object?>>[])
            {
              ..._but(m, const {'PlaylistItemMarkerId', 'PlaylistItemId'}),
              'verses': sorted([for (final v in verses[m['PlaylistItemMarkerId']] ?? const <Map<String, Object?>>[]) _but(v, const {'PlaylistItemMarkerId'})]),
              'paragraphs': sorted([for (final p in paragraphs[m['PlaylistItemMarkerId']] ?? const <Map<String, Object?>>[]) _but(p, const {'PlaylistItemMarkerId'})]),
            },
        ]),
      },
  };
  for (final t in _all(db, 'Tag', 'where Type = 2')) {
    final name = t['Name']! as String, order = <String>[];
    for (final m in _all(db, 'TagMap', 'where TagId = ? and PlaylistItemId is not null order by Position', [t['TagId']])) {
      final i = items[m['PlaylistItemId']];
      if (i == null) continue;
      final own = i['item']! as Map<String, Object?>;
      final print = _print([
        for (final f in const ['Label', 'StartTrimOffsetTicks', 'EndTrimOffsetTicks', 'EndAction']) own[f] ?? 0,
        [for (final f in i['files']! as List) (f as Map)['hash']],
        [for (final l in i['at']! as List) [(l as Map)['place'], l['MajorMultimediaType']]],
      ]);
      // The same thing twice in a list is two items.
      var id = print;
      for (var n = 2; order.contains(id); n++) {
        id = '$print-$n';
      }
      order.add(id);
      rows['$name|$id'] = m['PlaylistItemId']! as int;
      out['listed/$name|$id'] = i;
    }
    out['list/$name'] = {'on': true, 'order': order};
  }
  return rows;
}

String _list(Record item) => item.id.substring(0, item.id.lastIndexOf('|'));
String _item(Record item) => item.id.substring(item.id.lastIndexOf('|') + 1);

/// The playlists as all devices together leave them: each with its items in
/// order. One that was deleted while another device added to it stays, with
/// what was added.
Map<String, List<Record>> listsOf(Records records) {
  final items = <String, Map<String, Record>>{}, out = <String, List<Record>>{};
  for (final r in records.of('list')) {
    items[r.id] = {};
  }
  for (final r in records.of('listed')) {
    (items[_list(r)] ??= {})[_item(r)] = r;
  }
  for (final name in items.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()))) {
    final left = items[name]!, order = (records['list/$name']?['order'] as List?) ?? const [];
    out[name] = [
      for (final id in order) ?left.remove(id),
      ...left.values.toList()..sort((a, b) {
        final x = a.writers.values.reduce((p, q) => p < q ? p : q), y = b.writers.values.reduce((p, q) => p < q ? p : q);
        return x != y ? x.compareTo(y) : a.id.compareTo(b.id);
      }),
    ];
  }
  return out;
}

/// The pictures and files an item can't do without.
Set<String> mediaOf(Map<String, Object?> item) => {
      if (item['picture'] case final String h) h,
      for (final f in (item['files'] as List?) ?? const []) if ((f as Map)['hash'] case final String h) h,
    };

/// The media that [records]' playlists need and the backup with [db] lacks.
Set<String> mediaMissing(CommonDatabase db, Records records) {
  final has = {for (final m in _all(db, 'IndependentMedia')) m['Hash']};
  return {for (final all in listsOf(records).values) for (final i in all) ...mediaOf(i.values)}.difference(has);
}

/// What each playlist will hold in a file for a device that [had] this: the
/// items it has, and those whose files are here. One still waiting for its file
/// is left out, and comes with a later one.
Map<String, List<String>> wanted(Holding had, Records records, Set<String> media) {
  final all = listsOf(records), out = <String, List<String>>{};
  for (final e in all.entries) {
    out[e.key] = [for (final i in e.value) if (had.containsKey(i.key) || mediaOf(i.values).every(media.contains)) _item(i)];
  }
  // What Ark never took in stays as it is.
  for (final k in had.keys) {
    if (!k.startsWith('listed/') || records[k] != null) continue;
    final id = k.substring(7), i = id.lastIndexOf('|');
    (out[id.substring(0, i)] ??= []).add(id.substring(i + 1));
  }
  for (final k in had.keys) {
    if (k.startsWith('list/') && records[k] == null) out[k.substring(5)] ??= [];
  }
  return out;
}

/// Works the playlists of [records] into [db]. [media] is what's here of the
/// files it may lack. Returns the files that must go along, by their path.
Map<String, Uint8List> writeLists(CommonDatabase db, Records records, Holding had, int Function(String key) place, Map<int, String> places, Map<String, Uint8List> media) {
  final files = <String, Uint8List>{}, rows = readLists(db, places, {});
  final ids = <String, int>{}, paths = <String, String>{}, taken = <String>{};
  for (final m in _all(db, 'IndependentMedia')) {
    ids[m['Hash']! as String] = m['IndependentMediaId']! as int;
    paths[m['Hash']! as String] = m['FilePath']! as String;
    taken.add('${m['FilePath']}'.toLowerCase());
  }
  final want = wanted(had, records, {...ids.keys, ...media.keys});

  int insert(String table, Map<String, Object?> row) {
    db.execute('insert into "$table" (${row.keys.map((k) => '"$k"').join(',')}) values (${List.filled(row.length, '?').join(',')})', row.values.toList());
    return db.lastInsertRowId;
  }

  int file(String hash) => ids[hash] ??= () {
        final r = records['media/$hash']!, was = '${r['path'] ?? ''}', dot = was.lastIndexOf('.');
        final path = was.isEmpty || taken.contains(was.toLowerCase()) || was.contains('/') || was.contains(r'\') ? 'ark-${_print(hash)}${dot < 0 ? '' : was.substring(dot)}' : was;
        taken.add(path.toLowerCase());
        paths[hash] = path;
        files[path] = media[hash]!;
        return insert('IndependentMedia', {'OriginalFilename': r['name'] ?? path, 'FilePath': path, 'MimeType': r['type'] ?? 'application/octet-stream', 'Hash': hash});
      }();

  Map<String, Object?> row(Object? m, Set<String> not) => {for (final e in (m! as Map).cast<String, Object?>().entries) if (!not.contains(e.key)) e.key: e.value};
  void marks(int item, List<Object?> all) {
    for (final m in all) {
      final mark = insert('PlaylistItemMarker', {'PlaylistItemId': item, ...row(m, const {'verses', 'paragraphs'})});
      for (final v in (m! as Map)['verses'] as List) {
        insert('PlaylistItemMarkerBibleVerseMap', {'PlaylistItemMarkerId': mark, ...row(v, const {})});
      }
      for (final p in (m as Map)['paragraphs'] as List) {
        insert('PlaylistItemMarkerParagraphMap', {'PlaylistItemMarkerId': mark, ...row(p, const {})});
      }
    }
  }

  void unmark(int item) {
    for (final m in _all(db, 'PlaylistItemMarker', 'where PlaylistItemId = ?', [item])) {
      for (final t in const ['PlaylistItemMarkerBibleVerseMap', 'PlaylistItemMarkerParagraphMap']) {
        if (_all(db, t).isNotEmpty) db.execute('delete from "$t" where PlaylistItemMarkerId = ?', [m['PlaylistItemMarkerId']]);
      }
      db.execute('delete from PlaylistItemMarker where PlaylistItemMarkerId = ?', [m['PlaylistItemMarkerId']]);
    }
  }

  int make(Record r) {
    final own = {...(r['item']! as Map).cast<String, Object?>()};
    // A number JW Library explains in a table of its own.
    final known = [for (final a in _all(db, 'PlaylistItemAccuracy')) a['PlaylistItemAccuracyId']];
    if (own.containsKey('Accuracy') && known.isNotEmpty && !known.contains(own['Accuracy'])) own['Accuracy'] = known.first;
    if (r['picture'] case final String h) {
      file(h);
      own['ThumbnailFilePath'] = paths[h];
    }
    final id = insert('PlaylistItem', own);
    for (final f in r['files']! as List) {
      insert('PlaylistItemIndependentMediaMap', {'PlaylistItemId': id, 'IndependentMediaId': file((f as Map)['hash'] as String), ...row(f, const {'hash'})});
    }
    for (final l in r['at']! as List) {
      insert('PlaylistItemLocationMap', {'PlaylistItemId': id, 'LocationId': place((l as Map)['place'] as String), ...row(l, const {'place'})});
    }
    marks(id, r['marks']! as List);
    return id;
  }

  final tags = {for (final t in _all(db, 'Tag', 'where Type = 2')) t['Name']! as String: t['TagId']! as int};
  final gone = <int>{};
  for (final name in {...tags.keys, ...want.keys}) {
    final now = want[name], was = (had['list/$name']?['order'] as List?) ?? const [];
    if (now != null && tags.containsKey(name) && canonical(now) == canonical(was)) continue;
    // Nothing of it could come along yet.
    if (now != null && now.isEmpty && !tags.containsKey(name) && listsOf(records)[name]!.isNotEmpty) continue;
    final tag = tags[name] ??= insert('Tag', {'Type': 2, 'Name': name});
    for (final id in was) {
      if (now != null && now.contains(id)) continue;
      final item = rows['$name|$id']!;
      db.execute('delete from TagMap where TagId = ? and PlaylistItemId = ?', [tag, item]);
      gone.add(item);
    }
    if (now == null) {
      db.execute('delete from Tag where TagId = ?', [tag]);
      continue;
    }
    // Places in the list are each used once, so they're cleared first.
    db.execute('update TagMap set Position = Position + 1000000 where TagId = ?', [tag]);
    for (final (n, id) in now.indexed) {
      final item = rows['$name|$id'];
      if (item != null) {
        db.execute('update TagMap set Position = ? where TagId = ? and PlaylistItemId = ?', [n, tag, item]);
      } else {
        insert('TagMap', {'PlaylistItemId': make(records['listed/$name|$id']!), 'TagId': tag, 'Position': n});
      }
    }
  }
  // Places marked inside an item, changed on another device.
  for (final e in rows.entries) {
    final r = records['listed/${e.key}'], was = had['listed/${e.key}'];
    if (r == null || r.gone || was == null || gone.contains(e.value) || r['marks'] is! List || canonical(r['marks']) == canonical(was['marks'])) continue;
    unmark(e.value);
    marks(e.value, r['marks']! as List);
  }
  // An item goes for good once no playlist has it. Its picture stays in the file.
  for (final item in gone) {
    if (_all(db, 'TagMap', 'where PlaylistItemId = ?', [item]).isNotEmpty) continue;
    unmark(item);
    for (final t in const ['PlaylistItemIndependentMediaMap', 'PlaylistItemLocationMap', 'PlaylistItem']) {
      if (_all(db, t).isNotEmpty) db.execute('delete from "$t" where PlaylistItemId = ?', [item]);
    }
  }
  return files;
}

/// What's wrong with the playlists in a new file, or null.
String? listsWrong(Holding had, Holding holds, Records records, Set<String> media) {
  final want = wanted(had, records, media);
  // The number for how exact it is may differ: JW Library explains it in a
  // table of its own.
  String same(Map<String, Object?>? i) => canonical({...?i, 'item': {...?(i?['item'] as Map?)?.cast<String, Object?>()}..remove('Accuracy')});
  for (final e in want.entries) {
    final now = holds['list/${e.key}'];
    if (now == null) {
      if (e.value.isEmpty && had['list/${e.key}'] == null) continue; // all of it still waits for its files
      return 'a missing playlist';
    }
    if (canonical(now['order']) != canonical(e.value)) return 'a playlist in another order';
    for (final id in e.value) {
      final key = 'listed/${e.key}|$id', r = records[key];
      if (holds[key] == null || same(holds[key]) != same(had[key] == null ? r?.values : {...had[key]!, if (!(r?.gone ?? true) && r!['marks'] is List) 'marks': r['marks']})) return 'a changed playlist item';
    }
  }
  return holds.keys.any((k) => k.startsWith('list/') && !want.containsKey(k.substring(5))) ? 'a playlist that was deleted' : null;
}
