import 'dart:io';
import 'dart:typed_data';

import 'package:ark/ark.dart';
import 'package:ark/copies.dart';
import 'package:ark/history.dart';
import 'package:ark/vault/change.dart';
import 'package:ark/vault/keys.dart';
import 'package:ark/vault/vault.dart';
import 'package:ark/writing.dart' show PageEditor;
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show ChangeSource, QuillEditor;
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface;
import 'try_ark.dart';

Change c(int seq, int at, String key, Map<String, Object?> f, {String device = 'a', Map<String, int> seen = const {}}) => Change(device: device, seq: seq, at: at, kind: key.split('/')[0], id: key.split('/')[1], fields: f, seen: seen);

void main() {
  test('which backups are kept', () {
    final day = DateTime(2027, 3, 1), all = [for (var i = 0; i < 400; i++) Copy(File('x$i'), DateTime(day.year, day.month, day.day - i))], keep = Copy.kept(all);
    expect(keep.containsAll(all.take(7)), isTrue);
    expect(keep.length, inInclusiveRange(11, 17));
    expect(keep.map((c) => c.day.month).toSet().length, greaterThanOrEqualTo(6));
    expect(Copy.kept(all.take(3).toList()), hasLength(3));
  });

  test('back to how it was, and forward again', () {
    final h = 3600000, r = Records()
      ..add([
        c(1, h, 'note/n', {'title': 'One', 'text': 'first'}), c(2, h, 'note/gone', {'title': 'Two', 'text': 'x'}), c(3, h, 'tagged/n|A', {'on': true}), //
        c(4, 9 * h, 'note/n', {'text': 'second'}), c(5, 9 * h, 'note/gone', {'gone': true}), c(6, 9 * h, 'note/new', {'title': 'Three', 'text': 'y'}), c(7, 9 * h, 'tagged/n|A', {'gone': true}), c(8, 9 * h, 'setting/x', {'on': true}),
      ]);
    final then = r.asOf(DateTime.fromMillisecondsSinceEpoch(5 * h)), back = {for (final e in backTo(r, then)) '${e.kind}/${e.id}': e.fields};
    expect(back, {'note/n': {'text': 'first'}, 'note/gone': {'gone': false}, 'note/new': {'gone': true}, 'tagged/n|A': {'gone': false}});
    final undo = undoing(r, backTo(r, then));
    var seq = 8;
    r.add([for (final e in backTo(r, then)) c(++seq, 10 * h, '${e.kind}/${e.id}', e.fields)]);
    expect(backTo(r, then), isEmpty);
    r.add([for (final e in undo) c(++seq, 11 * h, '${e.kind}/${e.id}', e.fields)]);
    expect(r['note/n']!['text'], 'second');
    expect((r['note/gone']!.gone, r['note/new']!.gone), (true, false));
  });

  test('versions: quick saves count as one, other devices apart', () {
    const m = 60000;
    final r = Records()
      ..add([
        c(1, 0, 'note/n', {'title': '', 'text': 'a'}), c(2, m, 'note/n', {'text': 'ab'}), c(3, 2 * m, 'note/n', {'text': 'abc'}), c(4, 60 * m, 'note/n', {'text': 'abcd'}), //
        c(1, 61 * m, 'note/n', {'text': 'other'}, device: 'b', seen: {'a': 4}), c(2, 62 * m, 'note/n', {'tint': 3}, device: 'b', seen: {'a': 4}),
      ]);
    expect(versions(r, 'note/n').map((v) => v.values['text']), ['other', 'abcd', 'abc']);
  });

  test('a copy opens with its key only, holds everything, and leaves out names of own files when it goes away', () async {
    final dir = Directory.systemTemp.createTempSync('ark'), secret = Secret.fresh();
    addTearDown(() => dir.deleteSync(recursive: true));
    final v = await Vault.open('${dir.path}/a', secret, device: 'a');
    for (var i = 0; i < 20; i++) {
      await v.write([(kind: 'note', id: 'n$i', fields: {'title': 'T$i', 'text': 'words'})], local: {'own files': ['My secret file.pdf'], 'choice palette': 'Sea'});
    }
    final near = await v.copy(away: false), away = await v.copy(away: true);
    expect((await Vault.readCopy(near, secret)).digest, v.records.digest);
    await expectLater(Vault.readCopy(near, Secret.fresh()), throwsA(isA<VaultError>()));
    for (final at in [40, near.length ~/ 2, near.length - 3]) {
      await expectLater(Vault.readCopy(Uint8List.fromList(near)..[at] ^= 1, secret), throwsA(isA<VaultError>()));
    }
    await expectLater(Vault.readCopy(near.sublist(0, near.length - 9), secret), throwsA(isA<VaultError>()));
    // The vault itself still writes on as before.
    await v.write([(kind: 'note', id: 'after', fields: {'title': 'Later'})]);
    await v.close();
    final again = await Vault.open('${dir.path}/a', secret, device: 'a');
    expect(again.records['note/after']?['title'], 'Later');
    await again.close();
    for (final (bytes, own) in [(near, isNotNull), (away, isNull)]) {
      File('${dir.path}/b').writeAsBytesSync(bytes);
      final b = await Vault.open('${dir.path}/b', secret, device: 'b');
      expect(b.local('own files'), own);
      expect(b.local('choice palette'), 'Sea');
      expect(b.records['note/n19']?['title'], 'T19');
      await b.write([(kind: 'note', id: 'n19', fields: {'title': 'New'})]);
      await b.close();
      File('${dir.path}/b').deleteSync();
    }
  });

  testWidgets('a broken vault: yesterday\'s backup is offered, and nothing is thrown away', (t) async {
    final keys = TestKeys(), dir = Directory.systemTemp.createTempSync('ark');
    late Ark ark;
    await t.runAsync(() async {
      final a = Ark(folder: dir.path, keys: keys, native: TestNative(), sound: TestSound());
      await a.start();
      await a.create();
      await a.save([(kind: 'note', id: 'n', fields: {'title': 'Kept', 'text': 'x'})]);
      for (var i = 0; i < 100 && a.copies.all.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      await a.copies.make();
      expect(a.copies.wrong, '');
      expect(a.copies.all, hasLength(1));
      await a.close();
      final f = File('${dir.path}/ark.vault'), b = f.readAsBytesSync();
      f.writeAsBytesSync(b..[60] ^= 1);
      ark = Ark(folder: dir.path, keys: keys, native: TestNative(), sound: TestSound());
      await ark.start();
    });
    addTearDown(() async {
      await ark.close().timeout(const Duration(seconds: 1), onTimeout: () {});
      dir.deleteSync(recursive: true);
    });
    expect(ark.stage, Stage.failed);
    await show(t, ark, phone);
    await settle(t, until: () => find.textContaining('Open the backup').evaluate().isNotEmpty);
    await t.tap(find.text('Open the backup of today'));
    await settle(t, until: () => ark.stage == Stage.open);
    await settle(t);
    expect(ark.study.notes.single.title, 'Kept');
    expect(ark.vault.isPrimary, isTrue);
    expect(dir.listSync().where((f) => f.path.contains('.aside-')), hasLength(1));
  });

  testWidgets('a backup file opens on a new device with the key', (t) async {
    final native = TestNative();
    late Uint8List bytes;
    late String key;
    await t.runAsync(() async {
      final dir = Directory.systemTemp.createTempSync('ark'), a = Ark(folder: dir.path, keys: TestKeys(), native: TestNative(), sound: TestSound());
      await a.start();
      await a.create();
      await a.save([(kind: 'note', id: 'n', fields: {'title': 'Travelled', 'text': 'x'})]);
      bytes = await a.vault.copy(away: true);
      key = a.recoveryKey;
      await a.close();
      dir.deleteSync(recursive: true);
    });
    final ark = await open(t, phone, fresh: true, native: native);
    native.copy = ('x', bytes);
    await t.ensureVisible(find.text('Open a backup file'));
    await t.tap(find.text('Open a backup file'));
    await settle(t);
    await t.enterText(find.byType(TextField), Secret.fresh().recoveryKey);
    await t.tap(find.text('Open'));
    await settle(t, until: () => find.textContaining('doesn\'t open').evaluate().isNotEmpty);
    expect(ark.stage, Stage.fresh);
    await t.enterText(find.byType(TextField), key);
    await t.tap(find.text('Open'));
    await settle(t, until: () => ark.stage == Stage.open);
    expect(ark.study.notes.single.title, 'Travelled');
  });

  testWidgets('going back keeps what was made since, unless it is ticked', (t) async {
    final ark = await open(t, phone, samples: false), now = DateTime.now().millisecondsSinceEpoch, day = 86400000;
    await t.runAsync(() => ark.vault.receive([
          for (final (i, (ago, id, f)) in [(9, 'n', {'title': 'Old one', 'text': 'then'}), (9, 'lost', {'title': 'Lost one'}), (1, 'n', {'text': 'now'}), (1, 'lost', {'gone': true}), (1, 'new', {'title': 'New one'})].indexed)
            Change(device: 'zz', seq: i + 1, at: now - ago * day, kind: 'note', id: id, fields: f, seen: const {}),
        ]));
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => GoBack(ark: ark))).ignore();
    await settle(t);
    await t.tap(find.text('A week ago'));
    await settle(t);
    await t.tap(find.text('Take back 2 of 3'));
    await settle(t, until: () => ark.records['note/n']!['text'] == 'then');
    expect((ark.records['note/lost']!.gone, ark.records['note/new']!.gone), (false, false));
    await t.tap(find.text('Undo'));
    await settle(t, until: () => ark.records['note/n']!['text'] == 'now');
    expect((ark.records['note/n']!['text'], ark.records['note/lost']!.gone), ('now', true));
  });

  for (final size in [phone, surface, const Size(844, 390)]) {
    testWidgets('undo, earlier versions and going back, on the screen (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, samples: false);
      await t.runAsync(() async {
        await ark.savePage('s', title: 'Plan', text: 'First words', section: '');
        await ark.save([(kind: 'note', id: 'n', fields: {'title': 'A note', 'text': 'x'})]);
        await ark.delete('note', 'n');
      });
      final nav = t.state<NavigatorState>(find.byType(Navigator).last);
      nav.push(MaterialPageRoute<void>(builder: (_) => Lately(ark: ark)));
      await settle(t);
      expect(find.textContaining('Note made and deleted'), findsOneWidget);
      await t.tap(find.descendant(of: find.widgetWithText(InkWell, 'A note'), matching: find.text('Undo')).hitTestable());
      await settle(t);
      expect(ark.records['note/n']!.gone, isFalse);
      nav.pop();
      await settle(t);
      // Written by someone else in between, then brought back in the open study.
      await t.runAsync(() => ark.vault.receive([Change(device: 'zz', seq: 1, at: DateTime.now().millisecondsSinceEpoch + 1, kind: 'page', id: 's', fields: const {'text': 'Other words', 'rich': null}, seen: ark.records.seen)]));
      nav.push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('s'))));
      await settle(t);
      await t.tap(find.byTooltip('More to do').hitTestable().last);
      await settle(t);
      await t.tap(find.text('Earlier versions').hitTestable());
      await settle(t);
      await t.tap(find.textContaining('2 words').hitTestable().last);
      await settle(t);
      await t.tap(find.text('Bring this back').hitTestable());
      await settle(t);
      expect(ark.study.page('s')!.plain.trim(), 'First words');
      nav.pop();
      await settle(t);
      await t.tap(find.byTooltip('Write').hitTestable());
      await settle(t);
      final q = t.widget<QuillEditor>(find.byType(QuillEditor)).controller;
      expect(q.document.toPlainText().trim(), 'First words');
      q.replaceText(0, 0, 'My ', const TextSelection.collapsed(offset: 3));
      q.updateSelection(const TextSelection.collapsed(offset: 3), ChangeSource.local);
      await t.pump(const Duration(seconds: 2));
      await settle(t);
      expect(ark.study.pages.map((p) => p.plain.trim()), ['My First words']); // no second one
      nav.pop();
      await settle(t);
      nav.push(MaterialPageRoute<void>(builder: (_) => GoBack(ark: ark)));
      await settle(t);
      expect(find.text('A week ago'), findsNothing);
      await t.tap(find.text('Another day'));
      await settle(t);
      await t.tap(find.text('OK'));
      await settle(t);
      expect(find.text('Nothing was different then.'), findsOneWidget);
      nav.pop();
      await settle(t);
      nav.push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: Safekeeping(ark: ark))));
      await settle(t);
      expect(find.text('Make one now'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
