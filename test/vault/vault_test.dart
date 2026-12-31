import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:ark/vault/keys.dart';
import 'package:ark/vault/vault.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  final secret = Secret(List.generate(20, (i) => i * 7));
  setUp(() => dir = Directory.systemTemp.createTempSync('ark'));
  tearDown(() => dir.deleteSync(recursive: true));
  String path() => '${dir.path}/ark.vault';
  Future<Vault> open([Secret? s]) => Vault.open(path(), s ?? secret, device: 'phone');
  Edit note(String id, String text) => (kind: 'note', id: id, fields: {'text': text});

  test('recovery key: reads back, forgives O and l, catches every single typo', () {
    final s = Secret.fresh(), k = s.recoveryKey;
    expect(k, matches(RegExp(r'^([0-9A-Z]{4}-){8}[0-9A-Z]{4}$')));
    expect(Secret.parse(k.toLowerCase().replaceAll('-', ' '))!.bytes, s.bytes);
    expect(Secret.parse(k.replaceAll('0', 'O').replaceAll('1', 'l'))!.bytes, s.bytes);
    expect(Secret.parse(k.substring(1)), isNull);
    final typo = secret.recoveryKey;
    for (var i = 0; i < typo.length; i++) {
      if (typo[i] == '-') continue;
      final other = typo[i] == '7' ? '8' : '7';
      expect(Secret.parse(typo.replaceRange(i, i + 1, other)), isNull, reason: 'typo at $i');
    }
  });

  test('what is saved is there after reopening, and unreadable on the disk', () async {
    var v = await open();
    await v.write([note('a', 'the quiet sentence'), note('b', 'second')]);
    await v.write([(kind: 'note', id: 'b', fields: {'gone': true})], local: {'x': 1});
    final file = await v.keepFile(utf8.encode('a recording of the quiet sentence'));
    final digest = v.records.digest;
    await v.close();
    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      expect(latin1.decode(f.readAsBytesSync()), isNot(contains('quiet')));
    }
    v = await open();
    expect(v.records.of('note').single['text'], 'the quiet sentence');
    expect(v.records.digest, digest);
    expect(v.local('x'), 1);
    expect(utf8.decode(await v.file(file)), 'a recording of the quiet sentence');
    await v.close();
  });

  test('another key opens nothing and changes nothing', () async {
    await (await open()).close();
    final before = File(path()).readAsBytesSync();
    await expectLater(open(Secret.fresh()), throwsA(isA<VaultError>()));
    expect(File(path()).readAsBytesSync(), before);
  });

  test('a save cut off at any byte loses only itself, and keeps the scraps', () async {
    var v = await open();
    await v.write([note('a', 'kept')]);
    final safe = File(path()).lengthSync();
    await v.write([note('b', 'cut')]);
    await v.close();
    final all = File(path()).readAsBytesSync();
    for (var cut = safe; cut < all.length; cut++) {
      File(path()).writeAsBytesSync(all.sublist(0, cut));
      v = await open();
      expect(v.records.of('note').map((r) => r.id), ['a'], reason: 'cut at $cut');
      expect(v.cutShort, cut - safe);
      if (cut == safe + 9) {
        await v.write([note('c', 'after')]);
        await v.close();
        v = await open();
        expect(v.records.of('note').map((r) => r.id), ['a', 'c']);
      }
      await v.close();
    }
    expect(dir.listSync().where((f) => f.path.contains('.cut-')), isNotEmpty);
  });

  test('damage in the middle is refused, not skipped', () async {
    final v = await open();
    await v.write([note('a', 'one')]);
    final middle = File(path()).lengthSync() - 10;
    await v.write([note('b', 'two')]);
    await v.close();
    final all = File(path()).readAsBytesSync();
    all[middle] ^= 1;
    File(path()).writeAsBytesSync(all);
    await expectLater(open(), throwsA(isA<VaultError>()));
    expect(File(path()).readAsBytesSync(), all);
  });

  test('a vault of many saves, opened on several cores, is judged just as strictly', () async {
    var v = await open();
    final ends = <int>[];
    for (var i = 0; i < 400; i++) {
      await v.write([note('n${i % 90}', 'words $i')], local: {'x': i});
      ends.add(File(path()).lengthSync());
    }
    final digest = v.records.digest;
    await v.close();
    final all = File(path()).readAsBytesSync();
    v = await open();
    expect((v.records.digest, v.local('x'), v.cutShort), (digest, 399, 0));
    await v.write([note('more', 'after')]);
    await v.close();
    v = await open();
    expect(v.records['note/more']!['text'], 'after');
    await v.close();

    // Cut off in the last save, by a few bytes and nearly whole.
    for (final cut in [ends[398] + 3, ends[398] + 30, all.length - 1]) {
      File(path()).writeAsBytesSync(all.sublist(0, cut));
      v = await open();
      expect((v.local('x'), v.cutShort), (398, cut - ends[398]));
      await v.close();
    }
    // Damage anywhere else, or another key: refused, and nothing is changed.
    for (final at in [ends[0] - 5, ends[99] - 5, ends[100] + 6, ends[250] - 20, ends[397] - 1]) {
      final bad = [...all]..[at] ^= 1;
      File(path()).writeAsBytesSync(bad);
      await expectLater(open(), throwsA(isA<VaultError>()), reason: 'at $at');
      expect(File(path()).readAsBytesSync(), bad);
    }
    File(path()).writeAsBytesSync(all);
    await expectLater(open(Secret.fresh()), throwsA(isA<VaultError>()));
    expect(File(path()).readAsBytesSync(), all);
  });

  test('a stored file that was tampered with is refused', () async {
    final v = await open(), name = await v.keepFile([1, 2, 3]);
    final f = File('${path()}.files/$name'), bytes = f.readAsBytesSync();
    bytes[bytes.length ~/ 2] ^= 1;
    f.writeAsBytesSync(bytes);
    await expectLater(v.file(name), throwsA(isA<VaultError>()));
    await v.close();
  });

  test('saves asked for at once all land, in order', () async {
    var v = await open();
    await Future.wait([for (var i = 0; i < 30; i++) v.write([note('$i', '$i')])]);
    await v.close();
    v = await open();
    expect(v.records.of('note').length, 30);
    expect(v.records.seen, {'phone': 30});
    await v.close();
  });

  test('a big library opens quickly enough', () async {
    var v = await open();
    final r = Random(1);
    String text() => [for (var i = 0; i < 45; i++) String.fromCharCodes([for (var j = 0; j < 5; j++) 97 + r.nextInt(26)])].join(' ');
    for (var i = 0; i < 10; i++) {
      await v.write([for (var j = 0; j < 2000; j++) note('$i-$j', text())]);
    }
    await v.close();
    final clock = Stopwatch()..start();
    v = await open();
    expect(v.records.of('note').length, 20000);
    // ignore: avoid_print
    print('20,000 notes: ${File(path()).lengthSync() ~/ 1024} KB, opened in ${clock.elapsedMilliseconds} ms');
    expect(clock.elapsedMilliseconds, lessThan(15000));
    await v.close();
  });
}
