import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ark/ark.dart';
import 'package:ark/clouds.dart';
import 'package:ark/player.dart';
import 'package:ark/reader/shelf.dart';
import 'package:ark/vault/relay.dart';
import 'package:ark/vault/sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

/// A box as the Worker keeps it, two letters to an answer.
class TestStore implements Store {
  final letters = <int, Uint8List>{};
  int newest = 0, asked = 0;
  String epoch = 'one';

  /// An older Worker can't let go, and a line that drops after so many.
  bool clears = true, full = false;
  int? drops;

  /// Room for so many letters more.
  int? left;
  void _line() {
    asked++;
    if (drops case final n?) {
      if (n == 0) throw const SocketException('down');
      drops = n - 1;
    }
  }

  @override
  Future<Letters> after(int number) async {
    _line();
    return (epoch: epoch, newest: newest, letters: [for (final n in (letters.keys.where((n) => n > number).toList()..sort()).take(2)) (number: n, sealed: letters[n]!)]);
  }

  @override
  Future<({String epoch, int newest})> post(List<Uint8List> sealed) async {
    _line();
    if (full || left == 0) throw const Refused(507);
    if (left case final n?) left = n - 1;
    for (final l in sealed) {
      letters[++newest] = l;
    }
    return (epoch: epoch, newest: newest);
  }

  @override
  Future<bool> clear(List<int> numbers) async {
    _line();
    if (clears) numbers.forEach(letters.remove);
    return clears;
  }
}

