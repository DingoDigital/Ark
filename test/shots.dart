import 'dart:io';
import 'dart:ui' as ui;

import 'package:ark/ark.dart';
import 'package:ark/mark_bar.dart';
import 'package:ark/boat.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/reading.dart';
import 'package:ark/rich.dart';
import 'package:ark/verse_box.dart';
import 'package:flutter/gestures.dart';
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
      ('Nunito', Directory('fonts').listSync().where((f) => f.path.contains('Nunito') && f.path.endsWith('.ttf')).map((f) => f.path)),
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

  for (final (name, size, mode) in const [('phone', Size(390, 844), Brightness.light), ('phone-dark', Size(390, 844), Brightness.dark), ('surface', Size(1280, 800), Brightness.light), ('surface-dark', Size(1280, 800), Brightness.dark)]) {
    testWidgets(name, (t) async {
      debugDisableShadows = false;
      final wide = size.width > 800, ark = await open(t, size, mode: mode, bible: true);
      const rich = [
        {'insert': 'Opening'}, {'insert': '\n', 'attributes': {'header': 1}}, {'insert': 'Ask a question and '}, {'insert': 'wait', 'attributes': {'bold': true}}, {'insert': '. Read Gen 1:1-5 slowly, then Ge 1:9, 10; Leviticus 5:2-5.\nFirst point, Rom. 12:2'},
        {'insert': '\n', 'attributes': {'list': 'bullet'}}, {'insert': 'Second point, '}, {'insert': 'slowly', 'attributes': {'italic': true}}, {'insert': '\n', 'attributes': {'list': 'bullet'}}, {'insert': 'Find a picture'}, {'insert': '\n', 'attributes': {'list': 'checked'}}, {'insert': 'Read it aloud'}, {'insert': '\n', 'attributes': {'list': 'unchecked'}}, //
      ];
      await t.runAsync(() async {
        final r = Rich.ops(rich);
        await ark.savePage('p', title: 'A made-up talk', text: r.text, rich: r.kept, section: 'Talks', add: {'Talks'});
        await ark.savePage('q', title: 'Ideas for spring', text: 'A walk with everyone', section: 'Family');
        await ark.saveNote('formatted', title: 'Made-up and formatted', text: r.text, rich: r.kept, colour: 3, put: const Put(Place.verse(45, 12), block: [2, 2]), add: {'Talks', 'Kindness'});
        await ark.take(await Ark.look(madeUp()), ours: true);
        await ark.take(await Ark.look(madeUp(device: 'Other', also: (db) => db.execute("update Note set Content = 'Other words' where NoteId = 1"))), ours: false);
      });
      Future<void> tab(String s) async {
        for (var i = 0; i < 12 && find.text(s).hitTestable().evaluate().isEmpty; i++) {
          await t.drag(find.byType(CustomScrollView).hitTestable().first, const Offset(0, -150));
          await settle(t);
        }
        await t.tap(find.text(s).hitTestable().last);
        await settle(t);
      }

      Future<void> back() async {
        await t.binding.handlePopRoute();
        await settle(t);
      }

      await shot(t, '$name-01-home');
      await tab('Bible');
      await shot(t, '$name-02-bible');
      if (!wide) await tab('Ro');
      await shot(t, '$name-03-chapter');
      await t.tap(find.bySemanticsLabel('Verse 2, write a note').hitTestable().first);
      await shot(t, '$name-04-new-note');
      await tab('Library');
      await shot(t, '$name-05-library');
      await t.drag(find.byType(ListView).hitTestable().first, const Offset(0, -900));
      await settle(t);
      for (var i = 0; i < 20 && find.text('Enjoy Life Forever!').hitTestable().evaluate().isEmpty; i++) {
        await t.drag(find.byType(ListView).hitTestable().first, const Offset(0, 200));
        await settle(t);
      }
      await t.tap(find.text('Enjoy Life Forever!').hitTestable().last);
      await settle(t, until: () => find.text('A Made-up Article').evaluate().isNotEmpty);
      await shot(t, '$name-06-publication');
      await tab('A Made-up Article');
      await settle(t, until: () => find.byType(MarkedText).evaluate().isNotEmpty);
      await shot(t, '$name-07-article');
      await tab('Notes');
      await shot(t, '$name-08-notes');
      await tab('Made-up and formatted');
      await shot(t, '$name-09-note-read');
      await t.runAsync(() => ark.choose('bubbles', true));
      await shot(t, '$name-10-note-bubbles');
      await tab('Genesis 1:9, 10');
      await shot(t, '$name-11-verse-box');
      await t.drag(find.descendant(of: find.byType(VerseBox), matching: find.byType(Scrollable)), const Offset(0, 30));
      await shot(t, '$name-12-verse-box-scrolled');
      await t.tap(find.byTooltip('Close').hitTestable());
      await t.runAsync(() => ark.choose('bubbles', false));
      await settle(t);
      await t.tap(find.byTooltip('Write').hitTestable());
      await shot(t, '$name-13-note-write');
      if (!wide) await back();
      await tab('A made-up talk');
      await shot(t, '$name-14-page-read');
      await t.tap(find.byTooltip('Write').hitTestable());
      await shot(t, '$name-15-page-write');
      if (!wide) await back();
      await tab('Settings');
      await shot(t, '$name-16-settings');
      for (final s in ['JW Library', 'Look', 'Reading', 'Editor', 'Devices']) {
        await tab(s);
        await shot(t, '$name-17-$s');
        if (!wide) await back();
      }
      debugDisableShadows = true;
    });
  }
  // Highlighting, step by step, with the movement caught on its way.
  for (final (name, size, mode) in const [('mark-phone', Size(390, 844), Brightness.dark), ('mark-surface', Size(1280, 800), Brightness.light)]) {
    testWidgets(name, (t) async {
      debugDisableShadows = false;
      final ark = await open(t, size, mode: mode, bible: true);
      Future<void> now(String n) async {
        final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer;
        await t.runAsync(() async {
          final i = await layer.toImage(Offset.zero & (t.view.physicalSize));
          File('$to/$n.png').writeAsBytesSync((await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        });
      }

      await t.tap(find.text('Bible').hitTestable().last);
      await settle(t);
      if (size.width < 800) {
        await t.tap(find.text('Ro'));
        await settle(t);
      }
      MarkedTextState verse(int v) => find.byType(MarkedText).evaluate().map((e) => (e as StatefulElement).state as MarkedTextState).firstWhere((s) => s.widget.block.pid == v);
      Rect word(int v, String w) => verse(v).place(verse(v).widget.block.text.indexOf(w), verse(v).widget.block.text.indexOf(w) + w.length)!;
      final g = await t.startGesture(word(4, 'words').center, kind: size.width < 800 ? PointerDeviceKind.touch : PointerDeviceKind.mouse);
      await t.pump(const Duration(milliseconds: 700));
      await g.moveTo(word(4, 'often').center);
      await t.pump(const Duration(milliseconds: 50));
      await g.up();
      await settle(t);
      await shot(t, '$name-1-chosen');
      final before = ark.records.of('mark').length;
      await t.tap(find.descendant(of: find.byType(MarkBar), matching: find.bySemanticsLabel('Green')));
      for (var i = 0; i < 40 && ark.records.of('mark').length == before; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await t.pump();
      }
      await t.pump();
      await t.pump(const Duration(milliseconds: 210));
      await now('$name-2-drawing');
      await settle(t);
      await t.tapAt(word(4, 'stand').center);
      await settle(t);
      await shot(t, '$name-3-tapped');
      await t.tap(find.byTooltip('Write a note on it'));
      await settle(t);
      await t.pump(const Duration(milliseconds: 300));
      await shot(t, '$name-4-note');
      debugDisableShadows = true;
    });
  }
  testWidgets('sailing', (t) async {
    await open(t, const Size(390, 844), fresh: true);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(home: Center(child: Wrap(children: [for (final x in [.12, .3, .5, .7, .88, 1.0]) SizedBox(width: 370, height: 135, child: CustomPaint(painter: Boat.at(x)))]))));
    await shot(t, 'sailing');
    debugDisableShadows = true;
  });
  testWidgets('welcome', (t) async {
    await open(t, const Size(390, 844), fresh: true);
    await shot(t, 'phone-00-welcome');
    debugDisableShadows = true;
  });
}
