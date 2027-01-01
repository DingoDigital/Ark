// A second look at the same, by someone who assumed it was still wrong.
import 'dart:io';
import 'package:ark/ark.dart';
import 'package:ark/rich.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/jw/backup.dart';
import 'package:ark/mend.dart';
import 'package:ark/vault/change.dart';
import 'package:ark/vault/intake.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show Database;
import 'jw/made_up.dart';
import 'safe_test.dart' show fresh, level;

Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 5));
Future<void> send(Ark from, Ark to) async {
  await to.vault.receive(from.records.since(to.records.seen));
  await to.keepBoth();
}
Rich pic(String t, [String f = 'F']) => Rich.ops([{'insert': '$t\n'}, {'insert': Picture(f, 10, 10).op}, {'insert': '\n'}]);
Rich tab(String t, String cell) => Rich.ops([{'insert': '$t\n'}, {'insert': TablePart([['h'], [cell]]).op}, {'insert': '\n'}]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Ark a, b;
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('eyes');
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
  Future<Intake> take(Ark to, int day, void Function(Database db)? also, {String device = 'Test phone', bool ours = true}) async => to.take(await Ark.look(madeUp(device: device, made: DateTime.utc(2027, 1, day), also: also)), ours: ours);
  String shown(Ark x) => [for (final p in x.records.of('page')) '[${p['text']} | ${p['rich']}]'].join('\n');
  Future<void> page(String t) async {
    await a.savePage('s', title: 'Plan', text: t, rich: Rich.plain(t).kept, section: '');
    await level(a, b);
  }

  test('picture arrives while the other device is typing', () async {
    await page('First words');
    await a.savePage('s', text: pic('First words').text, rich: pic('First words').kept);
    await tick();
    final knowing = {...b.records.seen}; // the page is open on b
    await b.savePage('s', text: 'First words, and', rich: Rich.plain('First words, and').kept, knowing: knowing);
    await send(a, b); // comes in while there are unsaved words
    await tick();
    await b.savePage('s', text: 'First words, and more', rich: Rich.plain('First words, and more').kept, knowing: knowing);
    await level(a, b);
    expect(shown(a), contains('picture'), reason: shown(a));
  });

  test('a caption on one, words on the other', () async {
    await a.savePage('s', title: 'Plan', text: pic('First').text, rich: pic('First').kept, section: '');
    await level(a, b);
    final c = Rich.ops([{'insert': 'First\n'}, {'insert': const Picture('F', 10, 10, caption: 'Hello').op}, {'insert': '\n'}]);
    await a.savePage('s', text: c.text, rich: c.kept);
    await tick();
    await b.savePage('s', text: pic('First words').text, rich: pic('First words').kept);
    await level(a, b);
    expect(shown(a), contains('Hello'), reason: shown(a));
  });

  test('newer words from JW Library, a picture on one, a pin/bold on the other', () async {
    await take(a, 1, null);
    await level(a, b);
    await a.saveNote('N-2', text: pic('No title here').text, rich: pic('No title here').kept);
    await tick();
    final bold = Rich.ops([{'insert': 'No title', 'attributes': {'bold': true}}, {'insert': ' here\n'}]);
    await b.saveNote('N-2', text: bold.text, rich: bold.kept);
    await tick();
    await take(a, 2, (db) => db.execute("update Note set Content = 'NEW WORDS written on the phone', LastModified = '2027-01-01T20:00:00Z' where Guid = 'N-2'"));
    final before = a.records.of('note').map((n) => '${n['text']}').join('|');
    await level(a, b);
    final now = a.records.of('note').map((n) => '${n.id}:${n['text']}').join('|');
    expect(now, contains('NEW WORDS'), reason: 'before: $before\nnow: $now');
  });

  test('the same, only the picture had no changed words (b formats without touching text)', () async {
    await take(a, 1, null);
    await level(a, b);
    await a.saveNote('N-2', rich: pic('No title here').kept);
    await tick();
    final bold = Rich.ops([{'insert': 'No title', 'attributes': {'bold': true}}, {'insert': ' here\n'}]);
    await b.saveNote('N-2', rich: bold.kept);
    await tick();
    await take(a, 2, (db) => db.execute("update Note set Content = 'NEW WORDS written on the phone', LastModified = '2027-01-01T20:00:00Z' where Guid = 'N-2'"));
    await level(a, b);
    final now = a.records.of('note').map((n) => '${n.id}:${n['text']}').join('|');
    expect(now, contains('NEW WORDS'), reason: now);
  });

  test('two phones with one name, one after the other, and again', () async {
    await take(a, 1, null, device: 'iPhone');
    void y(Database db) => db.execute("delete from TagMap where NoteId in (1,2); delete from Note where NoteId in (1,2); insert into Note values (50,'OTHER',null,null,'Of the other phone','x','2026-11-03T08:00:00Z','2026-11-03T08:00:00Z',0,null)");
    await take(a, 5, y, device: 'iPhone');
    await take(a, 9, null, device: 'iPhone');
    expect([for (final n in a.study.notes) n.id], containsAll(['N-1', 'N-2', 'OTHER']));
  });

  test('and the phone that came second again', () async {
    await take(a, 1, null, device: 'iPhone');
    void y(Database db) => db.execute("delete from TagMap where NoteId in (1,2); delete from Note where NoteId in (1,2); insert into Note values (50,'OTHER',null,null,'Of the other phone','x','2026-11-03T08:00:00Z','2026-11-03T08:00:00Z',0,null)");
    await take(a, 5, y, device: 'iPhone');
    await take(a, 9, y, device: 'iPhone');
    await take(a, 10, null, device: 'iPhone');
    await take(a, 12, y, device: 'iPhone');
    expect([for (final n in a.study.notes) n.id], containsAll(['N-1', 'N-2', 'OTHER']));
  });

  test('a deleted tag comes back through a clean second phone taken in apart', () async {
    await take(a, 1, null);
    await level(a, b);
    await a.dropTag('Talks');
    await tick();
    await take(b, 1, null, device: 'Two');
    await level(a, b);
    expect(a.tagUse.keys, isNot(contains('Talks')), reason: '${a.tagUse}');
  });

  test('going back to a day: a device whose last save had a clock far ahead', () async {
    final day = DateTime.utc(2027, 3, 1);
    a.vault.now = () => day;
    await a.saveNote('first', title: 'x');
    b.vault.now = () => day.add(const Duration(days: 400));
    await b.saveNote('odd', title: 'from b');
    await level(a, b);
    a.vault.now = () => day.add(const Duration(days: 1));
    await a.saveNote('made', title: 'Made on day 1');
    a.vault.now = () => day.add(const Duration(days: 9));
    await a.saveNote('later', title: 'later');
    expect(a.records.asOf(day.add(const Duration(days: 5)))['note/made'], isNotNull);
  });

  test('going back to a day: one save with a clock that was behind', () async {
    final day = DateTime.utc(2027, 3, 1);
    a.vault.now = () => day;
    await a.saveNote('n', title: 'T', text: 'first');
    a.vault.now = () => day.add(const Duration(days: 90));
    await a.saveNote('n', text: 'third');
    a.vault.now = () => DateTime.utc(2020);
    await a.saveNote('other', title: 'x');
    a.vault.now = () => day.add(const Duration(days: 91));
    await a.saveNote('other', title: 'y');
    expect(a.records.asOf(day.add(const Duration(days: 5)))['note/n']!['text'], 'first');
  });

  test('a highlight made twice, each device decides with what it has', () async {
    await a.highlight(const Put(Place.verse(40, 5)), [[2, 3, 0, 5]], 1);
    await b.highlight(const Put(Place.verse(40, 5)), [[2, 3, 0, 5]], 1);
    final ma = a.records.of('mark').single.id, mb = b.records.of('mark').single.id;
    // [x] holds the one that sorts last, and hangs a note on it that the other hasn't heard of.
    final (x, y, mine) = ma.compareTo(mb) > 0 ? (a, b, ma) : (b, a, mb);
    final marks = x.records.since(y.records.seen), other = y.records.since(x.records.seen);
    await y.vault.receive(marks);
    await x.saveNote('n', title: 'On it', put: Put(const Place.verse(40, 5), mark: mine));
    await x.vault.receive(other);
    await x.keepBoth();
    await y.keepBoth();
    await level(a, b);
    expect(a.records.of('mark').length, 1, reason: 'the highlight is gone');
    expect(a.records['note/n']!['mark'], a.records.of('mark').single.id, reason: '${a.records.all.where((r) => r.kind == 'mark').map((m) => '${m.id} ${m.gone}')}');
  });

  test('a note put on a highlight while the twin took over', () async {
    await a.highlight(const Put(Place.verse(40, 5)), [[2, 3, 0, 5]], 1);
    await b.highlight(const Put(Place.verse(40, 5)), [[2, 3, 0, 5]], 1);
    final ma = a.records.of('mark').single.id, mb = b.records.of('mark').single.id;
    final (x, y, mine) = ma.compareTo(mb) > 0 ? (a, b, ma) : (b, a, mb);
    await send(x, y); // y takes x's away
    await x.saveNote('n', title: 'On it', put: Put(const Place.verse(40, 5), mark: mine)); // x is offline
    await level(a, b);
    final n = a.records['note/n']!;
    expect(a.records['mark/${n['mark']}']?.gone, isFalse, reason: 'its highlight is ${n['mark']}, there: ${a.records.of('mark').map((m) => m.id)}');
  });

  test('a bookmark of 0.15.1: a change that says only the verse', () async {
    await take(a, 1, null);
    await take(a, 1, device: 'Two', ours: false, (db) => db.execute("update Bookmark set LocationId = 4, Title = 'Psalm 1', BlockIdentifier = 6"));
    final x = a.bookmarksApart.single, id = x.record.id;
    await a.pickBookmark(x.record, x.other); // picked before: Two's
    await a.vault.write([(kind: 'bookmark', id: id, fields: const {'block': [2, 2], 'snippet': 'Further on'})], by: sourceOf('Two'), ours: false); // moved on a verse, as 0.15.1 wrote it
    final c = a.bookmarksApart.single;
    await a.pickBookmark(c.record, c.other);
    final f = await a.make(a.sources.first);
    expect(Backup.open(f.bytes).read().keys.where((k) => k.startsWith('bookmark/')), isNotEmpty, reason: 'gone from the file; ${a.records['bookmark/$id']!.values}');
  });
  test('a picture taken out on purpose, while the other device mends', () async {
    await page('First words here');
    await b.savePage('s', rich: pic('First words here').kept);
    await tick();
    await a.savePage('s', text: 'First words, here', rich: Rich.plain('First words, here').kept);
    await level(a, b);
    expect(shown(a), contains('picture'));
    await b.savePage('s', rich: Rich.plain('First words, here').kept);
    await level(a, b);
    expect(shown(a), isNot(contains('picture')));
  });
  test('a clip or free words changed on one, words on the other: none doubled', () async {
    Rich laid(String t, double x, String w) => Rich.ops([{'insert': Placed('p', TablePart([[w]]), x: x, y: 1).op}, {'insert': '$t\n'}]);
    await a.savePage('s', title: 'Plan', text: laid('First', .1, 'old').text, rich: laid('First', .1, 'old').kept, section: '');
    await level(a, b);
    await a.savePage('s', text: laid('First', .1, 'NEW WORDS').text, rich: laid('First', .1, 'NEW WORDS').kept);
    await tick();
    await b.savePage('s', text: laid('First words', .1, 'old').text, rich: laid('First words', .1, 'old').kept);
    await level(a, b);
    expect(shown(a), contains('NEW WORDS'), reason: shown(a));
  });
  test('a highlight given another colour while the same one of another device goes', () async {
    await a.highlight(const Put(Place.verse(40, 5)), [[2, 3, 0, 5]], 1);
    await b.highlight(const Put(Place.verse(40, 5)), [[2, 3, 0, 5]], 1);
    final ma = a.records.of('mark').single.id, mb = b.records.of('mark').single.id;
    final (x, y, mine) = ma.compareTo(mb) > 0 ? (a, b, ma) : (b, a, mb);
    await send(x, y);
    await tick();
    await x.recolour(mine, 4);
    await level(a, b);
    expect(a.questions, isEmpty);
    expect(a.records.of('mark').map((m) => m['colour']), [4]);
  });
  test('a pin; the other goes on writing before it hears', () async {
    await page('First words here');
    await b.savePage('s', text: pic('First words here').text, rich: pic('First words here').kept);
    await tick();
    await a.savePage('s', text: 'First words, here', rich: Rich.plain('First words, here').kept);
    final wrote = a.records.since(b.records.seen);
    await b.vault.receive(wrote);
    await b.keepBoth(); // b mends
    await tick();
    await a.savePage('s', text: 'First word here', rich: Rich.plain('First word here').kept); // a hasn't heard
    await level(a, b);
    expect(a.records.of('page').length, 1, reason: shown(a));
    expect(shown(a), contains('picture'));
  });
  test('mending comes to rest', () async {
    await page('First');
    await a.savePage('s', text: tab('First', 'A').text, rich: tab('First', 'A').kept);
    await b.savePage('s', text: tab('First', 'B').text, rich: tab('First', 'B').kept);
    for (var i = 0; i < 4; i++) { await level(a, b); }
    final n = a.records.seen;
    await level(a, b);
    expect(canonical(a.records.seen), canonical(n));
    expect(mending(a.records), isEmpty);
    expect(a.records.digest, b.records.digest);
    expect(a.records.of('page').length, 2, reason: shown(a));
  });
}
