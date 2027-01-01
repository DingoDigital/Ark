import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ark/ark.dart' show Ark;
import 'package:ark/vault/change.dart';
import 'package:ark/vault/intake.dart';
import 'package:ark/vault/keys.dart';
import 'package:ark/vault/sync.dart';
import 'package:ark/vault/vault.dart';
import 'package:flutter_test/flutter_test.dart';

class Dropped implements Exception {}

/// A mailbox in memory that can misbehave like a real connection.
class TestBox implements Mailbox {
  var _epoch = 1;
  final box = <Uint8List>[];
  Random? trouble;
  int? lost; // a number that doesn't come through
  bool _bad(double p) => (trouble?.nextDouble() ?? 1) < p;

  void wipe() {
    _epoch++;
    box.clear();
  }

  @override
  Future<Letters> after(int number) async {
    if (_bad(.1)) throw Dropped();
    final to = min(box.length, number + 3);
    return (epoch: '$_epoch', newest: box.length, letters: [for (var i = number; i < to; i++) if (i + 1 != lost) (number: i + 1, sealed: box[i])]);
  }

  @override
  Future<({String epoch, int newest})> post(List<Uint8List> sealed) async {
    if (_bad(.1)) throw Dropped();
    box.addAll(sealed);
    if (_bad(.1)) throw Dropped(); // stored, but the answer never came back
    return (epoch: '$_epoch', newest: box.length);
  }
}

