import 'dart:io';

import 'package:ark/update.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone;
import 'try_ark.dart';

String sum(List<int> b) => [for (final x in const DartSha256().hashSync(b).bytes) x.toRadixString(16).padLeft(2, '0')].join();
Map<String, Object?> release(int n, List<int> file, {String? digest, String at = '${Newer.page}/download/x/y'}) => {
      'tag_name': 'build-$n', 'name': 'Ark 9.0 (build $n)', 'body': 'Better boats.\n', //
      'assets': [
        for (final name in ['Ark-Android.apk', 'Ark-Windows.exe', 'Ark-Windows-Portable.zip']) {'name': name, 'size': file.length, 'digest': 'sha256:${digest ?? sum(file)}', 'browser_download_url': at},
      ],
    };

void main() {
  test('only something newer, whole, and from Ark\'s own page counts', () {
    final f = [1, 2, 3];
    expect(Newer.of(release(12, f), than: 11, windows: false)?.build, 12);
    expect(Newer.of(release(12, f), than: 12, windows: true), isNull);
    expect(Newer.of(release(11, f), than: 12, windows: true), isNull);
    expect(Newer.of(release(12, f, digest: 'zz'), than: 1, windows: true), isNull);
    expect(Newer.of(release(12, f, at: 'https://example.com/ark.exe'), than: 1, windows: true), isNull);
    expect(Newer.of(release(12, f)..['tag_name'] = 'v12', than: 1, windows: true), isNull);
    expect(Newer.of(const {}, than: 1, windows: true), isNull);
  });

  testWidgets('the portable one is told, and fetches nothing by itself', (t) async {
    final ark = await open(t, phone, samples: false), u = Updates(ark, build: 11, windows: true, portable: true, ask: () async => release(12, [1])..['assets'] = [
      for (final n in ['Ark-Windows.exe', 'Ark-Windows-Portable.zip']) {'name': n, 'size': 9000000, 'digest': 'sha256:${sum([1])}', 'browser_download_url': '${Newer.page}/download/build-12/$n'},
    ], fetch: (_) => throw StateError('fetched'));
    addTearDown(u.dispose);
    await t.runAsync(u.look);
    expect(u.newer!.file.path, endsWith('Ark-Windows-Portable.zip'));
    expect(u.ready, isFalse);
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: UpdateCard(updates: u))));
    await settle(t);
    expect(find.text('Download (9 MB)'), findsOneWidget);
    expect(find.textContaining('Restart'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('a newer Ark is offered, fetched, checked and handed to Android', (t) async {
    final native = TestNative(), ark = await open(t, phone, samples: false, native: native), file = List.filled(5000, 7);
    var sent = [...file]..[9] = 8;
    final u = Updates(ark, build: 11, windows: false, portable: false, ask: () async => release(12, file), fetch: (_) => Stream.fromIterable([for (var i = 0; i < 5000; i += 500) sent.sublist(i, i + 500)]));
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
}