void main() {
  late Directory dir;
  late TestStore box;
  final keys = <String, TestKeys>{};
  late Ark a, b;
  final r = Random(1), talk = Uint8List.fromList([for (var i = 0; i < 2100000; i++) r.nextInt(256)]);
  Future<Ark> other(String name) async => Ark(folder: '${dir.path}/$name', keys: keys[name] ??= TestKeys(), native: TestNative(), sound: TestSound(), host: 'http://127.0.0.1:9')..clouds.open = (_) async => box;
  // What the mailbox would do, without one.
  Future<void> level() async {
    await b.vault.receive(a.vault.records.since(b.vault.records.seen));
    await a.vault.receive(b.vault.records.since(a.vault.records.seen));
  }

  Future<void> until(bool Function() done) async {
    for (var i = 0; !done() && i < 400; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('ark');
    keys.clear();
    box = TestStore();
    a = await other('a');
    b = await other('b');
    await a.start();
    await a.create();
    await a.addAudio(talk, 'Practice', 'm4a', length: const Duration(minutes: 3));
    await b.start();
    expect(await b.useKey(a.recoveryKey), isNull);
    await b.setSync(false);
    await level();
  });
  tearDown(() async {
    await a.close();
    await b.close();
    clear(dir);
  });

  test('nothing goes up by itself; put there, it plays on the other device, and can be taken out', () async {
    final c = a.clips.single, there = b.clips.single;
    expect(box.asked, 0);
    expect(b.clouds.where(there), Whereabouts.elsewhere);
    expect(await b.playClip(there), contains('Put it in the cloud'));
    expect(await a.clouds.put(c), isNull);
    await until(() => a.clouds.has(c.id) && !a.clouds.waits(c.id));
    expect(box.letters.length, 3);
    await level();
    expect(b.clouds.where(there), Whereabouts.cloud);
    expect(await b.playClip(there), isNull);
    expect((b.player.sound as TestSound).did, ['play ${talk.length} audio/mp4']);
    expect(await b.vault.file(there.file), talk);
    // Off this device again, and back.
    await b.clouds.leave(there);
    expect(b.clouds.where(there), Whereabouts.cloud);
    // Out of the cloud from a device that hasn't got it: it's brought first.
    expect(await b.clouds.out(there), isNull);
    expect(b.vault.holds(there.file), isTrue);
    expect(box.letters, isEmpty);
    await level();
    expect(a.clouds.where(c), Whereabouts.here);
    expect(a.clouds.used, 0);
  });

  test('a line that drops: it goes on where it stopped, both ways', () async {
    final c = a.clips.single;
    box.drops = 2;
    await a.clouds.put(c);
    await until(() => a.clouds.trouble.isNotEmpty);
    expect((a.clouds.waits(c.id), a.clouds.has(c.id)), (true, false));
    box.drops = null;
    await until(() => a.clouds.going.isEmpty);
    await a.clouds.go();
    expect(a.clouds.has(c.id), isTrue);
    expect(box.letters.length, 3, reason: 'none of it twice');
    await level();
    box.drops = 1;
    expect(await b.clouds.fetch(b.clips.single), contains('No connection'));
    box.drops = null;
    box.asked = 0;
    expect(await b.clouds.fetch(b.clips.single), isNull);
    expect(box.asked, 1, reason: 'two of three were there');
    expect(await b.vault.file(c.file), talk);
  });

  test('changed his mind, a full cloud, and one that was emptied', () async {
    final c = a.clips.single;
    box.full = true;
    await a.clouds.put(c);
    await until(() => a.clouds.trouble[c.id] == 'The cloud is full');
    await until(() => a.clouds.going.isEmpty);
    await a.clouds.cancel(c.id);
    expect((a.clouds.waits(c.id), a.clouds.has(c.id)), (false, false));
    box.full = false;
    await a.clouds.put(c);
    await until(() => a.clouds.has(c.id));
    await level();
    box
      ..letters.clear()
      ..epoch = 'two';
    expect(await b.clouds.fetch(b.clips.single), contains('Put it there again'));
    expect(b.vault.holds(c.file), isFalse);
    // Taken out and put there once more, it's whole again.
    expect(await a.clouds.out(c), isNull);
    await a.clouds.put(c);
    await until(() => a.clouds.has(c.id) && !a.clouds.waits(c.id));
    await level();
    expect(await b.clouds.fetch(b.clips.single), isNull);
  });

  test('a Worker that can\'t let go yet: it lies there sealed, and is cleared later', () async {
    final c = a.clips.single;
    box.clears = false;
    await a.clouds.put(c);
    await until(() => a.clouds.has(c.id));
    await a.clouds.out(c);
    expect((a.clouds.has(c.id), box.letters.length, a.clouds.used > 0), (false, 3, true));
    // Put back at once, without sending it again.
    expect(await a.clouds.put(c), isNull);
    expect((a.clouds.has(c.id), box.letters.length), (true, 3));
    await a.delete('audio', c.id);
    await a.eraseAudio(a.bin.single.record);
    expect((a.vault.holds(c.file), box.letters.length), (false, 3));
    box.clears = true;
    await a.clouds.tidy();
    expect((box.letters.length, a.clouds.used), (0, 0));
  });

  test('a full cloud: a smaller one still goes up, and nothing is tried over and over', () async {
    final big = a.clips.single, small = Uint8List.fromList([for (var i = 0; i < 400000; i++) i * 7 & 255]);
    await a.addAudio(small, 'Short', 'm4a');
    final short = a.clips.firstWhere((c) => c.id != big.id);
    box.left = 1;
    await a.clouds.put(big);
    await a.clouds.put(short);
    await until(() => a.clouds.trouble[big.id] == 'The cloud is full');
    final asked = box.asked;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(box.asked, asked);
    expect((a.clouds.waits(big.id), a.clouds.has(big.id)), (true, false));
    // Once there's room it goes by itself.
    box.left = null;
    await a.clouds.go();
    expect(a.clouds.has(big.id), isTrue);
    await until(() => a.clouds.has(short.id));
  });

  test('asked for without a connection: all of them come by themselves later, also after Ark was closed', () async {
    final more = [for (var n = 0; n < 4; n++) Uint8List.fromList([for (var i = 0; i < 1200000; i++) i * (n + 3) & 255])];
    for (final m in more) {
      await a.addAudio(m, 'Talk', 'm4a');
    }
    for (final c in a.clips) {
      await a.clouds.put(c);
    }
    await until(() => a.clips.every((c) => a.clouds.has(c.id) && !a.clouds.waits(c.id)));
    await level();
    box
      ..asked = 0
      ..drops = 0;
    final said = await Future.wait([for (final c in b.clips) b.clouds.fetch(c)]);
    expect(said, everyElement(contains('It comes once there is one')));
    expect(box.asked, lessThanOrEqualTo(3), reason: 'not every one of them finds out for itself');
    await b.close();
    box.drops = null;
    b = await other('b');
    await b.start();
    await until(() => b.clips.every((c) => b.vault.holds(c.file)));
    // Its pieces go right after it's kept whole.
    await until(() => Directory('${dir.path}/b/coming').listSync().isEmpty);
  });

  test('a folder of his choice gets pictures and recordings, and never a file of his own', () async {
    final away = Directory('${dir.path}/away')..createSync();
    await a.addOwn('A letter.txt', Uint8List.fromList(utf8.encode('The lighthouse keeper counted seven ships before the morning fog came in.')));
    await a.sayings;
    final mine = a.own.single.file, words = a.vault.local('own words 1 $mine')! as String;
    final loose = await a.vault.keepFile([1, 2, 3]); // stored, and not known to be anything yet
    // As an older Ark left it there.
    Directory('${away.path}/files').createSync();
    File('${away.path}/files/$mine').writeAsBytesSync([1]);
    await a.choose('copies folder', away.path);
    await a.copies.make();
    expect(a.copies.wrong, '');
    final there = {for (final f in Directory('${away.path}/files').listSync()) f.uri.pathSegments.last};
    expect(there, {a.clips.single.file});
    expect(there, isNot(anyOf(contains(mine), contains(words), contains(loose))));
  });

  test('his files as an older Ark kept them are all still there, and adding many writes each once', () async {
    Uint8List words(int i) => Uint8List.fromList(utf8.encode('Made-up words number $i'));
    for (var i = 0; i < 3; i++) {
      await a.addOwn('Old $i.txt', words(i));
    }
    // One list, before 0.15.4.
    await a.vault.write(const [], local: {for (final f in a.own) 'own file ${f.key}': null, 'own files': [for (final f in a.own) f.toJson()]});
    await a.close();
    a = await other('a');
    await a.start();
    expect(a.own, hasLength(3));
    await a.addOwn('New.txt', words(7));
    await a.dropOwn(a.own.firstWhere((f) => f.name == 'Old 1'));
    await a.close();
    a = await other('a');
    await a.start();
    expect(a.own.map((o) => o.name), unorderedEquals(['Old 0', 'Old 2', 'New']));
    expect(a.vault.local('own files'), isEmpty);
    // The fortieth costs about what the first did.
    final file = File('${dir.path}/a/ark.vault');
    Future<int> cost(int i) async {
      final had = file.lengthSync();
      await a.addOwn('More $i.txt', words(100 + i));
      return file.lengthSync() - had;
    }

    final first = await cost(0);
    for (var i = 1; i < 39; i++) {
      await cost(i);
    }
    expect(await cost(39), lessThan(first * 2));
  });

  test('two piles of files at once: none is lost from the library', () async {
    Uint8List words(int i) => Uint8List.fromList(utf8.encode('Made-up words number $i'));
    await Future.wait([for (var i = 0; i < 8; i++) a.addOwn('File $i.txt', words(i))]);
    expect(a.own.map((o) => o.name), unorderedEquals([for (var i = 0; i < 8; i++) 'File $i']));
    await Future.wait([a.dropOwn(a.own.first), a.addOwn('More.txt', words(9))]);
    expect(a.own, hasLength(8));
  });

  test('several put there at once: every one is remembered', () async {
    for (var n = 0; n < 5; n++) {
      await a.addAudio(Uint8List.fromList([for (var i = 0; i < 3000; i++) i * (n + 3) & 255]), 'Talk', 'm4a');
    }
    a.clouds.resting = true; // nothing goes up meanwhile
    await Future.wait([for (final c in a.clips) a.clouds.put(c)]);
    expect((a.vault.local('cloud up')! as Map).keys, unorderedEquals([for (final c in a.clips) c.id]));
  });

  test('words of a file of his own are read once, not at every start, and go with it', () async {
    await a.addOwn('A letter.txt', Uint8List.fromList(utf8.encode('The lighthouse keeper counted seven ships before the morning fog came in.')));
    Future<int> found() async => (await a.shelf.told('lighthouse keeper counted seven ships').last).length;
    await a.sayings;
    expect(await found(), 1);
    final f = a.own.single, held = a.vault.local('own words 1 ${f.file}')! as String;
    expect(await a.vault.hasFile(held), isTrue);
    await a.close();
    a = await other('a');
    await a.start();
    var read = 0;
    a.shelf.ownBytes = (f) {
      read++;
      return a.vault.file(f);
    };
    await a.sayings;
    expect((await found(), read), (1, 0));
    // The file goes, and its words with it.
    await a.dropOwn(a.own.single);
    expect(await a.vault.hasFile(held), isFalse);
    expect(a.vault.locals('own words'), isEmpty);
    expect(await found(), 0);
  });

  test('in a pocket no other one is begun', () async {
    await a.clouds.put(a.clips.single);
    await until(() => a.clouds.has(a.clips.single.id) && !a.clouds.waits(a.clips.single.id));
    await level();
    b.clouds.resting = true;
    final coming = b.clouds.fetch(b.clips.single);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(b.vault.holds(b.clips.single.file), isFalse);
    b.clouds.resting = false;
    expect(await coming, isNull);
  });

  testWidgets('a study with a recording that isn\'t here stays calm', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false);
    ark.clouds.open = (_) async => box;
    await t.runAsync(() async {
      final file = await ark.vault.keepFile(talk);
      await ark.vault.dropFile(file);
      await ark.save([
        (kind: 'audio', id: 'far', fields: {'title': 'Practice', 'type': 'm4a', 'file': file, 'on': 'another', 'size': talk.length, 'ms': 90000, 'made': '2027-01-01T00:00:00Z'}),
      ]);
    });
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: ClipCard(id: 'far')))).ignore();
    await settle(t);
    expect(find.textContaining('Only on'), findsOneWidget);
    expect(find.byType(SeekWave), findsNothing);
    await t.tap(find.byTooltip('Where Practice is'));
    await settle(t);
    expect(find.textContaining('Put it in the cloud there'), findsOneWidget);
    expect(ark.player.id, isNull);
    expect(t.takeException(), isNull);
  });
}
