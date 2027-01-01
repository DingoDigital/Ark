// JW Library was made anew in January 2027: the same format, but every time is
// written another way, and each Android device is only called "Android".
import 'dart:io';
import 'dart:typed_data';

import 'package:ark/ark.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'jw/made_up.dart';
import 'safe_test.dart' show fresh;
import 'try_ark.dart';

void anew(Database db) {
  db.execute("update Note set Created = strftime('%Y-%m-%dT%H:%M:%S.000Z', Created), LastModified = strftime('%Y-%m-%dT%H:%M:%S.000Z', LastModified)");
  db.execute('create table _sqlx_migrations (version bigint primary key, description text not null)');
}

void less(Database db) {
  anew(db);
  db.execute("delete from TagMap where NoteId = 3; delete from Note where Guid = 'N-3'");
}

void other(Database db) {
  anew(db);
  db.execute("insert into Note (Guid, Title, Content, Created, LastModified, BlockType) values ('T-1', 'On the tablet', 'x', '2026-10-01T08:00:00.000Z', '2026-10-01T08:00:00.000Z', 0)");
}

Uint8List file(String device, int day, [void Function(Database db)? also]) => madeUp(device: device, made: DateTime.utc(2027, 1, day), also: also);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the same times written another way are no change', () async {
    final dir = Directory.systemTemp.createTempSync('january'), a = await fresh(dir, 'a');
    await a.take(await Ark.look(file('Pixel', 1)), ours: true);
    int said() => a.records.since(const {}).where((c) => c.kind != 'setting').length;
    final before = said(), b = await Ark.look(file('Pixel', 2, anew));
    final i = await a.take(b, ours: true);
    expect((i.added, i.changed, i.missing.length, said()), (0, 0, 0, before));
    // A first one, from a device that has it all in the new way.
    final t = await a.take(await Ark.look(file('Tablet', 2, anew)), ours: false);
    expect((t.added, t.changed), (0, 0));
    await a.close();
    dir.deleteSync(recursive: true);
  });

  test('once said which one "Android" is, it is known, and another one of that name is noticed', () async {
    final dir = Directory.systemTemp.createTempSync('january'), a = await fresh(dir, 'a');
    await a.take(await Ark.look(file('Pixel', 1)), ours: true);
    final b = await Ark.look(file('Android', 2, anew));
    expect(await a.whose(b), isNull);
    final pixel = a.sources.single;
    await a.take(b.as(pixel.id, pixel.name), ours: true);
    expect(a.sources.map((s) => s.name), ['Pixel']);

    final next = await Ark.look(file('Android', 3, less));
    expect((await a.whose(next))?.id, pixel.id);
    final i = await a.take(next.as(pixel.id, pixel.name), ours: true);
    expect(i.missing, contains('note/N-3'));

    final tablet = await Ark.look(file('Android', 4, other));
    expect(await a.whose(tablet), isNull);
    final t = a.unknown(tablet);
    expect(t.name, 'Android');
    await a.take(t, ours: false);
    expect(a.sources.map((s) => s.name), ['Pixel', 'Android']);
    // From here on each is told from the other by what's in it.
    expect((await a.whose(await Ark.look(file('Android', 5, (db) { other(db); db.execute("update Note set Title = 'Later' where Guid = 'T-1'"); }))))?.name, 'Android');
    await a.close();
    dir.deleteSync(recursive: true);
  });

  testWidgets('it asks which one, and takes it as that', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    final native = TestNative(), ark = await open(t, const Size(390, 844), samples: false, native: native);
    await t.runAsync(() async {
      await ark.take(await Ark.look(file('My old name', 1)), ours: true);
      await ark.take(await Ark.look(file('Tablet', 1)), ours: false);
    });
    native.inbox.add(('Made up.jwlibrary', file('Android', 2, less)));
    await t.binding.handlePushRoute('/');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(t, until: () => find.text('Whose backup is this?').evaluate().isNotEmpty);
    expect(find.text('Tablet').hitTestable(), findsOneWidget);
    if (Platform.environment['SHOTS'] case final to?) await expectLater(find.byType(MaterialApp), matchesGoldenFile('$to/whose.png'));
    await t.tap(find.textContaining('This P'));
    await settle(t, until: () => ark.records['note/N-3']!.gone);
    expect((ark.records['note/N-3']!.gone, ark.sources.length), (true, 2));
  });
}
