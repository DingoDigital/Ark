import 'dart:async';
import 'dart:io';

import 'package:ark/update.dart';
import 'package:cryptography/dart.dart';
import 'package:ark/version.dart';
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
    ], fetch: (_, _) => throw StateError('fetched'));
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
    final u = Updates(ark, build: 11, windows: false, portable: false, ask: () async => release(12, file), fetch: (_, _) async => (0, Stream.fromIterable([for (var i = 0; i < 5000; i += 500) sent.sublist(i, i + 500)])));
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
    expect(Directory('${ark.folder}/update').listSync(), isEmpty);
    sent = file;
    await t.runAsync(u.get);
    await settle(t);
    expect(u.ready, isTrue);
    await t.tap(find.text('Update'));
    await settle(t);
    expect(native.installs.single, allOf(contains('update/ark-12-'), endsWith('.apk')));
    expect(find.textContaining('Allow Ark'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await settle(t);
    await t.tap(find.text('Update'));
    await settle(t);
    expect(native.installs.length, 2);
    expect(t.takeException(), isNull);
  });

  testWidgets('a bad connection only makes it slower, and one file at most stays', (t) async {
    final ark = await open(t, phone, samples: false), file = [for (var i = 0; i < 5000; i++) i % 251], from = <int>[];
    var works = false;
    Updates make(int build) => Updates(ark, build: build, windows: false, portable: false, waits: const [Duration.zero, Duration.zero], ask: () async => release(12, file), fetch: (_, at) async {
          from.add(at);
          if (!works && from.length > 2) throw const SocketException('gone');
          // Breaks off after 1000 more, or says nothing more at all.
          Stream<List<int>> some() async* {
            yield file.sublist(at, works ? file.length : at + 1000);
            if (!works) throw const HttpException('broken');
          }
          return (at, some());
        });
    List<String> kept() => [for (final f in Directory('${ark.folder}/update').listSync()) f.path.split('/').last];
    final u = make(11);
    addTearDown(u.dispose);
    await t.runAsync(() async {
      await Directory('${ark.folder}/update').create();
      await File('${ark.folder}/update/ark-9-old.apk').writeAsString('old');
      await u.look();
      expect(kept(), isEmpty, reason: 'an older one goes');
      await u.get();
      expect((u.ready, u.going), (false, null));
      expect(from, [0, 1000, 2000, 2000, 2000]);
      expect(u.said, contains('goes on from there'));
      expect(u.had, .4);
    });
    // Ark was closed meanwhile; the next one goes on.
    final v = make(11);
    addTearDown(v.dispose);
    await t.runAsync(() async {
      await v.look();
      expect(v.had, .4);
      works = true;
      await v.get();
      expect((from.last, v.ready), (2000, true));
      expect(kept().single, endsWith('.apk'));
      // Opened again before it's put in: still ready.
      final w = make(11);
      await w.look();
      expect(w.ready, isTrue);
      w.dispose();
      // Once it's in, nothing stays.
      final x = make(12);
      await x.look();
      expect(kept(), isEmpty);
      x.dispose();
    });
  });

  testWidgets('a download can be stopped, and what was changed on the disk is never put in', (t) async {
    final native = TestNative(), ark = await open(t, phone, samples: false, native: native), file = List.filled(5000, 7);
    late Updates u;
    var stop = true;
    u = Updates(ark, build: 11, windows: false, portable: false, ask: () async => release(12, file), fetch: (_, at) async => (0, () async* {
          yield file.sublist(0, 2000);
          if (stop) u.stop();
          yield file.sublist(2000);
        }()));
    addTearDown(u.dispose);
    await t.runAsync(() async {
      await u.look();
      await u.get();
      expect((u.ready, u.going, u.said, u.had), (false, null, '', 0));
      expect(Directory('${ark.folder}/update').listSync(), isEmpty);
      stop = false;
      await u.get();
      expect(u.ready, isTrue);
      final f = Directory('${ark.folder}/update').listSync().single as File;
      await f.writeAsBytes([...file]..[3] = 1);
      expect(await u.put(), contains('damaged'));
      expect((u.ready, f.existsSync(), native.installs.length), (false, false, 0));
    });
  });

  testWidgets('a download that hangs is stopped at once', (t) async {
    final ark = await open(t, phone, samples: false), file = List.filled(5000, 7);
    for (final bytes in [Stream.fromFuture(Completer<List<int>>().future), null]) {
      final u = Updates(ark, build: 11, windows: false, portable: false, ask: () async => release(12, file), fetch: (_, at) => bytes == null ? Completer<(int, Stream<List<int>>)>().future : Future.value((0, bytes)));
      addTearDown(u.dispose);
      await t.runAsync(() async {
        await u.look();
        final all = u.get();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(u.going, 0);
        u.stop();
        await all.timeout(const Duration(seconds: 2));
        expect((u.ready, u.going, u.said), (false, null, ''));
      });
    }
  });

  testWidgets('a device that\'s behind says so, and so does the one with a newer file', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false);
    expect(find.text('Update Ark on this device'), findsNothing);
    ark.updates.behind = arkFormat + 1;
    await settle(t);
    expect(find.text('Update Ark on this device').hitTestable(), findsOneWidget);
    expect(find.textContaining('Nothing is lost'), findsOneWidget);
    ark.updates.newer = Newer(99, 'Ark 0.${arkFormat + 1}.0 (build 99)', '', Uri.parse(Newer.page), 1000000, '0' * 64);
    ark.updates.behind = null;
    await settle(t);
    expect(find.textContaining('update every device'), findsOneWidget);
    ark.updates.newer = Newer(99, 'Ark 0.$arkFormat.9 (build 99)', '', Uri.parse(Newer.page), 1000000, '0' * 64);
    ark.updates.behind = arkFormat + 1;
    ark.updates.behind = null;
    await settle(t);
    expect(find.textContaining('update every device'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
