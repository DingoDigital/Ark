// What a fresh look for lost or changed things found, each as it happened.
import 'dart:io';

import 'package:ark/ark.dart';
import 'package:ark/copies.dart';
import 'package:ark/jw/backup.dart';
import 'package:ark/jw/folder.dart' show Taken;
import 'package:ark/jw/place.dart';
import 'package:ark/rich.dart';
import 'package:ark/vault/change.dart';
import 'package:ark/vault/intake.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database;

import 'jw/made_up.dart';
import 'try_ark.dart';

Future<Ark> fresh(Directory dir, String name, [Ark? join]) async {
  final a = Ark(folder: '${dir.path}/$name', keys: TestKeys(), native: TestNative(), sound: TestSound(), host: 'http://127.0.0.1:9');
  await a.start();
  if (join == null) {
    await a.create();
  } else {
    await a.useKey(join.recoveryKey);
    await a.setSync(false);
  }
  return a;
}

/// Everything either has goes to the other, as the mailbox would do it.
Future<void> level(Ark a, Ark b) async {
  for (var i = 0; i < 2; i++) {
    await b.vault.receive(a.records.since(b.records.seen));
    await b.keepBoth();
    await a.vault.receive(b.records.since(a.records.seen));
    await a.keepBoth();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Ark a, b;
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('fresh');
    a = await fresh(dir, 'a');
    b = await fresh(dir, 'b', a);
    await level(a, b);
  });
  tearDown(() async {
    await a.close();
    await b.close();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    dir.deleteSync(recursive: true);
  });
  // A day of a backup that's newer than what was read from the folder just now, whenever this runs.
  const later = 40000;
  Future<Intake> take(Ark to, int day, void Function(Database db)? also, {String device = 'Test phone', bool ours = true}) async => to.take(await Ark.look(madeUp(device: device, made: DateTime.utc(2027, 1, day), also: also)), ours: ours);

  test('a picture put in a study on one device while the other writes in it', () async {
    await a.savePage('s', title: 'Plan', text: 'First words', rich: Rich.plain('First words').kept, section: '');
    await level(a, b);
    final withPicture = Rich.ops([{'insert': 'First words\n'}, {'insert': const Picture('F', 10, 10).op}, {'insert': '\n'}]);
    await a.savePage('s', text: withPicture.text, rich: withPicture.kept);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await b.savePage('s', text: 'First words, and more', rich: Rich.plain('First words, and more').kept);
    await level(a, b);
    final all = [for (final p in a.records.of('page')) '${p['rich']}'].join();
    expect(all, contains('picture'), reason: 'pages: ${a.records.of('page').length}, questions ${a.questions.length}');
  });

  test('words that lie free on a study page, on two devices', () async {
    await a.savePage('s', title: 'Plan', text: 'First words', rich: Rich.plain('First words').kept, section: '');
    await level(a, b);
    Rich laid(String words) => Rich.ops([{'insert': Placed('x$words', TablePart([[words]]), x: .5, y: 1.5).op}, {'insert': 'First words\n'}]);
    await a.savePage('s', text: laid('ALPHA').text, rich: laid('ALPHA').kept);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await b.savePage('s', text: laid('BETA').text, rich: laid('BETA').kept);
    await level(a, b);
    final all = [for (final p in a.records.of('page')) Rich.parse(p['rich'])!.laid].join(' ');
    expect(all, allOf(contains('BETA'), contains('ALPHA')), reason: 'pages: ${a.records.of('page').length}, questions ${a.questions.length}');
  });

  test('a tag renamed on one device while the other puts it on a note', () async {
    await a.saveNote('n1', title: 'One', add: {'Talks'});
    await a.saveNote('n2', title: 'Two');
    await level(a, b);
    await a.renameTag('Talks', 'Speeches');
    await b.saveNote('n2', add: {'Talks'});
    await level(a, b);
    expect(a.study.notes.firstWhere((n) => n.id == 'n2').tags, isNotEmpty);
  });

  test('a tag deleted in Ark, put on another note in a JW Library that had not heard of it', () async {
    await take(a, 1, null);
    await a.dropTag('Talks');
    await take(a, 2, (db) => db.execute('insert into TagMap values (77,null,null,3,2,5)'));
    expect(a.study.notes.firstWhere((n) => n.id == 'N-3').tags, contains('Talks'));
  });

  test('an older backup restored in JW Library: newer words stay', () async {
    await take(a, 1, (db) => db.execute("update Note set Content = 'Newer words', LastModified = '2026-12-30T08:00:00Z' where Guid = 'N-2'"));
    // That phone is put back to how it was before that (its LastModified goes back too).
    await take(a, 2, null);
    expect([for (final n in a.study.notes) n.text], contains('Newer words'));
  });

  test('an older backup restored in JW Library: notes made since stay', () async {
    void many(Database db, int n, int from) {
      for (var i = 0; i < n; i++) {
        db.execute("insert into Note values (${from + i},'X-${from + i}',null,null,'T','w','2026-11-03T08:00:00Z','2026-11-03T08:00:00Z',0,null)");
      }
    }
    await take(a, 1, (db) { many(db, 200, 1000); many(db, 30, 5000); });
    final done = await take(a, 2, (db) => many(db, 200, 1000));
    expect((done.result, a.records.of('note').where((n) => n.id.startsWith('X-5')).length), (IntakeResult.askFirst, 30));
  });

  test('JW Library installed anew on that phone, with few things in it', () async {
    await take(a, 1, null);
    await take(a, 2, (db) => db.execute('delete from TagMap; delete from Note; delete from BlockRange; delete from UserMark; delete from Bookmark; delete from InputField; delete from PlaylistItem; delete from Tag'));
    expect(a.records.of('note'), isNotEmpty);
  });

  test('two phones that call themselves the same', () async {
    await take(a, 1, null, device: 'iPhone');
    await take(a, 2, device: 'iPhone', (db) => db.execute("delete from TagMap where NoteId = 1; delete from Note where NoteId in (1,2); insert into Note values (50,'OTHER',null,null,'Of the other phone','x','2026-11-03T08:00:00Z','2026-11-03T08:00:00Z',0,null)"));
    expect([for (final n in a.study.notes) n.id], containsAll(['N-1', 'N-2', 'OTHER']));
  });

  test('a bookmark picked from another device stands on the verse it had there', () async {
    await take(a, 1, null); // the main one: Romans 12:2
    await take(a, 1, device: 'Two', ours: false, (db) => db.execute("update Bookmark set LocationId = 4, Title = 'Psalm 1', BlockIdentifier = 6"));
    await take(a, 2, device: 'Two', ours: false, (db) => db.execute("insert into Location values (30,40,5,null,null,0,'nwtsty',0,0,'Matthew 5'); update Bookmark set LocationId = 30, Title = 'Matthew 5', BlockIdentifier = 6"));
    final x = a.bookmarksApart.single;
    await a.pickBookmark(x.record, x.other);
    expect((x.record['title'], canonical(x.record['block'])), ('Matthew 5', '[2,6]'));
  });

  test('a bookmark set anew in the same place has no verse of the one before', () async {
    await take(a, 1, null);
    await take(a, 2, (db) => db.execute('delete from Bookmark'));
    await take(a, 3, (db) => db.execute("update Bookmark set LocationId = 2, Title = 'An article', Snippet = null, BlockType = 0, BlockIdentifier = null"));
    final r = a.records.of('bookmark').single;
    expect((r['title'], r['block'], r['snippet']), ('An article', null, null));
  });

  test('going back to a day after a clock was wrong for a moment', () async {
    final day = DateTime.utc(2027, 3, 1);
    a.vault.now = () => day;
    await a.saveNote('n', title: 'T', text: 'first');
    a.vault.now = () => day.add(const Duration(days: 400)); // one save with a clock that's ahead
    await a.saveNote('other', title: 'x', text: 'y');
    a.vault.now = () => day.add(const Duration(days: 1));
    await a.saveNote('n', text: 'second');
    await a.saveNote('made', title: 'Made on day 1');
    a.vault.now = () => day.add(const Duration(days: 9));
    await a.saveNote('n', text: 'third');
    final then = a.records.asOf(day.add(const Duration(days: 5)));
    expect(then['note/n']!['text'], 'second');
    expect(then['note/made'], isNotNull);
  });

  test('odd letters go into the file', () async {
    await take(a, 1, null);
    for (final (i, t) in ['a\u0000b', 'x' * 2000000, '\u{1F642}\u202e\ufeff\r\n\t'].indexed) {
      await a.saveNote('odd$i', title: 'o', text: t);
      await a.make(a.sources.single);
    }
  });
  test('half an emoji goes into the file', () async {
    await take(a, 1, null);
    await a.saveNote('odd', title: 'o', text: 'cut \uD83D');
    await a.make(a.sources.single);
  });
  test('half an emoji in a tag and an answer', () async {
    await take(a, 1, null);
    await a.saveAnswer(const Place(symbol: 'w', issue: 20260100, language: 0, document: 2026242), 'tt1', 'a\u0000b');
    await a.make(a.sources.single);
  });

  test('a note deleted in Ark and undone; a deleted playlist item in an older file of Ark\'s restored', () async {
    await take(a, 1, null);
    final old = await a.make(a.sources.single);
    await old.given();
    // Deleted in Ark, and a newer file is made but the older one is restored.
    await a.saveNote('N-1', drop: {'Talks'});
    await a.saveNote('N-4', add: {'Fresh'});
    await a.dropTag('Empty');
    final next = await a.make(a.sources.single);
    await next.given();
    final zip = Backup.open(old.bytes);
    final now = await Ark.look(zipUp(zip.database, made: DateTime.utc(2027, 2)));
    await a.take(now, ours: true);
    expect(a.records['tag/Empty']!.gone, isTrue);
    expect(a.study.notes.firstWhere((n) => n.id == 'N-1').tags, isEmpty);
  });

  test('undo of everything: the same as before', () async {
    await take(a, 1, null);
    final was = {for (final r in a.records.all) if (!r.gone) r.key: canonical(r.values)};
    final back = [await a.renameTag('Talks', 'New'), await a.dropTag('New')];
    for (final u in back.reversed) {
      await u();
    }
    for (final e in was.entries) {
      if (!e.key.startsWith('setting')) expect(canonical(a.records[e.key]!.values), e.value, reason: e.key);
    }
  });

  test('marks inside a playlist item changed on one device reach the other', () async {
    const own = "insert into PlaylistItemMarker values (5,1,'Start here',50000000,10000000,0);";
    final two = madeUp(device: 'Two', made: DateTime.utc(2027, 1, 1));
    await take(a, 1, null);
    await a.take(await Ark.look(two), ours: false);
    await take(a, 2, (db) => db.execute(own));
    final f = await a.make(a.sources.firstWhere((s) => s.name == 'Two')), item = Backup.open(f.bytes).read().entries.firstWhere((e) => e.key.startsWith('listed/')).value;
    expect(item['marks'], isNotEmpty);
  });

  test('a highlight trimmed by another, in JW Library too, and then undone in Ark', () async {
    await take(a, 1, null);
    Future<void> restored(int day) async {
      final f = await a.make(a.sources.single);
      await f.given();
      await a.take(await Ark.look(zipUp(Backup.open(f.bytes).database, made: DateTime.utc(2027, 1, day))), ours: true);
    }

    // M-3, JW Library's own, is on words 0 to 20 of a paragraph. Another colour goes on its end.
    await a.highlight(const Put(Place(symbol: 'w', issue: 20260100, language: 0, document: 2026242)), [[1, 7, 15, 20]], 3);
    await restored(2);
    final undo = lately(a.records).firstWhere((d) => d.record.id == 'M-3').undo!;
    await a.apply([undo]); // What was done lately, Undo
    expect(a.questions, isEmpty);
    await a.make(a.sources.single);
  });

  test('taken from the folder on this PC, with a picture that no backup has: no file that sets the bookmark back', () async {
    await take(a, 1, null);
    final db = Backup.open(madeUp(also: (db) => db.execute("insert into IndependentMedia values (9,'new.jpg','NEW.jpg','image/jpeg','new'); update Bookmark set LocationId = 2, Title = 'Read up to here', BlockType = 1, BlockIdentifier = 9"))).database;
    final s = a.sources.single;
    await a.takeFolder(Taken(db, Backup.holdingOf(db), 'x', 0), id: s.id, name: s.name);
    expect(a.records.of('bookmark').single['title'], 'Read up to here');
    // A file made from the last full backup would set that bookmark back.
    await expectLater(a.make(a.sources.single), throwsA(isA<BackupError>()));
    await take(a, later, (db) => db.execute("update Bookmark set LocationId = 2, Title = 'Read up to here', BlockType = 1, BlockIdentifier = 9"));
    final f = await a.make(a.sources.single);
    expect(Backup.open(f.bytes).read().entries.firstWhere((e) => e.key.startsWith('bookmark/')).value['title'], 'Read up to here');
  });

  test('taken from the folder after Ark was put back from an old backup of itself: it still works', () async {
    await take(a, 1, null);
    final db = Backup.open(madeUp()).database, s = a.sources.single, notes = a.records.of('note').length;
    await a.vault.dropFile(s.raw);
    await a.vault.dropFile((a.vault.local('source ${s.id}')! as Map)['holding'] as String);
    final got = await a.takeFolder(Taken(db, Backup.holdingOf(db), 'x', 0), id: s.id, name: s.name);
    expect((got.missing.length, a.records.of('note').length), (0, notes));
    // It says what to do, and after a full backup all is as ever.
    await expectLater(a.make(a.sources.single), throwsA(isA<BackupError>()));
    await take(a, later, null);
    await a.make(a.sources.single);
  });

  test('the same words highlighted on two devices: once', () async {
    await a.highlight(const Put(Place.verse(40, 5)), [[2, 3, 0, 5]], 1);
    await b.highlight(const Put(Place.verse(40, 5)), [[2, 3, 0, 5]], 1);
    await level(a, b);
    expect(a.records.of('mark').length, 1);
  });

  test('Ark stopped while a backup of its own was being put in place', () async {
    await a.saveNote('n', title: 'Kept');
    final copy = await a.vault.copy(away: false);
    await a.close();
    // openCopy: .part is written, the vault is set aside, and there it stops.
    File('${dir.path}/a/ark.vault.part').writeAsBytesSync(copy);
    File('${dir.path}/a/ark.vault').renameSync('${dir.path}/a/ark.vault.aside-1');
    final again = Ark(folder: '${dir.path}/a', keys: a.keys, native: TestNative(), sound: TestSound(), host: 'http://127.0.0.1:9');
    await again.start();
    final n = again.stage == Stage.open ? again.records.of('note').length : -1;
    await again.close();
    expect(n, isNot(0), reason: 'an empty Ark, and nothing said');
  });

  test('both wrote and one added a picture: each of the two notes has its own', () async {
    await a.saveNote('n', title: 'T', text: 'base');
    await level(a, b);
    final withPicture = Rich.ops([{'insert': 'base and here\n'}, {'insert': const Picture('F', 10, 10).op}, {'insert': '\n'}]);
    await a.saveNote('n', text: withPicture.text, rich: withPicture.kept);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await b.saveNote('n', text: 'base, other words', rich: Rich.plain('base, other words').kept);
    await level(a, b);
    expect(a.records.of('note').length, 2);
    expect([for (final p in a.records.of('note')) '${p['rich']}'].join(), contains('picture'));
  });

  test('written in JW Library after a file that brought nothing new, and deleted there later: deleted it is', () async {
    await take(a, 1, null);
    await (await a.make(a.sources.single)).given(); // all was there already
    await take(a, 2, (db) => db.execute("insert into Note values (50,'NEW',null,null,'Shopping','x','2026-12-03T08:00:00Z','2026-12-03T08:00:00Z',0,null)"));
    expect(a.records.of('note').map((n) => n.id), contains('NEW'));
    await take(a, 3, null); // deleted there
    expect(a.records.of('note').map((n) => n.id), isNot(contains('NEW')));
  });

  test('the same with words: one note brought over, another written and deleted later', () async {
    await take(a, 1, null);
    await a.saveNote('N-3', text: 'from Ark');
    await (await a.make(a.sources.single)).given(); // shared, but never restored
    void now(Database db) => db.execute("insert into Note values (50,'NEW',null,null,'Shopping','x','2026-12-03T08:00:00Z','2026-12-03T08:00:00Z',0,null)");
    await take(a, 2, now);
    await take(a, 3, null);
    expect(a.records.of('note').map((n) => n.id), isNot(contains('NEW')));
    expect(a.records['note/N-3']!['text'], 'from Ark');
  });

  test('another device made the main one: its bookmarks count, and stand where they are', () async {
    void two(Database db) => db.execute("update Bookmark set LocationId = 2, Title = 'An article', Snippet = null, BlockType = 1, BlockIdentifier = 6");
    await take(a, 1, null);
    await take(b, 1, two, device: 'Two');
    await level(a, b);
    await b.becomePrimary();
    await take(b, 2, (db) { two(db); db.execute("update Bookmark set Title = 'Renamed'"); }, device: 'Two');
    final r = b.records.of('bookmark').single;
    expect((r['title'], r['place'], canonical(r['block'])), ('Renamed', 'w|20260100|0|||2026242||0', '[1,6]'));
  });
}
