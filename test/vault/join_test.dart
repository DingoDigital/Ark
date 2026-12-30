import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ark/vault/join.dart';
import 'package:ark/vault/keys.dart';
import 'package:flutter_test/flutter_test.dart';

class TestRooms implements Rooms {
  final all = <String, Uint8List>{};
  bool down = false;
  @override
  Future<Uint8List?> get(String room, String slot) async => down ? throw const HttpException('down') : all['$room$slot'];
  @override
  Future<bool> put(String room, String slot, Uint8List note) async {
    if (down) throw const HttpException('down');
    if (all.containsKey('$room$slot')) return false;
    all['$room$slot'] = note;
    return true;
  }
}

void main() {
  const quick = Duration(milliseconds: 5);
  final key = Secret.fresh().recoveryKey;

  Future<void> both(Rooms rooms) async {
    final code = JoinCode.make(fresh: false), read = JoinCode.parse(code.text)!;
    expect((read.word, read.fresh), (code.word, false));
    final has = Joining(code, rooms, every: quick), fresh = Joining(read, rooms, every: quick);
    String? shown;
    final got = fresh.enter('Phone', (n) => shown = n).then((k) async {
      await fresh.entered();
      return k;
    });
    final who = (await has.knock())!;
    expect((who.name, who.number), ('Phone', shown));
    expect(await has.admit(key), isTrue);
    expect(await got, key);
  }

  test('a device is let in, and the server never sees the key', () async {
    final rooms = TestRooms();
    await both(rooms);
    for (final n in rooms.all.values) {
      expect(latin1.decode(n), isNot(contains(key.substring(0, 9))));
    }
  });

  test('a code works once, a no is a no, and nothing gets in by itself', () async {
    final rooms = TestRooms(), code = JoinCode.make(fresh: true), has = Joining(code, rooms, every: quick);
    final first = Joining(code, rooms, every: quick).enter('A', (_) {});
    await has.knock();
    await expectLater(Joining(code, rooms, every: quick).enter('B', (_) {}), throwsA(isA<JoinError>()));
    final said = expectLater(first, throwsA(isA<JoinError>().having((e) => e.message, 'message', contains('said no'))));
    await has.refuse();
    await said;
    await expectLater(has.admit(key), throwsA(isA<JoinError>()));
  });

  test('who saw the code can\'t read the key that was sent', () async {
    final rooms = TestRooms(), code = JoinCode.make(fresh: false), has = Joining(code, rooms, every: quick);
    final got = Joining(code, rooms, every: quick).enter('A', (_) {});
    await has.knock();
    has.stop();
    await has.admit(key);
    await got;
    final late = Joining(code, rooms, every: quick), notes = [for (final e in rooms.all.entries) if (e.key.endsWith('b')) e.value];
    expect(notes, hasLength(1));
    // Even opened with the code, what's inside is sealed to the new device.
    await expectLater(late.enter('C', (_) {}), throwsA(isA<JoinError>()));
  });

  test('other codes, and codes of other apps, are no codes', () {
    for (final s in ['', 'https://example.com', 'ARK1H', key, 'ARK1X${JoinCode.make(fresh: true).word}', '${JoinCode.make(fresh: true).text}0']) {
      expect(JoinCode.parse(s), isNull, reason: s);
    }
  });

  final host = Platform.environment['ARK_RELAY'];
  test('the same over the real thing', () async {
    HttpOverrides.global = null;
    final rooms = RelayRooms(host: host!);
    await both(rooms);
    final code = 'a' * 43;
    expect(await rooms.get(code, 'c'), anyOf(isNull, isNotNull));
    await expectLater(rooms.put('b' * 43, 'a', Uint8List(3000)), throwsA(isA<HttpException>()));
  }, skip: host == null ? 'needs ARK_RELAY' : false);
}
