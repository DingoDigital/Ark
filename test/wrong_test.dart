import 'dart:io';

import 'package:ark/ark.dart';
import 'package:ark/main.dart';
import 'package:ark/wrong.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

/// A device that doesn't give or keep the key while [shut].
class Shut extends TestKeys {
  bool shut = false;
  @override
  Future<String?> read() async => shut ? throw PlatformException(code: 'x', message: 'javax.crypto.BadPaddingException: error') : kept;
  @override
  Future<void> write(String v) async => shut ? throw PlatformException(code: 'x') : kept = v;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  final keys = Shut();
  setUp(() {
    dir = Directory.systemTemp.createTempSync('wrong');
    keys
      ..kept = null
      ..shut = false;
  });
  tearDown(() => dir.deleteSync(recursive: true));
  Ark ark() => Ark(folder: dir.path, keys: keys, native: TestNative(), sound: TestSound(), host: 'http://127.0.0.1:9');

  test('a device that keeps the key to itself: said plainly, and the recovery key opens it', () async {
    var a = ark();
    await a.start();
    await a.create();
    await a.setSync(false);
    await a.saveNote('n', title: 'Kept');
    final key = a.recoveryKey;
    await a.close();
    keys.shut = true;
    a = ark();
    await a.start();
    expect((a.stage, a.lockedOut), (Stage.failed, true));
    expect(a.problem, isNot(contains('javax')));
    a.typeKey();
    expect(a.stage, Stage.needsKey);
    keys.shut = false;
    expect(await a.useKey(key), null);
    expect(a.study.notes.single.title, 'Kept');
    await a.close();
  });

  test('a key that can\'t be kept leaves no file that nobody can open', () async {
    final a = ark();
    await a.start();
    keys.shut = true;
    await expectLater(a.create(), throwsA(isA<Exception>()));
    keys.shut = false;
    await a.start();
    expect(a.stage, Stage.fresh);
    await a.create();
    expect(a.stage, Stage.open);
    await a.close();
  });

  testWidgets('something that isn\'t saved yet is said over the page, and goes when it is', (t) async {
    final a = (await t.runAsync(() async {
      final a = ark();
      await a.start();
      await a.create();
      await a.setSync(false);
      return a;
    }))!;
    await t.pumpWidget(App(ark: a));
    await t.pump(const Duration(seconds: 1));
    a.unsaved.value = plainly(const FileSystemException('x', '', OSError('full', 28)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Not saved yet. There\'s no room left'), findsOneWidget);
    if (Platform.environment['SHOTS'] case final to?) await expectLater(find.byType(MaterialApp), matchesGoldenFile('$to/unsaved.png'));
    a.unsaved.value = '';
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Not saved yet'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(a.close);
  });
}
