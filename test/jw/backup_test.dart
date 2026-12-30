import 'dart:io';
import 'dart:typed_data';

import 'package:ark/jw/backup.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/vault/intake.dart';
import 'package:ark/vault/keys.dart';
import 'package:ark/vault/vault.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'made_up.dart';

/// Every row of every table, for comparing two databases exactly.
Map<String, List<String>> rows(Backup b) {
  final dir = Directory.systemTemp.createTempSync('rows'), f = File('${dir.path}/x.db')..writeAsBytesSync(b.database);
  final db = sqlite3.open(f.path);
  final out = {
    for (final t in db.select("select name from sqlite_master where type = 'table'"))
      t['name'] as String: [for (final r in db.select('select * from "${t['name']}"')) r.values.toString()],
    'schema': [for (final r in db.select('select sql from sqlite_master order by name')) '${r['sql']}'],
    'version': ['${db.userVersion}'],
  };
  db.close();
  dir.deleteSync(recursive: true);
  return out;
}

void main() {
  late Directory dir;
  late Vault vault;
  final now = DateTime.utc(2027, 1, 5, 12);
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('ark');
    vault = await Vault.open('${dir.path}/v', Secret.fresh(), device: 'phone');
  });
  tearDown(() async {
    await vault.close();
    dir.deleteSync(recursive: true);
  });
  Future<Backup> take(Uint8List bytes, {String source = 'jw'}) async {
    final b = Backup.open(bytes);
    expect((await takeIn(vault, source: source, made: b.made, holding: b.read())).result, IntakeResult.done);
    return b;
  }

  test('reads everything, both kinds of time and all', () {
    final b = Backup.open(madeUp()), h = b.read();
    expect(b.deviceName, 'Test phone');
    expect(h['note/N-1'], {'title': 'On two verses', 'text': 'Line one\nLine two', 'created': '2026-11-01T08:00:00+00:00', 'modified': '2026-11-02T08:00:00+00:00', 'mark': 'M-1', 'place': 'nwtsty|0|0|45|12|||0', 'block': [2, 2]});
    expect(h['mark/M-1']!['words'], [[2, 2, 0, 9], [2, 3, 0, 4]]);
    expect(h.keys.where((k) => k.startsWith('tagged/')), ['tagged/N-1|Talks', 'tagged/N-2|Talks']);
    expect(h['bookmark/nwtsty|0|0|||||1 0']!['title'], 'Romans 12');
  });

  test('lossless round trip: taken in and made again, every row of every table is the same', () async {
    final b = await take(madeUp());
    final (out, _) = b.merged(vault.records, now);
    final before = rows(b), after = rows(Backup.open(out));
    before.remove('LastModified');
    after.remove('LastModified');
    expect(after, before);
    expect(Backup.open(out).database.sublist(18, 20), b.database.sublist(18, 20));
  });

  test('a note put elsewhere in Ark moves in the file, and its highlight stays', () async {
    final b = await take(madeUp());
    final note = vault.records['note/N-1']!['text'], marks = b.read()['mark/M-1'];
    await vault.write([(kind: 'note', id: 'N-1', fields: {'place': const Place.verse(1, 1).key, 'block': [2, 5], 'mark': null, 'moved': true})]);
    final (out, _) = b.merged(vault.records, now);
    final h = Backup.open(out).read();
    expect([h['note/N-1']!['place'], h['note/N-1']!['block'], h['note/N-1']!['mark']], [const Place.verse(1, 1).key, [2, 5], null]);
    expect(h['note/N-1']!['text'], note);
    expect(h['mark/M-1'], marks);
    expect(h.length, b.read().length);
  });

  test('a formatted note reaches JW Library as plain words only', () async {
    final b = await take(madeUp());
    await vault.write([(kind: 'note', id: 'N-1', fields: {'text': 'Plain', 'rich': '[{"insert":"Plain","attributes":{"bold":true}}]', 'tint': 3, 'modified': '2026-12-30T00:00:00Z'})]);
    final (out, _) = b.merged(vault.records, now);
    expect(Backup.open(out).read()['note/N-1']!['text'], 'Plain');
    expect(String.fromCharCodes(Backup.open(out).database).contains('attributes'), isFalse);
  });

  test('two devices: each gets the union, and keeps what is its own', () async {
    final one = await take(madeUp());
    final two = await take(source: 'other', madeUp(device: 'Other', also: (db) => db.execute('''
delete from TagMap where NoteId = 3; update Location set LocationId = LocationId + 50 where LocationId = 4;
insert into Location values (9,40,5,null,null,0,'nwtsty',0,0,'Matthew 5');
insert into UserMark values (9,6,9,0,'M-9',1); insert into BlockRange values (9,2,3,1,4,9);
insert into Note values (9,'N-9',9,9,'Only here','y','2026-11-09T08:00:00Z','2026-11-09T08:00:00Z',2,3);
insert into Tag values (9,1,'New tag'); insert into TagMap values (9,null,null,9,9,0);
update InputField set Value = 'Another answer';''')));
    final (forOne, holds) = one.merged(vault.records, now);
    expect(holds['note/N-9']!['mark'], 'M-9');
    expect(holds['mark/M-9'], {'colour': 6, 'place': 'nwtsty|0|0|40|5|||0', 'style': 0, 'version': 1, 'words': [[2, 3, 1, 4]]});
    expect(holds.containsKey('tagged/N-9|New tag'), isTrue);
    expect(rows(Backup.open(forOne))['InputField'], [contains('A typed answer')]);
    final (forTwo, _) = two.merged(vault.records, now);
    expect(rows(Backup.open(forTwo))['InputField'], [contains('Another answer')]);
    expect(rows(Backup.open(forTwo))['Note']!.length, 5);
  });

  test('written, changed, recoloured and deleted in Ark all go back', () async {
    final b = await take(madeUp());
    await vault.write([
      (kind: 'note', id: 'NEW', fields: {'title': 'From Ark', 'text': 'z', 'place': const Place.verse(43, 3).key, 'block': [2, 16]}),
      (kind: 'tagged', id: 'NEW|Talks', fields: {'on': true}),
      (kind: 'tagged', id: 'N-1|Talks', fields: {'gone': true}),
      (kind: 'note', id: 'N-1', fields: {'text': 'changed', 'modified': '2027-01-04T00:00:00Z'}),
      (kind: 'note', id: 'N-2', fields: {'gone': true}),
      (kind: 'mark', id: 'M-2', fields: {'colour': 5}),
      (kind: 'mark', id: 'M-1', fields: {'gone': true}),
      (kind: 'tag', id: 'Empty', fields: {'gone': true}),
    ]);
    final (_, h) = b.merged(vault.records, now);
    expect(h['note/NEW'], containsPair('block', [2, 16]));
    expect(h.containsKey('tagged/NEW|Talks'), isTrue);
    expect(h.containsKey('tagged/N-1|Talks'), isFalse);
    expect(h['note/N-1'], allOf(containsPair('text', 'changed'), containsPair('created', '2026-11-01T08:00:00+00:00'), isNot(contains('mark'))));
    expect(h.containsKey('note/N-2'), isFalse);
    expect(h['mark/M-2']!['colour'], 5);
    expect(h.containsKey('tag/Empty'), isFalse);
  });

  test('no file while a question is open', () async {
    final b = await take(madeUp());
    await take(source: 'other', madeUp(also: (db) => db.execute("update Note set Content = 'different' where NoteId = 1")));
    expect(vault.records.conflicts.single.field, 'text');
    expect(() => b.merged(vault.records, now), throwsA(isA<BackupError>()));
  });

  test('refused: a newer format, a damaged one, anything else', () {
    expect(() => Backup.open(madeUp(schema: 17)), throwsA(predicate((e) => '$e'.contains('format 17'))));
    expect(() => Backup.open(zipUp(Uint8List(2000), hash: 'ab')), throwsA(isA<BackupError>()));
    expect(() => Backup.open(Uint8List.fromList([1, 2, 3])), throwsA(isA<BackupError>()));
    final cut = madeUp();
    expect(() => Backup.open(cut.sublist(0, cut.length ~/ 2)), throwsA(isA<BackupError>()));
  });

  test('places and names', () {
    for (final k in ['nwtsty|0|0|45|12|||0', 'w|20260100|0|||2026242||0', '||||||4|2']) {
      expect(Place.parse(k).key, k == '||||||4|2' ? '|0|||||4|2' : k);
    }
    expect(publicationName('w|20260100'), 'The Watchtower, January 2026');
    expect(publicationName('mwb26|20260300'), 'Life and Ministry Workbook, March 2026');
    expect(publicationName('zz|0'), 'zz');
  });
}
