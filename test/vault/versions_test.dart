import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ark/ark.dart';
import 'package:ark/vault/change.dart';
import 'package:ark/vault/keys.dart';
import 'package:ark/vault/sync.dart';
import 'package:ark/vault/vault.dart';
import 'package:ark/version.dart';
import 'package:flutter_test/flutter_test.dart';

import '../try_ark.dart' show TestKeys;
import 'sync_test.dart' show TestBox;

/// The rules for Ark's version numbers, and that they hold: docs/SYNC.md.
/// `kept_0_13.json` is what 0.13.0 itself wrote, made-up through and through.
/// It never changes. If a test here fails after a change to how things are
/// kept, that's the sign that the middle number has to go up.
void main() {
  late Directory dir;
  final secret = Secret(List.generate(20, (i) => i)), old = jsonDecode(File('test/vault/kept_0_13.json').readAsStringSync()) as Map<String, Object?>;
  const next = arkFormat + 1;
  setUp(() => dir = Directory.systemTemp.createTempSync('ark'));
  tearDown(() => dir.deleteSync(recursive: true));
  Future<Vault> open(String name, {int format = arkFormat}) => Vault.open('${dir.path}/$name', secret, device: name, format: format);
  Future<Round> sync(Vault v, Mailbox b) => Sync(v, b, secret).round();
  Edit note(String id, String text) => (kind: 'note', id: id, fields: {'text': text});
  String? text(Vault v, String id) => v.records['note/$id']?['text'] as String?;
  List<String> beside() => [for (final f in dir.listSync()) f.uri.pathSegments.last]..sort();

  test('the numbers agree with each other', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('version: $appVersion+'));
    expect(formatIn(appVersion), arkFormat);
    expect((formatIn('Ark 0.14.2 (build 40)'), formatIn('Ark'), formatIn('')), (14, null, null));
  });

  test('what 0.13.0 kept is read the very same: its file, its backup, its letters', () async {
    File('${dir.path}/a').writeAsBytesSync(base64Decode(old['vault']! as String));
    final a = await open('a');
    expect([a.records.digest, a.records.seen], [old['digest'], old['seen']]);
    expect(a.local('choice letters'), 20.0);
    expect({for (final c in a.records.conflicts) '${c.record.key} ${c.field}'}, {'note/n text', 'answer/q gone'});
    expect((await Vault.readCopy(base64Decode(old['copy']! as String), secret)).digest, old['digest']);
    final box = TestBox()..box.addAll([for (final l in old['letters']! as List) base64Decode(l as String)]), b = await open('c');
    final r = await sync(b, box);
    expect((r.unreadable, r.newer, r.disagree, r.waiting), (0, null, false, 0));
    expect(b.records.digest, old['digest']);
    expect(await b.hasFile(old['picture']! as String), isTrue);
    await a.close();
    await b.close();
  });

  test('what 0.14.0 kept is read the very same: a note moved onto other words', () async {
    final kept = jsonDecode(File('test/vault/kept_0_14.json').readAsStringSync()) as Map<String, Object?>;
    File('${dir.path}/a').writeAsBytesSync(base64Decode(kept['vault']! as String));
    final a = await open('a'), box = TestBox()..box.addAll([for (final l in kept['letters']! as List) base64Decode(l as String)]), b = await open('b');
    final r = await sync(b, box);
    expect((r.unreadable, r.newer, r.disagree), (0, null, false));
    final held = await Vault.readCopy(base64Decode(kept['copy']! as String), secret);
    for (final records in [a.records, b.records, held]) {
      expect(records.digest, kept['digest']);
      expect((records['note/n']!['mark'], records['note/n']!['moved'], records['mark/old']!.gone), ('new', true, false));
    }
    await a.close();
    await b.close();
  });

  test('what 0.15.0 kept is read the very same: words being written, and daily reading', () async {
    final kept = jsonDecode(File('test/vault/kept_0_15.json').readAsStringSync()) as Map<String, Object?>;
    File('${dir.path}/a').writeAsBytesSync(base64Decode(kept['vault']! as String));
    File('${dir.path}/a.now').writeAsBytesSync(base64Decode(kept['now']! as String));
    final a = await open('a'), box = TestBox()..box.addAll([for (final l in kept['letters']! as List) base64Decode(l as String)]), b = await open('b');
    expect([a.records.digest, a.records.seen], [kept['digest'], kept['seen']]);
    expect((text(a, 'n'), a.tail?.id), ('Being written', 'n'));
    expect((await Vault.readCopy(base64Decode(kept['copy']! as String), secret)).digest, kept['digest']);
    for (final v in [b, a, b]) {
      final r = await sync(v, box);
      expect((r.unreadable, r.newer, r.disagree), (0, null, false));
    }
    for (final v in [a, b]) {
      expect(text(v, 'n'), 'Being written');
      expect([for (final f in ['0', '1', '2']) v.records['setting/read 2026-12-30']![f]], [true, true, true]);
      expect((v.records['setting/reading']!['amount'], v.records.digest), (3, kept['digest']));
      await v.close();
    }
  });

  test('who decides about what is as it was in 0.13', () {
    // Another rule here gives two versions two results: raise the middle number.
    expect({for (final e in rules.entries) e.key: e.value.name}, {
      'setting': 'latest', 'tagged': 'latest', 'place': 'latest', 'folder': 'latest', 'audio': 'latest', 'picture': 'latest', //
      'list': 'latest', 'listed': 'latest', 'media': 'latest', //
      'bookmark': 'primary', 'favourite': 'primary', 'tagOrder': 'primary', 'playlist': 'primary',
    });
  });

  test('an older Ark leaves a newer one\'s file and backup exactly as they are', () async {
    var v = await open('a');
    await v.write([note('n', 'Before')]);
    await v.close();
    final was = File('${dir.path}/a').readAsBytesSync();
    v = await open('a', format: next);
    expect(text(v, 'n'), 'Before');
    // The file as it was lies beside it.
    expect(beside(), ['a', 'a.before-$next']);
    expect(File('${dir.path}/a.before-$next').readAsBytesSync(), was);
    await v.write([note('n', 'After')]);
    final copy = await v.copy(away: true);
    await v.close();

    // Even with its end cut short, nothing is touched.
    for (final cut in [0, 5]) {
      final all = File('${dir.path}/a').readAsBytesSync(), now = all.sublist(0, all.length - cut);
      File('${dir.path}/a').writeAsBytesSync(now);
      await expectLater(open('a'), throwsA(isA<NewerArk>().having((e) => e.format, 'format', next)));
      expect(File('${dir.path}/a').readAsBytesSync(), now);
      expect(beside(), ['a', 'a.before-$next']);
      File('${dir.path}/a').writeAsBytesSync(all);
    }
    await expectLater(Vault.readCopy(copy, secret), throwsA(isA<NewerArk>()));
    expect((await Vault.readCopy(copy, secret, format: next))['note/n']!['text'], 'After');
    // The newer one opens it again without another copy.
    v = await open('a', format: next);
    expect(text(v, 'n'), 'After');
    await v.close();
    expect(beside(), ['a', 'a.before-$next']);
  });

  test('without room for that copy, nothing is raised', () async {
    var v = await open('a');
    await v.write([note('n', 'Before')]);
    await v.close();
    final was = File('${dir.path}/a').readAsBytesSync();
    Directory('${dir.path}/a.before-$next.part').createSync(); // it can't be written there
    await expectLater(open('a', format: next), throwsA(isA<VaultError>()));
    expect(File('${dir.path}/a').readAsBytesSync(), was);
    v = await open('a');
    expect(text(v, 'n'), 'Before');
    await v.close();
  });

  test('one device is updated first: the other waits, loses nothing, and catches up', () async {
    final box = TestBox();
    var phone = await open('phone'), surface = await open('surface');
    await phone.write([note('a', 'Shared')]);
    for (final v in [phone, surface, phone]) {
      await sync(v, box);
    }
    await phone.close();
    phone = await open('phone', format: next);
    await phone.write([note('b', 'In the new way')]);
    expect((await sync(phone, box)).newer, isNull);

    // The Surface isn't updated yet: it says so, takes nothing and posts nothing.
    await surface.write([note('c', 'Written while waiting'), note('a', 'Shared, and changed here')]);
    final posted = box.box.length;
    for (var i = 0; i < 3; i++) {
      final r = await sync(surface, box);
      expect((r.newer, r.sent, r.unreadable, r.disagree), (next, 0, 0, false));
    }
    expect((box.box.length, text(surface, 'b'), text(surface, 'c')), (posted, null, 'Written while waiting'));
    // Closed and opened again in between, it still knows nothing it shouldn't.
    await surface.close();
    surface = await open('surface');
    expect((await sync(surface, box)).newer, next);
    await phone.write([note('d', 'More')]);
    await sync(phone, box);

    // Updated: everything goes both ways.
    await surface.close();
    surface = await open('surface', format: next);
    for (final v in [surface, phone, surface]) {
      final r = await sync(v, box);
      expect((r.newer, r.unreadable, r.disagree), (null, 0, false));
    }
    for (final v in [phone, surface]) {
      expect([for (final id in 'abcd'.split('')) text(v, id)], ['Shared, and changed here', 'In the new way', 'Written while waiting', 'More']);
    }
    expect(phone.records.digest, surface.records.digest);
    // A mailbox that starts afresh is told again.
    box.wipe();
    await sync(phone, box);
    final third = await open('third');
    expect((await sync(third, box)).newer, next);
    expect(third.records.all, isEmpty);
    for (final v in [phone, surface, third]) {
      await v.close();
    }
  });

  test('0.13.0 itself, which knows none of this, only passes the new letters over, and catches up too', () async {
    final box = TestBox(), phone = await open('phone', format: next);
    await phone.write([note('a', 'In the new way')]);
    await sync(phone, box);
    // What it leaves behind: it has read to the end, and knows of no level.
    var surface = await open('surface');
    await surface.receive(const [], local: () => {'sync': {'epoch': '1', 'upTo': box.box.length, 'has': <String, Object?>{}}, 'sync files': <Object?>[]});
    await surface.close();
    surface = await open('surface', format: next);
    expect((await sync(surface, box)).received, 1);
    expect(text(surface, 'a'), 'In the new way');
    await phone.close();
    await surface.close();
  });

  test('a letter that says something unheard of stops this Ark instead of being skipped', () async {
    final box = TestBox(), a = await open('a'), b = await open('b');
    await a.write([note('a', 'First')]);
    await sync(a, box);
    // It's sealed as it should be, and then makes no sense.
    final small = gzip.encode(utf8.encode(jsonEncode({'c': [{'d': 'x', 's': 'one', 'k': 'note'}]})));
    final sane = box.box.length;
    box.box.add(await seal(Uint8List(1024)..buffer.asByteData().setUint32(0, small.length)..setAll(4, small), await secret.key('letters'), utf8.encode('ark letter 1')));
    await b.write([note('b', 'Mine')]);
    for (var i = 0; i < 2; i++) {
      final r = await sync(b, box);
      expect((r.newer, r.sent, text(b, 'a'), text(b, 'b')), (next, 0, 'First', 'Mine'));
    }
    // An Ark that does know it would read it here, so it's still to come.
    expect((b.local('sync')! as Map)['upTo'], sane);
    await a.close();
    await b.close();
  });

  test('kinds, fields and values this Ark doesn\'t know are kept and handed on', () async {
    final box = TestBox(), a = await open('a'), b = await open('b'), c = await open('c');
    await a.write([(kind: 'comet', id: '1', fields: {'tail': {'long': true}}), (kind: 'note', id: 'n', fields: {'text': 'x', 'sparkle': 3})]);
    await sync(a, box);
    await sync(b, box);
    await b.write([note('n', 'Changed')]);
    await sync(b, box);
    final held = await Vault.readCopy(await b.copy(away: true), secret);
    await sync(c, box);
    for (final r in [b.records, held, c.records]) {
      expect([r['comet/1']!['tail'], r['note/n']!['sparkle'], r['note/n']!['text']], [{'long': true}, 3, 'Changed']);
    }
    for (final v in [a, b, c]) {
      await v.close();
    }
  });

  test('Ark says what to do when its notes were last used by a newer one', () async {
    final v = await Vault.open('${dir.path}/ark.vault', secret, device: 'd', format: next);
    await v.write([note('n', 'Kept')]);
    await v.close();
    final was = File('${dir.path}/ark.vault').readAsBytesSync();
    final keys = TestKeys()..kept = jsonEncode({'secret': base64Encode(secret.bytes), 'device': 'd'});
    final ark = Ark(folder: dir.path, keys: keys);
    await ark.start();
    expect((ark.stage, ark.updates.behind), (Stage.failed, next));
    expect(ark.problem, allOf(contains('Update Ark'), contains('0.$next'), contains('Nothing was changed')));
    expect(File('${dir.path}/ark.vault').readAsBytesSync(), was);
    await ark.close();
  });
}
