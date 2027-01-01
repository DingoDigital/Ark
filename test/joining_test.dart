import 'dart:async';
import 'dart:io';

import 'package:ark/ark.dart';
import 'package:ark/joining.dart';
import 'package:ark/out/sheet.dart' show keyCode;
import 'package:ark/vault/join.dart';
import 'package:ark/welcome.dart' show KeyPage;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface;
import 'try_ark.dart';
import 'vault/join_test.dart' show TestRooms;

/// Time passes both on the screen and for real, until [done].
Future<void> until(WidgetTester t, bool Function() done) async {
  for (var i = 0; i < 60 && !done(); i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await t.pump(const Duration(milliseconds: 400));
  }
  expect(done(), isTrue);
}

/// Something here always moves, so it never settles.
Future<void> rest(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  for (final size in [phone, surface, const Size(844, 390), const Size(320, 560)]) {
    testWidgets('a new device shows its code, is asked about, and gets in (${size.width.toInt()})', (t) async {
      final rooms = TestRooms(), ark = await open(t, size, rooms: rooms), dir = Directory.systemTemp.createTempSync('ark');
      final fresh = Ark(folder: dir.path, keys: TestKeys(), native: TestNative(), sound: TestSound(), rooms: rooms, host: 'http://127.0.0.1:9');
      await t.runAsync(fresh.start);
      addTearDown(() async {
        await fresh.close();
        dir.deleteSync(recursive: true);
      });
      void Function(String)? camera;
      ScanCode.camera = (found) {
        camera = found;
        return const SizedBox.expand();
      };
      addTearDown(() => ScanCode.camera = null);
      t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => AddDevice(ark: ark, camera: true)));
      await settle(t);
      expect(find.byType(QrCard), findsOneWidget);
      await t.ensureVisible(find.text('Scan a code'));
      await t.tap(find.text('Scan a code'));
      await rest(t);
      // The new one, kept off the screen; only its code is read.
      final code = JoinCode.make(fresh: true), j = Joining(code, rooms, every: const Duration(milliseconds: 10));
      String? number, key;
      j.enter('A Windows PC', (n) => number = n).then((k) => key = k).ignore();
      camera!('https://example.com');
      camera!(JoinCode.make(fresh: false).text);
      await t.pump();
      expect(find.textContaining('has notes already'), findsOneWidget);
      camera!(code.text);
      await until(t, () => find.text('A Windows PC wants to join').evaluate().isNotEmpty);
      for (final d in number!.split('')) {
        expect(find.text(d), findsWidgets);
      }
      expect(key, isNull);
      await t.ensureVisible(find.text('Let it in'));
      await t.tap(find.text('Let it in'));
      await until(t, () => key != null);
      expect(key, ark.recoveryKey);
      await t.runAsync(j.entered);
      await until(t, () => find.text('A Windows PC is in').evaluate().isNotEmpty);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('the printed key gets a new phone in, and is printed and saved', (t) async {
    void Function(String)? camera;
    ScanCode.camera = (found) {
      camera = found;
      return const Text('The camera');
    };
    addTearDown(() => ScanCode.camera = null);
    final ark = await open(t, phone), dir = Directory.systemTemp.createTempSync('ark'), native = ark.native as TestNative;
    final fresh = Ark(folder: dir.path, keys: TestKeys(), native: TestNative(), sound: TestSound(), host: 'http://127.0.0.1:9');
    await t.runAsync(fresh.start);
    addTearDown(() async {
      await fresh.close();
      dir.deleteSync(recursive: true);
    });
    final nav = t.state<NavigatorState>(find.byType(Navigator).last);
    nav.push(MaterialPageRoute<void>(builder: (_) => KeyPage(ark: ark))).ignore();
    await rest(t);
    await t.ensureVisible(find.text('Save as a PDF'));
    await rest(t);
    await t.tap(find.text('Save as a PDF'));
    await until(t, () => native.saved != null);
    expect(native.savedAs, 'Key to my Ark.pdf');
    expect(String.fromCharCodes(native.saved!.take(5)), '%PDF-');
    if (Platform.environment['KEYPDF'] case final to?) File(to).writeAsBytesSync(native.saved!);
    await rest(t);
    await t.ensureVisible(find.text('Print as a page'));
    await rest(t);
    await t.tap(find.text('Print as a page'));
    await until(t, () => native.printed == 'Key to my Ark');
    nav.pop();
    await rest(t);
    nav.push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: JoinPage(ark: fresh, onType: () {}, scans: true)))).ignore();
    await rest(t);
    expect(fresh.stage, Stage.fresh);
    camera!('$keyCode${ark.recoveryKey}');
    await until(t, () => fresh.stage == Stage.open);
    expect(fresh.recoveryKey, ark.recoveryKey);
    // What began on the screen's time is let through before it's closed.
    var closed = false;
    fresh.close().whenComplete(() => closed = true).ignore();
    await until(t, () => closed);
  });

  testWidgets('a phone that couldn\'t join can scan again', (t) async {
    ScanCode.camera = (_) => const Text('The camera');
    addTearDown(() => ScanCode.camera = null);
    final rooms = TestRooms(), ark = await open(t, phone, rooms: rooms);
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: JoinPage(ark: ark, onType: () {}, scans: true)))).ignore();
    await rest(t);
    final code = JoinCode.make(fresh: false), has = Joining(code, rooms, every: const Duration(milliseconds: 10));
    t.widget<ScanCode>(find.byType(ScanCode)).onCode!(code);
    await rest(t);
    expect(find.text('Now say yes there'), findsOneWidget);
    await until(t, () => find.byType(ScanCode).evaluate().isEmpty);
    await t.runAsync(() async {
      await has.knock();
      await has.refuse();
    });
    await until(t, () => find.text('Start again').evaluate().isNotEmpty);
    await t.tap(find.text('Start again'));
    await rest(t);
    await rest(t);
    expect(find.text('The camera'), findsOneWidget);
    expect(find.text('Now say yes there'), findsNothing);
  });

  testWidgets('the new device\'s own page: its code, the number, and a no', (t) async {
    final rooms = TestRooms(), ark = await open(t, surface, rooms: rooms);
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: JoinPage(ark: ark, onType: () {}, scans: false))));
    await rest(t);
    final first = t.widget<QrCard>(find.byType(QrCard)).text, code = JoinCode.parse(first)!;
    expect(code.fresh, isTrue);
    final has = Joining(code, rooms, every: const Duration(milliseconds: 10));
    await until(t, () => find.textContaining('asks for this number').evaluate().isNotEmpty);
    await t.runAsync(() async {
      await has.knock();
      await has.refuse();
    });
    await until(t, () => find.text('The other device said no.').evaluate().isNotEmpty);
    await t.tap(find.text('Start again'));
    await rest(t);
    expect(t.widget<QrCard>(find.byType(QrCard)).text, isNot(first));
  });

  testWidgets('the other way: a PC with the notes shows its code and a new phone scans it', (t) async {
    final rooms = TestRooms(), pc = await open(t, surface, rooms: rooms), dir = Directory.systemTemp.createTempSync('ark');
    final fresh = Ark(folder: dir.path, keys: TestKeys(), native: TestNative(), sound: TestSound(), rooms: rooms, host: 'http://127.0.0.1:9');
    await t.runAsync(fresh.start);
    addTearDown(() async {
      await fresh.close().timeout(const Duration(seconds: 1), onTimeout: () {});
      dir.deleteSync(recursive: true);
    });
    void Function(String)? camera;
    ScanCode.camera = (found) {
      camera = found;
      return const SizedBox.expand();
    };
    addTearDown(() => ScanCode.camera = null);
    // Both side by side; a PC never offers to scan.
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => Row(children: [Expanded(child: AddDevice(ark: pc, camera: false)), Expanded(child: Scaffold(body: JoinPage(ark: fresh, onType: () {}, scans: true)))])));
    await rest(t);
    expect(find.text('Scan a code'), findsNothing);
    camera!(t.widget<QrCard>(find.byType(QrCard)).text);
    await until(t, () => find.text('Let it in').evaluate().isNotEmpty);
    expect(find.text('Now say yes there'), findsOneWidget);
    expect(fresh.stage, Stage.fresh);
    await t.tap(find.text('Let it in'));
    await until(t, () => fresh.stage == Stage.open && find.textContaining(' is in').evaluate().isNotEmpty);
    expect(fresh.recoveryKey, pc.recoveryKey);
    // There's no mailbox here: it would go on trying.
    unawaited(fresh.close());
    await rest(t);
  });
}