void main() {
  late Directory dir;
  final secret = Secret(List.generate(20, (i) => i));
  setUp(() => dir = Directory.systemTemp.createTempSync('ark'));
  tearDown(() => dir.deleteSync(recursive: true));
  Future<Vault> open(String device) => Vault.open('${dir.path}/$device', secret, device: device);
  Edit note(String id, Map<String, Object?> fields) => (kind: 'note', id: id, fields: fields);
  Future<Round> sync(Vault v, Mailbox b) => Sync(v, b, secret).round();
  Future<void> level(List<Vault> all, Mailbox b) async {
    for (var i = 0; i < 2; i++) {
      for (final v in all) {
        expect((await sync(v, b)).disagree, isFalse);
      }
    }
  }

  late Vault phone, surface;
  late TestBox box;
  Future<void> pair() async {
    (phone, surface, box) = (await open('phone'), await open('surface'), TestBox());
  }

  group('two devices', () {
    setUp(pair);
    tearDown(() async {
      await phone.close();
      await surface.close();
    });

    test('a note crosses over, and the mailbox can read none of it', () async {
      await phone.write([note('a', {'title': 'Hidden words', 'text': 'x'})]);
      await level([phone, surface], box);
      expect(surface.records['note/a']!['title'], 'Hidden words');
      for (final l in box.box) {
        expect(String.fromCharCodes(l), isNot(contains('Hidden')));
        expect((l.length - sealRoom) % 1024, 0);
      }
      final quiet = await sync(phone, box);
      expect((quiet.sent, quiet.received), (0, 0));
    });

    test('the pieces of a playlist\'s file travel too, and make it whole again', () async {
      final a = await phone.keepFile(List.filled(700000, 1)), b = await phone.keepFile([2, 3]);
      await phone.write([(kind: 'media', id: 'made-up', fields: {'name': 'a.mp4', 'size': 700002, 'parts': [a, b]}), (kind: 'media', id: 'large', fields: {'name': 'b.mp4', 'size': 90000000})]);
      await level([phone, surface], box);
      expect([...await surface.file(a), ...await surface.file(b)], [...List.filled(700000, 1), 2, 3]);
      final posted = box.box.length;
      await level([phone, surface], box);
      expect(box.box.length, posted);
    });

    test('hundreds of pictures: what is kept about them stays small, and none goes twice', () async {
      final names = [for (var i = 0; i < 160; i++) await phone.keepFile([i, i ~/ 2, 7, 9])];
      await phone.write([for (final n in names) (kind: 'picture', id: n, fields: {'w': 1})]);
      final before = File('${dir.path}/phone').lengthSync();
      await level([phone, surface], box);
      final posted = box.box.length;
      expect(File('${dir.path}/phone').lengthSync() - before, lessThan(160 * 2500));
      expect(names.every(surface.holds), isTrue);
      await level([phone, surface], box);
      expect(box.box.length, posted);
    });

    test('in a pocket only the first few pictures still go, the rest once it is looked at', () async {
      final names = [for (var i = 0; i < 30; i++) await phone.keepFile([i, 1, 7, 9])];
      await phone.write([for (final n in names) (kind: 'picture', id: n, fields: {'w': 1})]);
      await (Sync(phone, box, secret)..rests = (() => true)).round();
      await sync(surface, box);
      expect(names.where(surface.holds).length, 10);
      await level([phone, surface], box);
      expect(names.where(surface.holds).length, 30);
    });

    test('different parts of one note changed apart: both stay, no question', () async {
      await phone.write([note('a', {'title': 't', 'text': 'x'})]);
      await level([phone, surface], box);
      await phone.write([note('a', {'title': 'new title'})]);
      await surface.write([note('a', {'text': 'new text'})]);
      await level([phone, surface], box);
      for (final v in [phone, surface]) {
        expect(v.records['note/a']!.values, {'title': 'new title', 'text': 'new text'});
        expect(v.records.conflicts, isEmpty);
      }
    });

    test('the same part changed apart: both are offered, one answer settles it everywhere', () async {
      await phone.write([note('a', {'text': 'x'})]);
      await level([phone, surface], box);
      await phone.write([note('a', {'text': 'from phone'})]);
      await surface.write([note('a', {'text': 'from surface'})]);
      await level([phone, surface], box);
      final c = surface.records.conflicts.single;
      expect(c.choices.map((h) => h.value).toSet(), {'from phone', 'from surface'});
      await surface.settle(c, 'both, by hand');
      await level([phone, surface], box);
      for (final v in [phone, surface]) {
        expect(v.records.conflicts, isEmpty);
        expect(v.records['note/a']!['text'], 'both, by hand');
      }
    });

    test('deleted here, edited there: stays in sight until answered', () async {
      for (final keep in [true, false]) {
        final id = 'note$keep';
        await phone.write([note(id, {'text': 'x'})]);
        await level([phone, surface], box);
        await phone.write([note(id, {'gone': true})]);
        await surface.write([note(id, {'text': 'better'})]);
        await level([phone, surface], box);
        expect(phone.records['note/$id']!.gone, isFalse);
        final c = phone.records.conflicts.single;
        expect(c.field, 'gone');
        await phone.settle(c, !keep);
        await level([phone, surface], box);
        for (final v in [phone, surface]) {
          expect(v.records.conflicts, isEmpty);
          expect(v.records['note/$id']!.gone, !keep);
        }
      }
    });

    test('only the primary decides bookmarks; the other one suggests', () async {
      await phone.write([(kind: 'setting', id: 'primary', fields: {'device': 'phone'})]);
      await phone.write([(kind: 'bookmark', id: 'nwt.3', fields: {'title': 'Ro 12'})]);
      await level([phone, surface], box);
      await surface.write([(kind: 'bookmark', id: 'nwt.3', fields: {'title': 'Ps 1'})]);
      await level([phone, surface], box);
      for (final v in [phone, surface]) {
        final r = v.records['bookmark/nwt.3']!;
        expect(r['title'], 'Ro 12');
        expect(r.suggestions.single.fields, {'title': 'Ps 1'});
      }
      await phone.write([(kind: 'bookmark', id: 'nwt.3', fields: {'title': 'Ps 1'})]);
      await level([phone, surface], box);
      expect(surface.records['bookmark/nwt.3']!['title'], 'Ps 1');
      expect(surface.records['bookmark/nwt.3']!.suggestions, isEmpty);
    });

    test('the server is wiped: the devices fill it again, and a new one gets everything', () async {
      await phone.write([for (var i = 0; i < 450; i++) note('$i', {'text': '$i'})]);
      await surface.write([note('s', {'text': 's'})]);
      await level([phone, surface], box);
      box.wipe();
      await sync(surface, box);
      final tablet = await open('tablet');
      await sync(tablet, box);
      expect(tablet.records.of('note').length, 451);
      expect(tablet.records.digest, phone.records.digest);
      await tablet.close();
    });

    test('a letter that is not ours is counted, not swallowed', () async {
      await phone.write([note('a', {'text': 'x'})]);
      await sync(phone, box);
      box.box.insert(0, Uint8List(2000));
      final r = await sync(surface, box);
      expect(r.unreadable, 1);
      expect(surface.records['note/a']!['text'], 'x');
    });

    test('a missing letter holds back only what builds on it, and is fetched again after a restart', () async {
      await phone.write([note('a', {'text': '1'})]);
      await sync(phone, box);
      await phone.write([note('a', {'text': '2'})]);
      await sync(phone, box);
      box.lost = 2; // the first is about the version, the second is the note
      final late = await sync(surface, box);
      expect(late.waiting, 1);
      expect(surface.records['note/a'], isNull);
      await surface.close();
      surface = await open('surface');
      box.lost = null;
      expect((await sync(surface, box)).waiting, 0);
      expect(surface.records['note/a']!['text'], '2');
    });

    test('a device put back from an old copy is noticed when it wrote on', () async {
      await phone.write([note('a', {'text': '1'})]);
      await sync(phone, box);
      await phone.close();
      final copy = File('${dir.path}/phone').readAsBytesSync();
      phone = await open('phone');
      await phone.write([note('a', {'text': 'later'})]);
      await sync(phone, box);
      await phone.close();
      File('${dir.path}/phone').writeAsBytesSync(copy);
      phone = await open('phone');
      // Synced first: it simply gets its own later work back.
      await sync(phone, box);
      expect(phone.records['note/a']!['text'], 'later');
      await phone.close();
      // Written on first: two different changes with one number.
      File('${dir.path}/phone').writeAsBytesSync(copy);
      phone = await open('phone');
      await phone.write([note('a', {'text': 'something else'})]);
      expect((await sync(phone, box)).disagree, isTrue);
    });
  });

  test('it waits until the writing stops, but not for ever', () {
    final t = DateTime(2027);
    Duration at(int now, int? typed, int asked) => Ark.stillFor(t.add(Duration(seconds: now)), typed == null ? null : t.add(Duration(seconds: typed)), t.add(Duration(seconds: asked)));
    expect(at(10, null, 8), Duration.zero);
    expect(at(10, 10, 8), const Duration(seconds: 8));
    expect(at(15, 10, 8), const Duration(seconds: 3));
    expect(at(18, 10, 8), Duration.zero);
    expect(at(95, 95, 8), const Duration(seconds: 3));
    expect(at(98, 98, 8), Duration.zero);
  });

  group('words that are still being written', () {
    setUp(pair);
    tearDown(() async {
      await phone.close();
      await surface.close();
    });
    Object? text(Vault v) => v.records['note/a']?['text'];
    List<Change> all(Vault v) => v.records.since(const {});

    test('an hour of it is one change, not hundreds', () async {
      for (var n = 0; n < 200; n++) {
        await phone.writeOn(note('a', {'text': 'word ' * n}));
      }
      expect(all(phone), hasLength(1));
      await sync(phone, box);
      await level([phone, surface], box);
      final letters = box.box.length;
      expect(text(surface), 'word ' * 199);
      await phone.writeOn(note('a', {'text': 'after'}));
      await sync(phone, box);
      expect(box.box.length, letters + 1);
      await sync(surface, box);
      expect(text(surface), 'after');
      expect(surface.records.conflicts, isEmpty);
    });

    test('they are there after a crash, and once only', () async {
      await phone.writeOn(note('a', {'text': 'one', 'title': 'T'}));
      await phone.writeOn(note('a', {'text': 'two'}));
      // As a crash leaves it: the files as they are, nothing closed.
      for (final f in ['phone', 'phone.now']) {
        File('${dir.path}/$f').copySync('${dir.path}/c$f');
      }
      File('${dir.path}/cphone.now').renameSync('${dir.path}/crash.now');
      File('${dir.path}/cphone').renameSync('${dir.path}/crash');
      Future<Vault> again() => Vault.open('${dir.path}/crash', secret, device: 'phone');
      var v = await again();
      expect((v.records['note/a']!['text'], v.records['note/a']!['title']), ('two', 'T'));
      expect(v.tail, isNotNull);
      await v.writeOn(note('a', {'text': 'three'}));
      expect(all(v), hasLength(1));
      // Written into the file, and the small one still beside it: it's old then.
      final old = File('${dir.path}/crash.now').readAsBytesSync();
      await v.write([note('b', {'text': 'else'})]);
      await v.close();
      File('${dir.path}/crash.now').writeAsBytesSync(old);
      v = await again();
      expect(v.tail, isNull);
      expect(all(v), hasLength(2));
      expect(v.records['note/a']!['text'], 'three');
      await v.close();
      // Half a file, or another device's: as if there were none.
      File('${dir.path}/crash.now').writeAsBytesSync(old.sublist(0, old.length ~/ 2));
      v = await again();
      expect(all(v), hasLength(2));
      await v.close();
    });

    test('what was sent never changes any more', () async {
      await phone.writeOn(note('a', {'text': 'sent'}));
      expect(phone.unsent(const {}), isEmpty);
      await sync(phone, box);
      expect(phone.tail, isNull);
      await phone.writeOn(note('a', {'text': 'later'}));
      expect(all(phone).map((c) => c.fields['text']), ['sent', 'later']);
    });

    test('another note, something else written, a copy and closing each keep them for good', () async {
      await phone.writeOn(note('a', {'text': '1'}));
      await phone.writeOn(note('b', {'text': '2'}));
      expect(phone.tail!.id, 'b');
      expect(all(phone), hasLength(2));
      final copy = await phone.copy(away: true);
      expect(phone.tail, isNull);
      expect((await Vault.readCopy(copy, secret))['note/b']!['text'], '2');
      await phone.writeOn(note('b', {'text': '3'}));
      await phone.close();
      phone = await open('phone');
      expect(phone.tail, isNull);
      expect(phone.records['note/b']!['text'], '3');
    });

    test('something came in between: both are kept, and it asks', () async {
      await phone.write([note('a', {'text': 'start'})]);
      await level([phone, surface], box);
      final knowing = {...phone.records.seen};
      await phone.writeOn(note('a', {'text': 'here'}), knowing: knowing);
      await surface.write([note('a', {'text': 'there'})]);
      await sync(surface, box);
      await sync(phone, box);
      await phone.writeOn(note('a', {'text': 'here, on'}), knowing: knowing);
      await level([phone, surface], box);
      expect(phone.records.conflicts.single.choices.map((c) => c.value).toSet(), {'here, on', 'there'});
    });
  });

  test('three devices, bad connections, restarts and a wiped server always end the same', () async {
    final clock = Stopwatch()..start();
    var runs = 0;
    for (var seed = 0; seed < 25 && clock.elapsed.inSeconds < 25; seed++, runs++) {
      final r = Random(seed), box = TestBox()..trouble = Random(seed + 1000);
      final names = ['p$seed', 's$seed', 't$seed'];
      final v = [for (final n in names) await open(n)];
      final written = <String>{};
      for (var step = 0; step < 60; step++) {
        final i = r.nextInt(3);
        switch (r.nextInt(10)) {
          case < 5 when r.nextInt(3) == 0:
            // Words that are still being written: a few pauses, one after another.
            final id = '${r.nextInt(6)}';
            for (var n = 0; n < 1 + r.nextInt(4); n++) {
              await v[i].writeOn(note(id, {'text': 'on $seed-$step-$n'}));
            }
          case < 5:
            final word = '$seed-$step', id = '${r.nextInt(6)}';
            await v[i].write([
              r.nextInt(6) == 0 ? note(id, {'gone': true}) : note(id, {['title', 'text'][r.nextInt(2)]: word}),
              if (r.nextBool()) (kind: 'bookmark', id: '${r.nextInt(2)}', fields: {'title': word}),
            ]);
            written.add(word);
          case < 9:
            try {
              await sync(v[i], box);
            } on Dropped {
              // As a real one would: next time.
            }
          default:
            if (r.nextInt(8) == 0) box.wipe();
            await v[i].close();
            v[i] = await open(names[i]);
        }
      }
      box.trouble = null;
      await level(v, box);
      expect(v.map((x) => x.records.digest).toSet().length, 1, reason: 'seed $seed');
      expect(v.map((x) => canonical(x.records.seen)).toSet().length, 1);
      for (final x in v) {
        expect(x.records.waiting, isEmpty);
        expect(x.records.clashes, isEmpty);
        for (final c in [...x.records.conflicts]) {
          expect(c.choices.length, greaterThan(1));
        }
      }
      // Answer every question on one device; nobody is left with any.
      while (v[0].records.conflicts.isNotEmpty) {
        final c = v[0].records.conflicts.first;
        await v[0].settle(c, c.choices[r.nextInt(c.choices.length)].value is bool ? true : c.field == 'gone' ? false : c.choices.first.value);
      }
      await level(v, box);
      expect(v.expand((x) => x.records.conflicts), isEmpty);
      expect(v.map((x) => x.records.digest).toSet().length, 1);
      for (final x in v) {
        await x.close();
      }
    }
    expect(runs, greaterThanOrEqualTo(10));
  }, timeout: const Timeout(Duration(minutes: 2)));

  group('backups from JW Library', () {
    setUp(pair);
    tearDown(() async {
      await phone.close();
      await surface.close();
    });
    DateTime day(int d) => DateTime.utc(2027, 1, d);
    Holding notes(Map<String, String> m) => {for (final e in m.entries) 'note/${e.key}': {'text': e.value}};
    List<String> ids(Vault v) => v.records.of('note').map((r) => r.id).toList()..sort();

    test('gone from the same device is deleted; only on another device is not', () async {
      await takeIn(phone, source: 'jw', made: day(1), holding: notes({'a': '1', 'b': '2'}));
      await takeIn(surface, source: 'jw', made: day(1), holding: notes({'b': '2', 'c': '3'}));
      await level([phone, surface], box);
      expect(ids(phone), ['a', 'b', 'c']);
      expect(phone.records.conflicts, isEmpty); // the same note twice is no conflict
      final i = await takeIn(phone, source: 'jw', made: day(2), holding: notes({'a': '1'}));
      expect(i.missing, ['note/b']);
      await level([phone, surface], box);
      expect(ids(surface), ['a', 'c']);
    });

    test('a device that still has a deleted note does not bring it back, but an edit to it asks', () async {
      await takeIn(phone, source: 'jw', made: day(1), holding: notes({'a': '1', 'b': '2'}));
      await takeIn(phone, source: 'jw', made: day(2), holding: notes({}));
      await level([phone, surface], box);
      await takeIn(surface, source: 'jw', made: day(3), holding: notes({'a': '1', 'b': 'edited'}));
      await level([phone, surface], box);
      for (final v in [phone, surface]) {
        expect(v.records['note/a']!.gone, isTrue);
        expect(v.records.conflicts.single.record.id, 'b');
      }
    });

    test('one backup in two Arks: old words don\'t come back over newer ones, and nobody is asked', () async {
      final box = TestBox();
      await takeIn(phone, source: 'jw', made: day(1), holding: notes({'a': 'old'}));
      await level([phone, surface], box);
      await phone.write([note('a', {'text': 'new'})]);
      // The same file, in the other Ark, which has heard of nothing yet.
      await takeIn(surface, source: 'jw', made: day(1), holding: notes({'a': 'old'}), ours: false);
      await level([phone, surface], box);
      for (final v in [phone, surface]) {
        expect((v.records['note/a']!['text'], v.records.conflicts.length), ('new', 0));
      }
    });

    test('written in while it\'s asked about: it stays, with what was written', () async {
      final box = TestBox();
      await phone.write([note('a', {'text': '1', 'title': 't'})]);
      await level([phone, surface], box);
      await phone.write([note('a', {'gone': true})]);
      await surface.write([note('a', {'text': '2'})]);
      await level([phone, surface], box);
      expect(phone.records.conflicts.single.field, 'gone');
      await surface.write([note('a', {'text': '3'})]);
      await level([phone, surface], box);
      for (final v in [phone, surface]) {
        expect((v.records['note/a']!.gone, v.records['note/a']!['text'], v.records.conflicts.length), (false, '3', 0));
      }
      // The same for words that are still being written.
      await phone.write([note('a', {'gone': true})]);
      await surface.write([note('a', {'text': '4'})]);
      await level([phone, surface], box);
      await surface.writeOn(note('a', {'text': '5'}));
      await surface.settled();
      await level([phone, surface], box);
      expect((phone.records['note/a']!.gone, phone.records['note/a']!['text']), (false, '5'));
    });

    test('kept after all: it has its tags, and the deleted words aren\'t a choice', () async {
      final box = TestBox(), tagged = {...notes({'a': '1', 'b': '1'}), 'tag/T': {'on': true}, 'tagged/a|T': {'on': true}};
      await takeIn(phone, source: 'jw', made: day(1), holding: tagged);
      await level([phone, surface], box);
      await takeIn(phone, source: 'jw', made: day(2), holding: {...notes({'b': '1'}), 'tag/T': {'on': true}});
      await surface.write([note('a', {'text': '2'})]);
      await level([phone, surface], box);
      final c = phone.records.conflicts.single;
      expect(c.field, 'gone');
      await phone.settle(c, false);
      await level([phone, surface], box);
      for (final v in [phone, surface]) {
        expect((v.records['tagged/a|T']!.gone, v.records['note/a']!['text'], v.records.conflicts.length), (false, '2', 0));
      }
    });

    test('said again after it was deleted isn\'t an edit: deleted stays deleted', () async {
      final box = TestBox();
      await phone.write([note('a', {'text': '1'})]);
      await level([phone, surface], box);
      await phone.write([note('a', {'gone': true})]);
      await surface.write([note('a', {'text': '1'})]);
      await level([phone, surface], box);
      for (final v in [phone, surface]) {
        expect((v.records['note/a']!.gone, v.records.conflicts.length), (true, 0));
      }
    });

    test('moved on two devices: its verse goes with its chapter', () async {
      final box = TestBox();
      await phone.write([note('a', {'text': '1', 'place': 'x', 'block': [2, 1]})]);
      await level([phone, surface], box);
      phone.now = () => day(1);
      surface.now = () => day(2);
      await phone.write([note('a', {'place': 'y', 'block': [2, 7]})]);
      await surface.write([note('a', {'place': 'z', 'block': null})]);
      phone.now = () => day(3);
      await level([phone, surface], box);
      for (final v in [phone, surface]) {
        final r = v.records['note/a']!;
        expect((r['place'], r['block']), ('z', null));
      }
    });

    test('a tag taken off in JW Library and put on again there is on', () async {
      final on = {...notes({'a': '1'}), 'tag/T': {'on': true}, 'tagged/a|T': {'on': true}}, off = {...on}..remove('tagged/a|T');
      await takeIn(phone, source: 'jw', made: day(1), holding: on);
      await takeIn(phone, source: 'jw', made: day(2), holding: off);
      expect(phone.records['tagged/a|T']!.gone, isTrue);
      await takeIn(phone, source: 'jw', made: day(3), holding: on);
      expect(phone.records['tagged/a|T']!.gone, isFalse);
    });

    test('restored, and then all but the recoloured highlight of it deleted: deleted it is', () async {
      Map<String, Object?> mark(int c) => {'colour': c, 'place': 'w|0|0|||101||0', 'words': [[1, 7, 2, 4]]};
      await takeIn(phone, source: 'jw', made: day(1), holding: notes({'a': '1'}));
      await phone.write([note('b', {'text': 'ark'}), (kind: 'mark', id: 'm', fields: mark(1))]);
      await handed(phone, source: 'jw', holding: {...notes({'a': '1', 'b': 'ark'}), 'mark/m': mark(1)}, knowing: phone.records.seen);
      final i = await takeIn(phone, source: 'jw', made: day(2), holding: {...notes({'a': '1'}), 'mark/m': mark(5)});
      expect(i.missing, ['note/b']);
      expect((phone.records['note/b']!.gone, phone.records['mark/m']!['colour'], phone.records.conflicts.length), (true, 5, 0));
    });

    test('a backup from a clock that was months ahead doesn\'t shut out the next ones', () async {
      phone.now = () => day(3);
      await takeIn(phone, source: 'jw', made: DateTime.utc(2027, 9), holding: notes({'a': '1'}));
      expect((await takeIn(phone, source: 'jw', made: day(2), holding: notes({'a': '2'}))).result, IntakeResult.done);
      expect(phone.records['note/a']!['text'], '2');
      expect((await takeIn(phone, source: 'jw', made: day(1), holding: notes({'a': '1'}))).result, IntakeResult.older);
    });

    test('stopped while a backup comes in: nothing of it is there, and it can come again', () async {
      await takeIn(phone, source: 'jw', made: day(1), holding: notes({'a': '1'}));
      await expectLater(takeIn(phone, source: 'jw', made: day(2), holding: notes({'a': '2'}), also: () => throw Dropped()), throwsA(isA<Dropped>()));
      expect(phone.records['note/a']!['text'], '1');
      final i = await takeIn(phone, source: 'jw', made: day(2), holding: notes({'a': '2'}), also: () async => {'sources': {'jw': 1}});
      expect((i.result, phone.records['note/a']!['text'], '${phone.local('sources')}'), (IntakeResult.done, '2', '{jw: 1}'));
    });

    test('an older backup changes nothing', () async {
      await takeIn(phone, source: 'jw', made: day(5), holding: notes({'a': '1'}));
      final i = await takeIn(phone, source: 'jw', made: day(4), holding: notes({'b': '1'}));
      expect(i.result, IntakeResult.older);
      expect(ids(phone), ['a']);
    });

    test('lots missing at once asks first', () async {
      final many = {for (var i = 0; i < 40; i++) '$i': '$i'};
      await takeIn(phone, source: 'jw', made: day(1), holding: notes(many));
      final i = await takeIn(phone, source: 'jw', made: day(2), holding: notes({'1': '1'}));
      expect((i.result, i.missing.length, ids(phone).length), (IntakeResult.askFirst, 39, 40));
      await takeIn(phone, source: 'jw', made: day(2), holding: notes({'1': '1'}), sure: true);
      expect(ids(phone), ['1']);
    });

    test('an edit in Ark and one in JW Library that had not heard of it: asks. After a restore: just an edit', () async {
      await takeIn(phone, source: 'jw', made: day(1), holding: notes({'a': '1'}));
      await phone.write([note('a', {'text': 'ark'})]);
      await takeIn(phone, source: 'jw', made: day(2), holding: notes({'a': 'jw'}));
      await phone.settle(phone.records.conflicts.single, 'settled');
      await handed(phone, source: 'jw', holding: notes({'a': 'settled', 'b': 'from Ark'}), knowing: phone.records.seen);
      await takeIn(phone, source: 'jw', made: day(4), holding: notes({'a': 'settled, then more', 'b': 'from Ark'}));
      expect(phone.records.conflicts, isEmpty);
      expect(phone.records['note/a']!['text'], 'settled, then more');
    });

    test('a file that was made but never restored teaches that device nothing', () async {
      await takeIn(phone, source: 'jw', made: day(1), holding: notes({'a': '1', 'b': '2'}));
      await phone.write([note('c', {'text': 'ark'}), note('a', {'text': 'ark'})]);
      await handed(phone, source: 'jw', holding: notes({'a': 'ark', 'b': '2', 'c': 'ark'}), knowing: phone.records.seen);
      final i = await takeIn(phone, source: 'jw', made: day(2), holding: notes({'a': '1', 'b': '2, more'}));
      expect(i.missing, isEmpty);
      expect(ids(phone), ['a', 'b', 'c']);
      expect(phone.records['note/a']!['text'], 'ark');
    });

    test('deleted after a restore is deleted', () async {
      await takeIn(phone, source: 'jw', made: day(1), holding: notes({'a': '1', 'b': '2'}));
      await phone.write([note('c', {'text': 'ark'}), note('d', {'text': 'ark'})]);
      await handed(phone, source: 'jw', holding: notes({'a': '1', 'b': '2', 'c': 'ark', 'd': 'ark'}), knowing: phone.records.seen);
      final i = await takeIn(phone, source: 'jw', made: day(2), holding: notes({'a': '1', 'b': '2', 'd': 'ark'}));
      expect(i.missing, ['note/c']);
      expect(ids(phone), ['a', 'b', 'd']);
    });

    test('two JW Libraries with the very same in them: once in Ark, and it says so', () async {
      final all = {...notes({'a': '1', 'b': '2'}), 'mark/m': {'colour': 1}, 'place/p': {'title': 'A place'}};
      final first = await takeIn(phone, source: 'jw', made: day(1), holding: all);
      expect((first.added, first.notes, first.marks, first.same), (3, 2, 1, 0));
      // The other device had its own first, before they met.
      expect((await takeIn(surface, source: 'jw2', made: day(1), holding: all)).added, 3);
      final box = TestBox();
      for (var i = 0; i < 2; i++) {
        await sync(phone, box);
        await sync(surface, box);
      }
      expect(ids(phone), ['a', 'b']);
      expect(ids(surface), ['a', 'b']);
      expect(phone.records.of('mark'), hasLength(1));
      // And a third, once Ark has it all.
      final third = await takeIn(phone, source: 'jw3', made: day(1), holding: {...all, ...notes({'c': '3', 'a': 'other'})});
      expect((third.added, third.notes, third.changed, third.same), (1, 1, 1, 2));
    });

    test('a JW Library that still has a highlight\'s old words doesn\'t bring them back', () async {
      Map<String, Object?> mark(List<int> w) => {'colour': 1, 'place': 'w|0|0|||101||0', 'words': [[1, 7, ...w]]};
      final id = 'm', old = mark([12, 14]);
      await phone.write([(kind: 'mark', id: id, fields: old), (kind: 'mark', id: id, fields: {'words': [[1, 7, 10, 12]], 'resized': true, 'count': 2})]);
      await takeIn(phone, source: 'jw', made: day(1), holding: {'mark/m': {...old, 'colour': 3}});
      expect(phone.records['mark/m']!['words'], [[1, 7, 10, 12]]);
      expect(phone.records.conflicts.where((c) => c.field == 'words'), isEmpty);
      // Words that were really changed there do come in.
      await takeIn(phone, source: 'jw', made: day(2), holding: {'mark/m': mark([2, 4])});
      expect(phone.records.conflicts.any((c) => c.field == 'words') || canonical(phone.records['mark/m']!['words']) == '[[1,7,2,4]]', isTrue);
    });

    test('a note edited in Ark is not undone by an unchanged backup', () async {
      await takeIn(phone, source: 'jw', made: day(1), holding: notes({'a': '1'}));
      await phone.write([note('a', {'text': 'ark'})]);
      final i = await takeIn(phone, source: 'jw', made: day(2), holding: notes({'a': '1'}));
      expect((i.changed, i.added), (0, 0));
      expect(phone.records['note/a']!['text'], 'ark');
    });

    test('back after being deleted is reported', () async {
      await takeIn(phone, source: 'jw', made: day(1), holding: notes({'a': '1', 'b': '2'}));
      await takeIn(phone, source: 'jw', made: day(2), holding: notes({'b': '2'}));
      final i = await takeIn(phone, source: 'jw', made: day(3), holding: notes({'a': '1', 'b': '2'}));
      expect(i.cameBack, ['note/a']);
      expect(ids(phone), ['b']);
    });
  });
}
