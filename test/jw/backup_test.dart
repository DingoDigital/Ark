import 'dart:io';
import 'dart:typed_data';

import 'package:ark/jw/backup.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/marking.dart';
import 'package:ark/study.dart';
import 'package:ark/vault/change.dart' show canonical;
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

  test('a note moved onto other words hangs on them in the file, in the same verse too', () async {
    final b = await take(madeUp()), old = b.read()['mark/M-1'];
    Edit mark(String id, Place at, List<int> words) => (kind: 'mark', id: id, fields: {'colour': 4, 'place': at.key, 'words': [words]});
    Edit moved(Place at, List<int> block, String? mark) => (kind: 'note', id: 'N-1', fields: {'place': at.key, 'block': block, 'mark': mark, 'moved': true});
    final was = Place.parse(b.read()['note/N-1']!['place']! as String);
    for (final (id, at, block, words) in [('X-1', const Place.verse(1, 1), [2, 5], [2, 5, 1, 3]), ('X-2', was, [2, 2], [2, 2, 12, 14])]) {
      await vault.write([mark(id, at, words), moved(at, block, id)]);
      final h = Backup.open(b.merged(vault.records, now).$1).read();
      expect([h['note/N-1']!['place'], h['note/N-1']!['block'], h['note/N-1']!['mark']], [at.key, block, id]);
      expect([h['mark/$id']!['words'], h['mark/M-1']], [[words], old]);
    }
    // Its new highlight taken off again: the note stays, on none.
    await vault.write([(kind: 'mark', id: 'X-2', fields: {'gone': true})]);
    expect(Backup.open(b.merged(vault.records, now).$1).read()['note/N-1']!['mark'], isNull);
  });

  // Each of these once left a device without any file at all.
  test('a file is still made when another JW Library has a note on no highlight, or elsewhere', () async {
    final b = await take(madeUp()), had = b.read();
    Future<Holding> after(Map<String, Object?> f) async {
      await vault.write([(kind: 'note', id: 'N-1', fields: f)], by: 'other', ours: false);
      return Backup.open(b.merged(vault.records, now).$1).read();
    }
    var h = await after({'mark': null});
    expect((h['note/N-1']!['mark'], h['note/N-1']!['place'], '${h['mark/M-1']}'), (null, had['note/N-1']!['place'], '${had['mark/M-1']}'));
    // It was moved in an Ark that hasn't been heard of yet: till then it stays.
    h = await after({'place': const Place.verse(1, 1).key, 'block': [2, 5]});
    expect((h['note/N-1']!['place'], '${h['note/N-1']!['block']}'), (had['note/N-1']!['place'], '${had['note/N-1']!['block']}'));
    await vault.write([(kind: 'note', id: 'N-1', fields: {'place': const Place.verse(1, 1).key, 'block': [2, 5], 'moved': true})]);
    h = Backup.open(b.merged(vault.records, now).$1).read();
    expect((h['note/N-1']!['place'], '${h['note/N-1']!['block']}'), (const Place.verse(1, 1).key, '[2, 5]'));
  });

  test('a file is still made when what holds a note\'s colour was deleted elsewhere', () async {
    final b = await take(madeUp());
    const article = Place(symbol: 'w', issue: 20260100, language: 0, document: 555);
    await vault.write([(kind: 'note', id: 'A', fields: {'title': 'On the article', 'text': 'x', 'place': article.key, 'tint': 3, 'created': '2026-12-30T00:00:00Z', 'modified': '2026-12-30T00:00:00Z'})]);
    final out = b.merged(vault.records, now).$1, mark = Backup.open(out).read()['note/A']!['mark'];
    await take(out);
    await vault.write([(kind: 'note', id: 'A', fields: {'mark': null}), (kind: 'mark', id: '$mark', fields: {'gone': true})], by: 'other', ours: false);
    final h = Backup.open(b.merged(vault.records, now).$1).read();
    expect((h['note/A']!['mark'], h['mark/$mark']!['colour']), (mark, 3));
  });

  test('a formatted note reaches JW Library as plain words only', () async {
    final b = await take(madeUp());
    await vault.write([(kind: 'note', id: 'N-1', fields: {'text': 'Plain', 'rich': '[{"insert":"Plain","attributes":{"bold":true}}]', 'tint': 3, 'modified': '2026-12-30T00:00:00Z'})]);
    final (out, _) = b.merged(vault.records, now);
    expect(Backup.open(out).read()['note/N-1']!['text'], 'Plain');
    expect(String.fromCharCodes(Backup.open(out).database).contains('attributes'), isFalse);
  });

  test('a coloured note without highlighted words keeps its colour in JW Library and back', () async {
    final b = await take(madeUp());
    const article = Place(symbol: 'w', issue: 20260100, language: 0, document: 555);
    await vault.write([
      (kind: 'note', id: 'A', fields: {'title': 'On the article', 'text': 'x', 'place': article.key, 'tint': 3, 'created': '2026-12-30T00:00:00Z', 'modified': '2026-12-30T00:00:00Z'}),
      (kind: 'note', id: 'B', fields: {'title': 'On its own', 'text': 'x', 'tint': 3, 'created': '2026-12-30T00:00:00Z', 'modified': '2026-12-30T00:00:00Z'}),
      (kind: 'note', id: 'C', fields: {'title': 'Plain', 'text': 'x', 'place': article.key, 'created': '2026-12-30T00:00:00Z', 'modified': '2026-12-30T00:00:00Z'}),
    ]);
    final (out, _) = b.merged(vault.records, now);
    final h = Backup.open(out).read(), mark = h['note/A']!['mark'];
    expect(mark, matches(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'));
    expect((h['mark/$mark']!['colour'], h['mark/$mark']!['place'], '${h['mark/$mark']!['words']}'), (3, article.key, '[]'));
    expect((h['note/B']!['mark'], h['note/C']!['mark']), (null, null), reason: 'JW Library has no place for the colour of a note without one');
    // Back from JW Library: the same, once, and its colour can change there.
    final again = await take(out);
    expect(rows(Backup.open(again.merged(vault.records, now).$1))..remove('LastModified'), rows(again)..remove('LastModified'));
    final study = Study.from(vault.records);
    expect([for (final id in ['A', 'B', 'C']) study.notes.firstWhere((n) => n.id == id).colour], [3, 3, 0]);
    expect(study.elsewhere[article.key], isNull, reason: 'it is no highlight');
    await vault.write([(kind: 'mark', id: '$mark', fields: {'colour': 5})]);
    expect(Backup.open(again.merged(vault.records, now).$1).read()['mark/$mark']!['colour'], 5);
    // Plain again.
    await vault.write([(kind: 'mark', id: '$mark', fields: {'gone': true}), (kind: 'note', id: 'A', fields: {'mark': null, 'tint': 0})]);
    final plain = Backup.open(again.merged(vault.records, now).$1).read();
    expect((plain['note/A']!['mark'], plain['mark/$mark']), (null, null));
  });

  test('a note on a whole chapter stands at its first verse in JW Library, and on the chapter in Ark', () async {
    // N-1 is JW Library's own: without a verse it's left that way.
    final b = await take(madeUp(also: (db) => db.execute('update Note set BlockType = 0, BlockIdentifier = null where NoteId = 1')));
    const chapter = Place.verse(40, 5), article = Place(symbol: 'w', issue: 20260100, language: 0, document: 555);
    Map<String, Object?> made(Place p, [int? tint]) => {'title': 'Made in Ark', 'text': 'x', 'place': p.key, 'block': null, 'tint': ?tint, 'created': '2026-12-30T00:00:00Z', 'modified': '2026-12-30T00:00:00Z'};
    await vault.write([(kind: 'note', id: 'A', fields: made(chapter)), (kind: 'note', id: 'B', fields: made(chapter, 3)), (kind: 'note', id: 'C', fields: made(article))]);
    final (out, _) = b.merged(vault.records, now);
    final h = Backup.open(out).read();
    expect(([h['note/A']!['block'], h['note/B']!['block']].toString(), h['note/B']!['place'], h['note/C']!['block'], h['note/N-1']!['block']), ('[[2, 1], [2, 1]]', chapter.key, null, null));
    expect(h['mark/${h['note/B']!['mark']}']!['colour'], 3);
    // And a file from it again is the same.
    expect(rows(Backup.open(Backup.open(out).merged(vault.records, now).$1))..remove('LastModified'), rows(Backup.open(out))..remove('LastModified'));
    // Restored before this was known: without a verse there, it gets one.
    final old = Backup.open(madeUp(also: (db) => db.execute('''
insert into Location values (60,40,5,null,null,0,'nwtsty',0,0,'Matthew 5');
insert into Note values (60,'A',null,60,'Made in Ark','x','2026-12-30T00:00:00Z','2026-12-30T00:00:00Z',0,null);''')));
    expect('${Backup.open(old.merged(vault.records, now).$1).read()['note/A']!['block']}', '[2, 1]');
    // Restored there and taken in again, it is still on the chapter in Ark.
    await handed(vault, source: 'phone', holding: h, knowing: vault.records.seen);
    expect((await takeIn(vault, source: 'phone', made: now.add(const Duration(days: 9)), holding: h)).changed, 0);
    expect(Study.from(vault.records).notes.firstWhere((n) => n.id == 'A').verse, isNull);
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
    // One box, two answers: nothing is made until it's settled.
    expect(() => one.merged(vault.records, now), throwsA(isA<BackupError>()));
    await vault.settle(vault.records.conflicts.single, 'A typed answer\nAnother answer');
    final (forOne, holds) = one.merged(vault.records, now);
    expect(holds['note/N-9']!['mark'], 'M-9');
    expect(holds['mark/M-9'], {'colour': 6, 'place': 'nwtsty|0|0|40|5|||0', 'style': 0, 'version': 1, 'words': [[2, 3, 1, 4]]});
    expect(holds.containsKey('tagged/N-9|New tag'), isTrue);
    expect(rows(Backup.open(forOne))['InputField'], [contains('A typed answer\nAnother answer')]);
    final (forTwo, _) = two.merged(vault.records, now);
    expect(rows(Backup.open(forTwo))['InputField'], [contains('A typed answer\nAnother answer')]);
    expect(rows(Backup.open(forTwo))['Note']!.length, 5);
  });

  group('typed answers', () {
    const box = 'answer/w|20260100|0|||2026242||0 tt14';
    Uint8List with_(String sql, {int day = 1, String device = 'Test phone'}) => madeUp(device: device, made: DateTime.utc(2026, 12, day), also: (db) => sql.isEmpty ? null : db.execute(sql));
    String? inFile(Backup b) => Backup.open(b.merged(vault.records, now).$1).read()[box]?['text'] as String?;
    const none = 'delete from InputField', other = "update InputField set Value = 'Another answer'", more = "update InputField set Value = 'A typed answer, and more'";

    test('one that only one device has goes to the others, and the same one is no question', () async {
      await take(madeUp());
      final two = await take(with_(none, device: 'Other'), source: 'other');
      expect(inFile(two), 'A typed answer');
      await take(with_('', device: 'Third'), source: 'third');
      expect(vault.records.conflicts, isEmpty);
    });

    test('changed or cleared since that device\'s last backup, it changes everywhere', () async {
      await take(madeUp());
      final two = await take(with_('', device: 'Other'), source: 'other');
      // It has the same one, but never heard of the first: so it's handed a file.
      final (_, holds) = two.merged(vault.records, now);
      await handed(vault, source: 'jw', holding: holds, knowing: vault.records.seen);
      await vault.write([(kind: 'answer', id: box.substring(7), fields: {'text': 'From Ark'})]);
      expect(inFile(two), 'From Ark');
      await vault.write([(kind: 'answer', id: box.substring(7), fields: {'gone': true})]);
      expect(inFile(two), isNull);
      expect(rows(Backup.open(two.merged(vault.records, now).$1))['InputField'], isEmpty);
    });

    test('cleared, and later typed again', () async {
      await take(madeUp());
      await take(with_(none, day: 2));
      expect(vault.records[box]!.gone, isTrue);
      final b = await take(with_(other, day: 3));
      expect(vault.records.conflicts, isEmpty);
      expect(inFile(b), 'Another answer');
    });

    test('of two where one has all of the other, the longer stays without a question', () async {
      final one = await take(madeUp());
      await take(with_(more, device: 'Other'), source: 'other');
      expect(vault.records.conflicts, isEmpty);
      expect(inFile(one), 'A typed answer, and more');
    });

    test('an empty box is no answer, and can be filled', () async {
      final b = await take(with_("update InputField set Value = ' '"));
      expect(vault.records[box], isNull);
      await vault.write([(kind: 'answer', id: box.substring(7), fields: {'place': box.substring(7).split(' ').first, 'text': 'Now'})]);
      expect(inFile(b), 'Now');
    });

    test('a backup from before Ark knew about answers never loses one', () async {
      final b = Backup.open(madeUp()), old = {for (final e in b.read().entries) if (!e.key.startsWith('answer/')) e.key: e.value};
      await takeIn(vault, source: 'jw', made: b.made, holding: old);
      final note = vault.local('source jw')! as Map<String, Object?>;
      await vault.write(const [], local: {'source jw': {...note}..remove('answers')});
      await take(with_(other, device: 'Other'), source: 'other');
      // Not looked at again yet: no file rather than one without it.
      expect(() => b.merged(vault.records, now), throwsA(isA<BackupError>()));
      await takeLater(vault, source: 'jw', holding: b.read());
      expect(vault.records.conflicts.single.record.key, box);
      await takeLater(vault, source: 'jw', holding: const {});
      await vault.settle(vault.records.conflicts.single, 'A typed answer');
      expect(inFile(b), 'A typed answer');
      // And the next backup is compared with it.
      expect((await takeIn(vault, source: 'jw', made: DateTime.utc(2026, 12, 9), holding: old)).missing, [box]);
    });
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

  test('highlights made in Ark reach JW Library, and never lie over each other', () async {
    // M-1 is on verse 2, words 0 to 9, and verse 3, words 0 to 4; N-1 hangs on it.
    final b = await take(madeUp()), romans = const Place.verse(45, 12).key;
    Future<String> mark(List<List<Object?>> words, int colour) async {
      final plan = marking(marks: vault.records.of('mark'), notes: vault.records.of('note'), place: romans, words: words, colour: colour);
      await vault.write(plan.edits);
      return plan.id;
    }

    // In the middle: the old one keeps both sides, the second as its own.
    final mid = await mark([[2, 2, 3, 5]], 3);
    await vault.write([(kind: 'note', id: 'ON', fields: {'title': 'On it', 'text': '', 'place': romans, 'block': [2, 2], 'mark': mid})]);
    var (file, h) = b.merged(vault.records, now);
    expect(h['mark/M-1']!['words'], [[2, 2, 0, 2], [2, 3, 0, 4]]);
    expect(h['mark/$mid'], {'colour': 3, 'place': romans, 'style': 0, 'version': 1, 'words': [[2, 2, 3, 5]]});
    expect(h.values.where((v) => canonical(v['words']) == canonical([[2, 2, 6, 9]])).single['colour'], h['mark/M-1']!['colour']);
    expect([h['note/ON']!['mark'], h['note/N-1']!['mark']], [mid, 'M-1']);

    // Over all of it: the old one becomes the new one, and keeps its note.
    expect(await mark([[2, 2, 0, 9], [2, 3, 0, 4]], 6), 'M-1');
    (file, h) = b.merged(vault.records, now);
    expect([h['mark/M-1']!['colour'], h['mark/M-1']!['words'], h['note/N-1']!['mark']], [6, [[2, 2, 0, 9], [2, 3, 0, 4]], 'M-1']);
    expect(h.containsKey('mark/$mid'), isFalse);
    // Its note keeps the colour, on a highlight without words.
    final only = h['mark/${h['note/ON']!['mark']}']!;
    expect((h['note/ON']!['mark'] == mid, only['colour'], '${only['words']}'), (false, 3, '[]'));
    expect(vault.records['note/ON']!['tint'], 3);

    // No two on the same word, in the file itself.
    final all = [for (final e in h.entries) if (e.key.startsWith('mark/') && e.value['place'] == romans) for (final w in e.value['words']! as List) w as List];
    for (final x in all) {
      expect(all.where((y) => x[1] == y[1] && (x[2] as int) <= (y[3] as int) && (y[2] as int) <= (x[3] as int)).length, 1);
    }
    // And it's taken back in as nothing new.
    expect(Backup.open(file).read()['mark/M-1'], h['mark/M-1']);
  });

  test('a comma left over is not worth a highlight', () async {
    await vault.write([(kind: 'mark', id: 'A', fields: {'colour': 1, 'place': 'p', 'words': [[2, 1, 0, 3]]}), (kind: 'mark', id: 'B', fields: {'colour': 2, 'place': 'p', 'words': [[2, 1, 4, null]]})]);
    final plan = marking(marks: vault.records.of('mark'), place: 'p', words: [[2, 1, 1, 5]], colour: 4, solid: {1: [false, true, true, true, true, true, false]});
    // A had only a comma left and B only a full stop: A becomes the new one.
    expect(plan.id, 'A');
    expect(plan.edits.map((e) => (e.id, e.fields['gone'], canonical(e.fields['words']))), [('B', true, 'null'), ('A', null, canonical([[2, 1, 1, 5]]))]);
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
    expect(publicationName('zz|0'), 'Publication "zz"');
  });
}
