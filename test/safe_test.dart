import 'dart:io';

import 'package:ark/ark.dart';
import 'package:ark/copies.dart';
import 'package:ark/safe.dart';
import 'package:ark/vault/change.dart';
import 'package:ark/vault/keys.dart';
import 'package:ark/vault/sync.dart';
import 'package:ark/vault/vault.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface;
import 'try_ark.dart';
import 'vault/sync_test.dart' show TestBox;

void main() {
  const day = Duration(days: 1);
  List<String> cares(Ark ark, DateTime at) => [for (final c in Safe.of(ark, at).cares) c.key];

  Future<void> made(WidgetTester t, Ark ark) => settle(t, until: () => ark.copies.all.isNotEmpty && !ark.copies.busy && !ark.copies.proving);

  Future<void> other(Ark ark, {int days = 0}) => ark.vault.receive([
        Change(device: 'surface', seq: 1, kind: 'setting', id: 'from:surface', fields: const {'name': 'My Surface'}, seen: const {}, at: DateTime.now().subtract(day * days).millisecondsSinceEpoch),
      ]);

  testWidgets('all is well, and the days go by', (t) async {
    final ark = await open(t, phone, samples: false), now = DateTime.now();
    await made(t, ark);
    await t.runAsync(() async {
      await ark.copies.make();
      await ark.copies.prove();
    });
    expect((ark.copies.proved != null, ark.copies.wrong), (true, ''));
    expect(Safe.of(ark, now).well, isTrue);
    expect(cares(ark, now), ['alone'], reason: 'one device: good to know, no alarm');
    await t.runAsync(() => other(ark));
    await t.runAsync(() => ark.choose('sync on', true));
    expect(Safe.of(ark, now).devices.map((d) => d.name).last, 'My Surface');
    expect(cares(ark, now.add(day * 5)), contains('copy'));
  });

  testWidgets('a backup that is spoiled is noticed and made again', (t) async {
    final ark = await open(t, phone, samples: false);
    await made(t, ark);
    await t.runAsync(() async {
      await ark.saveNote('n', title: 'One', text: 'x');
      await ark.copies.make();
      final f = ark.copies.all.first.file, was = f.readAsBytesSync();
      f.writeAsBytesSync(was.sublist(0, was.length - 7));
      await ark.copies.prove();
      expect(f.readAsBytesSync().length, greaterThan(was.length - 7));
      expect((await readCopy(f.readAsBytesSync(), Secret(ark.secretBytes)))['note/n']!['title'], 'One');
    });
    expect((ark.copies.wrong, ark.copies.proved != null), ('', true));
    // An older one still counts: what was written since isn't in it, and that's right.
    await t.runAsync(() async {
      await ark.saveNote('m', title: 'Two', text: 'x');
      await ark.copies.prove();
    });
    expect(ark.copies.wrong, '');
  });

  testWidgets('devices say when they were in step', (t) async {
    final box = TestBox(), ark = await open(t, phone, samples: false);
    await t.runAsync(() async {
      final s = Secret(ark.secretBytes), then = DateTime.now().subtract(day * 3);
      final dir = Directory.systemTemp.createTempSync('ark'), two = await Vault.open('${dir.path}/two', s, device: 'surface');
      await two.write([(kind: 'setting', id: 'from:surface', fields: {'name': 'My Surface'})]);
      await Sync(two, box, s, now: () => then).round();
      await Sync(ark.vault, box, s).round();
      await two.close();
      clear(dir);
    });
    expect(ark.heard()['surface']!.difference(DateTime.now()).inMinutes.abs(), lessThan(5), reason: 'it wrote just now');
    expect(((ark.vault.local('heard')! as Map)['surface'] as int) < DateTime.now().subtract(day * 2).millisecondsSinceEpoch, isTrue);
  });

  for (final size in [phone, surface]) {
    testWidgets('Home says a quiet word, Later puts it off, and a device can be left out (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, samples: false);
      await made(t, ark);
      await t.runAsync(() async {
        await ark.copies.make();
        await other(ark, days: 20);
        await ark.vault.receive(const [], local: () => {'sync on': true});
        await ark.rename('Phone');
      });
      await settle(t);
      expect(SafeCard.due(ark)?.key, 'device surface');
      expect(find.textContaining('My Surface hasn\'t been in step'), findsOneWidget);
      await t.tap(find.text('Have a look'));
      await settle(t);
      expect(find.text('One thing to look at'), findsOneWidget);
      await t.tap(find.text('I don\'t use it any more'));
      await t.pumpAndSettle();
      await t.tap(find.text('Not in use'));
      await settle(t, until: () => Safe.of(ark).devices.length == 1);
      expect(find.text('Everything is safe'), findsOneWidget);
      expect(find.text('My Surface'), findsNothing);
      expect(SafeCard.due(ark), isNull);
      expect(t.takeException(), isNull);
      await t.runAsync(() => ark.setSync(false));
    });
  }
}
