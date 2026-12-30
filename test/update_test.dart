import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:ark/update.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone;
import 'try_ark.dart';

String sum(List<int> b) => [for (final x in const DartSha256().hashSync(b).bytes) x.toRadixString(16).padLeft(2, '0')].join();
Map<String, Object?> release(int n, List<int> file, {String? digest, String at = '${Newer.page}/download/x/y'}) => {
      'name': 'Ark 9.0 (build $n)', 'body': 'Better boats.\n', //
      'assets': [
        for (final name in ['ark-$n.apk', 'ark-windows-$n.zip']) {'name': name, 'size': file.length, 'digest': 'sha256:${digest ?? sum(file)}', 'browser_download_url': at},
      ],
    };

void main() {
  test('only something newer, whole, and from Ark\'s own page counts', () {
    final f = [1, 2, 3];
    expect(Newer.of(release(12, f), than: 11, windows: false)?.build, 12);
    expect(Newer.of(release(12, f), than: 12, windows: true), isNull);
    expect(Newer.of(release(11, f), than: 12, windows: true), isNull);
    expect(Newer.of(release(12, f, digest: 'zz'), than: 1, windows: true), isNull);
    expect(Newer.of(release(12, f, at: 'https://example.com/ark.zip'), than: 1, windows: true), isNull);
    expect(Newer.of(const {}, than: 1, windows: true), isNull);
  });

  testWidgets('a newer Ark is offered, fetched, checked and handed to Android', (t) async {
    final native = TestNative(), ark = await open(t, phone, samples: false, native: native), file = List.filled(5000, 7);
    var sent = [...file]..[9] = 8;
    final u = Updates(ark, build: 11, windows: false, ask: () async => release(12, file), fetch: (_) => Stream.fromIterable([for (var i = 0; i < 5000; i += 500) sent.sublist(i, i + 500)]));
    addTearDown(u.dispose);
    await t.runAsync(u.look);
    expect(u.newer!.build, 12);
    expect(u.ready, isFalse); // a phone is asked before it downloads
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: UpdateCard(updates: u))));
    await settle(t);
    expect(find.text('Ark 9.0 (build 12) is out'), findsOneWidget);
    await t.runAsync(u.get);
    await settle(t);
    expect(u.ready, isFalse);
    expect(u.said, contains('thrown away'));
    expect(File('${ark.folder}/update/ark.apk').existsSync(), isFalse);
    sent = file;
    await t.runAsync(u.get);
    await settle(t);
    expect(u.ready, isTrue);
    await t.tap(find.text('Update'));
    await settle(t);
    expect(native.installs.single, endsWith('update/ark.apk'));
    expect(find.textContaining('Allow Ark'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await settle(t);
    await t.tap(find.text('Update'));
    await settle(t);
    expect(native.installs.length, 2);
    expect(t.takeException(), isNull);
  });

  group('taking the old one\'s place', () {
    late Directory dir, from, to;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('ark');
      from = Directory('${dir.path}/new')..createSync();
      to = Directory('${dir.path}/app')..createSync();
      for (final (d, w) in [(from, 'new'), (to, 'old')]) {
        File('${d.path}/ark.exe').writeAsStringSync(w);
        File('${d.path}/data/app.so')..createSync(recursive: true)..writeAsStringSync(w);
      }
      File('${from.path}/data/more.dll').writeAsStringSync('new');
      File('${to.path}/mine.txt').writeAsStringSync('mine');
    });
    tearDown(() => dir.deleteSync(recursive: true));
    String at(String name) => File('${to.path}/$name').readAsStringSync();

    test('everything is swapped, the old kept aside, other files left alone', () async {
      expect(await replace(from, to, 'ark.exe'), isTrue);
      expect([at('ark.exe'), at('data/app.so'), at('data/more.dll'), at('mine.txt'), at('.old/ark.exe')], ['new', 'new', 'new', 'mine', 'old']);
    });

    test('if it goes wrong halfway, the old one is whole again', () async {
      Directory('${to.path}/data/more.dll').createSync(); // in the way
      expect(await replace(from, to, 'ark.exe'), isFalse);
      expect([at('ark.exe'), at('data/app.so'), at('mine.txt')], ['old', 'old', 'mine']);
    });

    test('a file that leads out of the folder is refused', () async {
      for (final bad in ['../out.txt', '/out.txt', r'..\out.txt', 'C:/out.txt']) {
        final zip = File('${dir.path}/x.zip')..writeAsBytesSync(ZipEncoder().encodeBytes(Archive()..addFile(ArchiveFile.bytes(bad, Uint8List.fromList([1])))));
        await expectLater(unpack(zip, Directory('${dir.path}/out')), throwsFormatException);
        expect(File('${dir.path}/out.txt').existsSync(), isFalse);
      }
      final zip = File('${dir.path}/x.zip')..writeAsBytesSync(ZipEncoder().encodeBytes(Archive()..addFile(ArchiveFile.bytes(r'data\a.txt', Uint8List.fromList([5])))));
      await unpack(zip, Directory('${dir.path}/out'));
      expect(File('${dir.path}/out/data/a.txt').readAsBytesSync(), [5]);
    });
  });
}
