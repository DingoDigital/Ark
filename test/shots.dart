import 'dart:io';
import 'dart:ui' as ui;

import 'package:ark/ark.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'jw/made_up.dart';
import 'try_ark.dart';

/// Pictures of every screen, to look at: `SHOTS=<folder> flutter test test/shots.dart`.
void main() {
  final to = Platform.environment['SHOTS']!;
  setUpAll(() async {
    final sdk = File(Platform.resolvedExecutable).parent.path.split('/bin/cache').first;
    for (final (family, files) in [
      ('Gentium Book Plus', Directory('fonts').listSync().where((f) => f.path.contains('Gentium') && f.path.endsWith('.ttf')).map((f) => f.path)),
      ('Noto Sans', Directory('fonts').listSync().where((f) => f.path.contains('NotoSans') && f.path.endsWith('.ttf')).map((f) => f.path)),
      ('MaterialIcons', ['$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']),
    ]) {
      final l = FontLoader(family);
      for (final f in files) {
        l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
      }
      await l.load();
    }
    debugDisableShadows = false;
    shotScale = 1;
  });
  tearDown(() => debugDisableShadows = true);

  Future<void> shot(WidgetTester t, String name) async {
    await settle(t);
    final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer;
    await t.runAsync(() async {
      final i = await layer.toImage(Offset.zero & (t.view.physicalSize));
      File('$to/$name.png').writeAsBytesSync((await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
  }

  for (final (name, size, mode) in const [('phone', Size(390, 844), Brightness.light), ('surface', Size(1280, 800), Brightness.dark)]) {
    testWidgets(name, (t) async {
      debugDisableShadows = false;
      final ark = await open(t, size, mode: mode, bible: true);
      await t.runAsync(() async {
        await ark.save([
          (kind: 'page', id: 'p', fields: {'title': 'A made-up talk', 'text': '# Opening\nAsk a question and **wait**.\n- First point, Romans 12:2\n- Second point, *slowly*\n[x] Find a picture\n[ ] Read it aloud', 'section': 'Talks', 'modified': '2026-12-20T00:00:00Z'}),
          (kind: 'page', id: 'q', fields: {'title': 'Ideas for spring', 'text': 'A walk with everyone', 'section': 'Family', 'modified': '2026-12-22T00:00:00Z'}),
        ]);
        await ark.take(await Ark.look(madeUp()), ours: true);
        await ark.take(await Ark.look(madeUp(device: 'Other', also: (db) => db.execute("update Note set Content = 'Other words' where NoteId = 1"))), ours: false);
      });
      await shot(t, '$name-1-library');
      if (size.width < 800) {
        await t.scrollUntilVisible(find.text('Romans 12'), 300, scrollable: find.byType(Scrollable).first);
        await shot(t, '$name-1b-library-end');
        await t.drag(find.byType(Scrollable).first, const Offset(0, 3000));
        await settle(t);
        await t.tap(find.text('Ro'));
        await shot(t, '$name-2-chapter');
      }
      await t.tap(find.text('What shapes my thinking').last);
      await shot(t, '$name-3-note');
      await t.tap(find.byType(BackButton).last);
      await settle(t);
      if (size.width < 800) {
        await t.tap(find.byType(BackButton).last);
        await settle(t);
      }
      await t.tap(find.text('Pages').last);
      await shot(t, '$name-4-pages');
      await t.tap(find.text('A made-up talk'));
      await shot(t, '$name-5-page');
      await t.tap(find.byType(BackButton).last);
      await settle(t);
      await t.tap(find.text('Backups').last);
      await shot(t, '$name-6-backups');
      await t.tap(find.text('1 question for you'));
      await shot(t, '$name-7-question');
      debugDisableShadows = true;
    });
  }
  testWidgets('welcome', (t) async {
    await open(t, const Size(390, 844), fresh: true);
    await shot(t, 'phone-0-welcome');
  });
}
