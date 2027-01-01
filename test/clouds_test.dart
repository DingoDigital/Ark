import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:ark/ark.dart';
import 'package:ark/clouds.dart';
import 'package:ark/player.dart';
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
    if (full) throw const Refused(507);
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
  late Ark a, b;
  final r = Random(1), talk = Uint8List.fromList([for (var i = 0; i < 2100000; i++) r.nextInt(256)]);
  Future<Ark> other(String name) async => Ark(folder: '${dir.path}/$name', keys: TestKeys(), native: TestNative(), sound: TestSound(), host: 'http://127.0.0.1:9')..clouds.open = (_) async => box;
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
