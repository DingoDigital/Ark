import 'dart:convert';
import 'dart:io';
import 'dart:math' show sin;
import 'dart:ui' as ui;

import 'package:ark/prepare.dart';
import 'package:ark/welcome.dart' show ownerSays;
import 'package:ark/along.dart';
import 'package:ark/catching.dart';
import 'package:ark/title_bar.dart';
import 'package:ark/answer.dart';
import 'package:ark/daily.dart';
import 'package:ark/daily_page.dart';
import 'package:ark/proof.dart';
import 'package:ark/safe.dart';
import 'package:ark/taking_out.dart';
import 'package:ark/written.dart';
import 'package:ark/ark.dart';
import 'package:ark/go.dart';
import 'package:ark/book_map.dart';
import 'package:ark/bible_looks.dart';
import 'package:ark/chapter.dart' show BibleButton, ChapterPage;
import 'package:ark/finder.dart';
import 'package:ark/library.dart' show ArticlePage;
import 'package:ark/mark_bar.dart';
import 'package:ark/motion.dart' show Tick;
import 'package:ark/page_view.dart';
import 'package:ark/options.dart';
import 'package:ark/parts.dart' show Line;
import 'package:ark/boat.dart';
import 'package:ark/backups.dart';
import 'package:ark/bubble.dart';
import 'package:ark/desktop.dart';
import 'package:ark/go.dart' show Go;
import 'package:ark/history.dart';
import 'package:ark/jw/folder.dart';
import 'package:ark/notes.dart';
import 'package:ark/vault/change.dart' show Change;
import 'package:ark/joining.dart';
import 'package:ark/player.dart';
import 'package:ark/vault/join.dart';
import 'package:ark/inside.dart' show LaidView;
import 'package:ark/jw/place.dart';
import 'package:ark/reading.dart';
import 'package:ark/rich.dart';
import 'package:ark/scripture.dart' show citesIn;
import 'package:ark/tags.dart';
import 'package:ark/playlist.dart';
import 'package:ark/vault/vault.dart' show NewerArk;
import 'package:ark/twin.dart';
import 'package:ark/talk.dart';
import 'package:ark/writing.dart' show PageEditor, SheetField;
import 'package:ark/update.dart';
import 'package:ark/verse_box.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';

import 'jw/made_up.dart';
import 'inside_test.dart' show madeUpPicture;
import 'made_up_pubs.dart' as pubs;
import 'jw/folder_test.dart' show does, note, running;
import 'package:image/image.dart' as img;
import 'clouds_test.dart' show TestStore;
import 'recorder_test.dart' show FakeEars, Mic, madeUpTalk;
import 'package:ark/audio.dart' show AudioPage;
import 'package:ark/ears.dart' show Heard;
import 'package:ark/recording.dart';
import 'catching_test.dart' show dot;
import 'made_up_pubs.dart' show LongStudy;
import 'try_ark.dart';
import 'vault/join_test.dart' show TestRooms;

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

  Future<void> shot(WidgetTester t, String name, {bool now = false}) async {
    if (!now) await settle(t);
    final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer;
    await t.runAsync(() async {
      final i = await layer.toImage(Offset.zero & (t.view.physicalSize));
      File('$to/$name.png').writeAsBytesSync((await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
  }

  for (final (name, size, mode) in const [('phone', Size(390, 844), Brightness.light), ('small', Size(360, 640), Brightness.light), ('tab', Size(600, 960), Brightness.light), ('phone-dark', Size(390, 844), Brightness.dark), ('surface', Size(1280, 800), Brightness.light), ('surface-dark', Size(1280, 800), Brightness.dark), ('tablet', Size(820, 1180), Brightness.light), ('landscape', Size(844, 390), Brightness.light)]) {
    testWidgets(name, (t) async {
      // small: an old phone, with big letters.
      debugDisableShadows = false;
      TitleBar.on = size.width > 900;
      final wide = size.width > 900, ark = await open(t, size, mode: mode, bible: true, text: name == 'small' ? 1.35 : 1, sound: Mic(), shelf: (Platform.environment['ONLY'] ?? '').contains('meeting') ? LongStudy.new : null);
      const rich = [
        {'insert': 'Opening'}, {'insert': '\n', 'attributes': {'header': 1}}, {'insert': 'Ask a question and '}, {'insert': 'wait', 'attributes': {'bold': true}}, {'insert': '. Read Gen 1:1-5 slowly, then Ge 1:9, 10; Leviticus 5:2-5.\nFirst point, Rom. 12:2'},
        {'insert': '\n', 'attributes': {'list': 'bullet'}}, {'insert': 'Second point, '}, {'insert': 'slowly', 'attributes': {'italic': true}}, {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}}, {'insert': 'And what comes of it'}, {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 2}}, {'insert': 'Find a picture'}, {'insert': '\n', 'attributes': {'list': 'checked'}}, {'insert': 'Read it aloud'}, {'insert': '\n', 'attributes': {'list': 'unchecked'}}, //
      ];
      await t.runAsync(() async {
        final r = Rich.ops(rich);
        await ark.savePage('p', title: 'A made-up talk', text: r.text, rich: r.kept, section: 'Talks', add: {'Talks'});
        final c = Rich.ops(const [{'insert': 'The tabernacle'}, {'insert': '\n', 'attributes': {'list': 'checked'}}, {'insert': 'How Paul travelled'}, {'insert': '\n', 'attributes': {'list': 'unchecked'}}, {'insert': 'Proverbs, one a day'}, {'insert': '\n', 'attributes': {'list': 'unchecked'}}]);
        await ark.savePage('st', title: 'Personal study ideas', text: c.text, rich: c.kept, section: 'Talks', sticky: true, colour: 1);
        await ark.savePage('r', title: 'Opening words', text: 'Short', section: 'Talks/Public talks');
        await ark.addAudio(Uint8List(4200000), 'Practice, first time', 'm4a', length: const Duration(minutes: 12, seconds: 8));
        await ark.addAudio(Uint8List(900000), 'A made-up talk', 'mp3', length: const Duration(minutes: 31));
        await ark.addOwn('A letter of my own.txt', Uint8List.fromList(utf8.encode('A made-up letter\n\nWith a second part')));
        await ark.savePage('q', title: 'Ideas for spring', text: 'A walk with everyone', section: 'Family');
        await ark.saveNote('formatted', title: 'Made-up and formatted', text: r.text, rich: r.kept, colour: 3, put: const Put(Place.verse(45, 12), block: [2, 2]), add: {'Talks', 'Kindness'});
        await ark.take(await Ark.look(madeUp()), ours: true);
        await ark.take(await Ark.look(madeUp(device: 'Other', also: (db) => db.execute('update UserMark set ColorIndex = 5 where UserMarkId = 1; update Bookmark set BlockIdentifier = 5'))), ours: false);
      });
      Future<void> tab(String s) async {
        for (var i = 0; i < 12 && find.text(s).hitTestable().evaluate().isEmpty; i++) {
          final list = find.byType(CustomScrollView).hitTestable();
          await t.drag(list.evaluate().isEmpty ? find.byType(Scrollable).hitTestable().last : list.first, const Offset(0, -150));
          await settle(t);
        }
        await t.tap(find.text(s).hitTestable().last);
        await settle(t);
      }

      Future<void> back() async {
        await t.binding.handlePopRoute();
        await settle(t);
      }

      // One screen at a time, so what goes wrong on one doesn't hide the rest.
      final only = Platform.environment['ONLY'];
      Future<void> part(String n, Future<void> Function() f) async {
        if (only != null && !only.split(',').contains(n)) return;
        await f();
      }

      Future<void> go(String n) async {
        if (find.byKey(ValueKey('tab $n')).evaluate().isNotEmpty) {
          await t.tap(find.byKey(ValueKey('tab $n')));
        } else {
          final i = ['Home', 'Bible', 'Library', 'Notes'].indexOf(n);
          await t.tap(find.byType(NavigationDestination).at(i < 0 ? 4 : i));
          await settle(t);
          if (i < 0) await t.tap(find.widgetWithText(Line, n).last);
        }
        await settle(t);
      }

      await part('home', () => shot(t, '$name-01-home'));
      // What's in a playlist, opened.
      await part('playlist', () async {
        await t.runAsync(() async {
          final p = img.Image(width: 240, height: 160);
          for (final at in p) {
            at.setRgb(210 - at.y ~/ 2, 180 - at.x ~/ 3, 120 + at.y ~/ 2);
          }
          final part = await ark.vault.keepFile(img.encodePng(p));
          await ark.save([
            for (final id in const ['one', 'two']) (kind: 'media', id: id, fields: {'name': '$id.png', 'path': '$id.png', 'type': 'image/png', 'parts': [part]}),
            (kind: 'list', id: 'A made-up talk list', fields: {'on': true, 'order': ['a', 'v', 'b']}),
            for (final (id, label, file) in const [('a', 'A made-up map', 'one'), ('b', 'A made-up chart', 'two')])
              (kind: 'listed', id: 'A made-up talk list|$id', fields: {'item': {'Label': label}, 'picture': file, 'files': [{'hash': file}], 'at': const <Object>[], 'marks': const <Object>[]}),
            (kind: 'listed', id: 'A made-up talk list|v', fields: {'item': {'Label': 'A made-up video'}, 'picture': 'one', 'files': const <Object>[], 'at': [{'place': const Place(symbol: 'jwbvod25', track: 13, type: 3, language: 0).key, 'BaseDurationTicks': 1800000000}], 'marks': const <Object>[]}),
          ]);
        });
        await go('Browse');
        await settle(t, until: () => find.text('A made-up talk list').evaluate().isNotEmpty);
        if (find.text('A made-up map').evaluate().isEmpty) await tab('A made-up talk list');
        await settle(t);
        await shot(t, '$name-60-list');
        await t.ensureVisible(find.text('A made-up chart'));
        await settle(t);
        await t.tap(find.text('A made-up map'));
        await settle(t, until: () => find.byType(Pictures).evaluate().isNotEmpty && find.byType(CircularProgressIndicator).evaluate().isEmpty);
        await shot(t, '$name-61-picture');
        await back();
        await tab('A made-up video');
        await shot(t, '$name-62-video');
        await back();
      });
      // Settings: looking for one, the page it's on, the evening, the order of
      // the buttons; and the olive branch.
      await part('evening', () async {
        await shot(t, '$name-70-home');
        await go('Settings');
        await shot(t, '$name-71-settings');
        await t.enterText(find.widgetWithText(TextField, 'Search settings'), 'dark');
        await shot(t, '$name-72-found');
        await t.enterText(find.widgetWithText(TextField, 'Search settings'), '');
        await settle(t);
        await t.runAsync(() => ark.choose('warm', true));
        await t.runAsync(() => ark.choose('sun city', 'Europe/Rome'));
        await t.runAsync(ark.followSun);
        await tab('Appearance');
        await shot(t, '$name-73-look');
        await t.runAsync(() => ark.setTheme(ThemeMode.system));
        ark.evening.trying = 1;
        await shot(t, '$name-74-warmest');
        ark.evening.trying = .6;
        await shot(t, '$name-75-warm');
        ark.evening.trying = null;
        await settle(t);
        if (!wide) await back();
        await tab('Safety');
        await shot(t, '$name-76-safety');
        if (!wide) await back();
        await tab('Updates');
        await shot(t, '$name-77-updates');
        if (!wide) await back();
        await tab('Notes and writing');
        await shot(t, '$name-78-notes');
        await tab('Order of the buttons');
        await shot(t, '$name-79-order');
      });
      // Another device has an Ark this one can't follow; and its own notes were
      // last used by one. (The last picture of its run: Ark is closed after it.)
      await part('behind', () async {
        await t.runAsync(() => ark.savePage('newer', title: 'With something newer', text: 'Before  after', rich: jsonEncode(const [{'insert': 'Before '}, {'insert': {'map': 'x'}}, {'insert': ' after'}, {'insert': '\n'}])));
        ark.updates.behind = 14;
        await shot(t, '$name-95-behind');
        await go('Notes');
        await tab('With something newer');
        await shot(t, '$name-96-part');
        if (!wide) await back();
        ark.problem = const NewerArk(14).message;
        ark.stage = Stage.failed;
        ark.notifyListeners(); // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
        await shot(t, '$name-97-failed');
        ark.stage = Stage.open;
        ark.notifyListeners(); // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      });
      // Writing with the keyboard up, in the text and on the note's own page;
      // the settings that go with it, and a large box.
      await part('typing', () async {
        await t.runAsync(() => ark.saveNote('typed', title: 'What this verse says to me', text: 'It starts with how I think. Compare Rom 12:2.\nThen what I do about it.', colour: 3, put: const Put(Place.verse(45, 12), block: [2, 9])));
        final where = Go.of(t.element(find.byType(Scaffold).last)), note = find.textContaining('Then what I do', findRichText: true);
        where.verse(45, 12, 9);
        await settle(t);
        await Scrollable.ensureVisible(t.element(note.first), alignment: .7);
        await shot(t, '$name-80-read');
        await t.tapAt(t.getRect(note.first).centerLeft + const Offset(90, 0));
        await settle(t);
        await shot(t, '$name-81-tapped');
        if (!wide) t.view.viewInsets = FakeViewPadding(bottom: (size.height < 500 ? 200 : 310) * t.view.devicePixelRatio);
        await shot(t, '$name-82-keyboard');
        final q = t.widget<SheetField>(find.byType(SheetField)).sheet.control;
        for (var i = 0; i < 12; i++) {
          final end = q.document.length - 1;
          q.replaceText(end, 0, '\nLine ${i + 1} of what I add', TextSelection.collapsed(offset: end + '\nLine ${i + 1} of what I add'.length));
          await t.pumpAndSettle();
        }
        await shot(t, '$name-83-lines');
        t.view.viewInsets = FakeViewPadding.zero;
        await settle(t);
        await t.tap(find.byTooltip('Close').hitTestable().first);
        await settle(t);
        await go('Notes');
        await tab('What this verse says to me');
        await shot(t, '$name-84-page');
        if (find.byTooltip('Write').hitTestable().evaluate().isNotEmpty) await t.tap(find.byTooltip('Write').hitTestable());
        await settle(t);
        if (!wide) t.view.viewInsets = FakeViewPadding(bottom: (size.height < 500 ? 200 : 310) * t.view.devicePixelRatio);
        await shot(t, '$name-85-page-writing');
        t.view.viewInsets = FakeViewPadding.zero;
        await settle(t);
        await t.tap(find.byTooltip('More to do').hitTestable().first);
        await shot(t, '$name-86-menu');
        await back();
        if (!wide) await back();
        if (wide) {
          await tab('What this verse says to me');
          await t.tap(find.byTooltip('The whole screen').hitTestable());
          await shot(t, '$name-87-whole');
          await back();
        }
        await tab('A made-up talk');
        await shot(t, '$name-88-study');
      });
      await part('sets', () async {
        await go('Settings');
        await shot(t, '$name-90-settings');
        for (final (i, s) in const ['Reading', 'Notes and writing'].indexed) {
          await tab(s);
          await shot(t, '$name-9${i + 1}-$s');
          if (!wide) await back();
        }
        await t.runAsync(() => ark.choose('box scale', 1.6));
        final where = Go.of(t.element(find.byType(Scaffold).last));
        where.open(ark.refs('Gen 1:5, 6').single.to);
        await shot(t, '$name-93-large-box');
      });
      // Long notes and many of them, beside the text, hidden, and one written on
      // the whole window with mistakes in it.
      await part('beside', () async {
        String some(int n) => [for (var i = 0; i < n; i++) 'A sentence of a long note, number ${i + 1}, that goes on for a while. ${i == 1 ? 'Compare Deuteronomy 12:5.' : ''}'].join('\n');
        await t.runAsync(() async {
          for (final (v, n) in const [(1, 14), (2, 3), (3, 9), (4, 1), (9, 12)]) {
            await ark.saveNote('long $v', title: 'Long note on verse $v', text: some(n), colour: v % 6 + 1, put: Put(const Place.verse(5, 6), block: [2, v]));
          }
        });
        final where = Go.of(t.element(find.byType(Scaffold).last));
        where.verse(5, 6);
        await shot(t, '$name-60-beside');
        final more = find.bySemanticsLabel('Show the whole note').hitTestable();
        if (more.evaluate().isNotEmpty) await t.tap(more.first);
        await shot(t, '$name-61-unfolded');
        await t.tap(find.byTooltip('Hide the notes').hitTestable());
        await shot(t, '$name-62-hidden');
        await t.tap(find.byTooltip('Show the notes').hitTestable());
        await settle(t);
        await t.ensureVisible(find.text('Long note on verse 2'));
        await settle(t);
        await t.tap(find.text('Long note on verse 2').hitTestable());
        await shot(t, '$name-63-open');
        await t.ensureVisible(find.byTooltip('Write on the whole screen'));
        await settle(t);
        await t.tap(find.byTooltip('Write on the whole screen').hitTestable());
        await settle(t);
        final q = t.widget<SheetField>(find.byType(SheetField).hitTestable().first).sheet.control;
        q.replaceText(0, 0, 'I recieve a apple in Deuteronomy 12:5, teh colour of the color. ', const TextSelection.collapsed(offset: 64));
        await shot(t, '$name-64-whole');
        final e = t.getRect(find.byType(SheetField).hitTestable().first);
        await t.tapAt(e.topLeft + const Offset(40, 14));
        await shot(t, '$name-65-word');
        await t.tapAt(e.topLeft + const Offset(250, 14));
        await shot(t, '$name-66-tap');
        await back();
        await back();
        await t.runAsync(() => ark.save([
              for (final (i, title) in const ['“Made-up words stand here.”', 'A title of my own', 'Made-up words stand here, and what they mean to me'].indexed) ...[
                (kind: 'mark', id: 'q$i', fields: {'colour': i + 1, 'place': const Place.verse(8, 1).key, 'words': [[2, i * 2 + 1, 0, 6]], 'style': 0, 'version': 1}),
                (kind: 'note', id: 'q$i', fields: {'mark': 'q$i', 'place': const Place.verse(8, 1).key, 'block': [2, i * 2 + 1], 'title': title, 'text': 'What I think about it.', 'created': '2026-12-30T00:00:00Z', 'modified': '2026-12-30T00:00:00Z'}),
              ],
            ]));
        where.verse(8, 1);
        await settle(t);
        await shot(t, '$name-70-titles');
        await t.tap(find.textContaining('What I think', findRichText: true).hitTestable().first);
        await shot(t, '$name-71-title-open');
        await back();
        final many = [for (var i = 1; i <= 26; i++) 'Gen 1:$i'].join(', ');
        await t.runAsync(() => ark.saveNote('many', title: 'Many scriptures', text: 'See Rom 12:2 and w26.01 2 ¶1 and $many.', put: const Put(Place.verse(6, 1))));
        ark.updates.newer = Newer(99, 'Ark 0.99', '', Uri.parse(Newer.page), 1, '0' * 64);
        ark.updates.notifyListeners(); // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
        where.verse(6, 1);
        await settle(t);
        await shot(t, '$name-67-many');
        final whole = find.bySemanticsLabel('Show the whole note').hitTestable();
        if (whole.evaluate().isNotEmpty) await t.tap(whole.first);
        await settle(t);
        final fold = find.textContaining(' references').hitTestable();
        await shot(t, '$name-67-fold');
        if (fold.evaluate().isNotEmpty) await t.tap(fold.first);
        await shot(t, '$name-68-unfolded');
        where.open(ark.refs('Gen 1:5, 6').single.to);
        await settle(t);
        final verses = t.state<ScrollableState>(find.descendant(of: find.byType(VerseBox), matching: find.byType(Scrollable)).first).position;
        await shot(t, '$name-69-verses');
        verses.jumpTo(verses.pixels - 50);
        await shot(t, '$name-69-verses-up');
        await t.tap(find.byTooltip('Close').hitTestable().last);
        await settle(t);
        await back();
      });
      await part('looks', () async {
        await go('Bible');
        await t.tap(find.byTooltip('How it looks').hitTestable());
        await settle(t);
        await shot(t, '$name-02b-bible-looks');
        await t.runAsync(() async {
          await ark.choose('bible look', 2);
          await ark.choose('book names', true);
        });
        t.state<NavigatorState>(find.byType(Navigator).first).pop();
        await settle(t);
        await shot(t, '$name-02c-bible-names');
        Go.of(t.element(find.byType(BookMap))).whole!(ChaptersPage(ark: ark, book: 40)).ignore();
        await settle(t);
        await shot(t, '$name-02d-bible-chapters');
        await tab('5');
        await shot(t, '$name-02e-bible-text');
        await t.runAsync(() => ark.choose('bible look', 0));
      });
      await part('bible', () async {
        await go('Bible');
        await shot(t, '$name-02-bible');
        if (!wide) await tab('Ro');
        await shot(t, '$name-03-chapter');
        if (wide) {
          final v = find.byType(MarkedText).hitTestable().at(2), a = t.getTopLeft(v) + const Offset(60, 14);
          await t.tapAt(a, buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
          await shot(t, '$name-03b-verse-menu');
          await t.tapAt(const Offset(1100, 700));
          await settle(t);
          final g = await t.startGesture(a, kind: PointerDeviceKind.mouse);
          await g.moveBy(const Offset(120, 0));
          await g.up();
          await shot(t, '$name-03c-chosen');
          await t.tapAt(a + const Offset(50, 0), buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
          await shot(t, '$name-03d-chosen-menu');
          await t.tapAt(const Offset(1100, 700));
          await settle(t);
        }
        await t.tap(find.bySemanticsLabel('Verse 2, write a note').hitTestable().first);
        await shot(t, '$name-04-new-note');
        await t.tap(find.byType(BibleButton).hitTestable().first);
        await shot(t, '$name-04b-bibles');
        await back();
      });
      await part('library', () async {
        await go('Library');
        await shot(t, '$name-05-library');
        await t.tap(find.text('Ones I use').hitTestable().first);
        await settle(t);
        await shot(t, '$name-05a-library-used');
        await t.tap(find.text('Ones I use').hitTestable().first);
        await settle(t);
        await t.tap(find.text('Watchtower').hitTestable().first);
        await shot(t, '$name-05b-kind');
        await t.enterText(find.byType(TextField).hitTestable(), '2026');
        await settle(t);
        await t.tap(find.text('December 2026').hitTestable().first);
        await settle(t, until: () => find.text('A Made-up Article').evaluate().isNotEmpty);
        await shot(t, '$name-06-publication');
        await tab('A Made-up Article');
        await settle(t, until: () => find.byType(MarkedText).evaluate().isNotEmpty);
        await shot(t, '$name-07-article');
      });
      await part('search', () async {
        await go('Bible');
        await t.tap(find.byTooltip('Search').hitTestable());
        await settle(t);
        await shot(t, '$name-54-search');
        await t.enterText(find.byType(TextField).hitTestable(), 'words');
        await settle(t);
        await shot(t, '$name-55-search-words');
        await t.tap(find.text('Everything').hitTestable());
        await t.enterText(find.byType(TextField).hitTestable(), 'good samaratin lamp');
        await settle(t);
        await shot(t, '$name-55b-search-all');
        await t.enterText(find.byType(TextField).hitTestable(), 'jhon 3 16');
        await settle(t);
        await shot(t, '$name-55c-search-verse');
        await back();
      });
      await part('answers', () async {
        const at = Place(symbol: 'w', issue: 20261200, language: 0, document: 101);
        await t.runAsync(() async {
          await ark.saveAnswer(at, 'tt40', 'A made-up answer, typed in Ark or in JW Library.', title: 'A Made-up Article');
        });
        void open() => t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => ArticlePage(ark: ark, publication: 'w|20261200', document: 101)));
        open();
        await settle(t, until: () => find.byType(AnswerBox).evaluate().isNotEmpty);
        await t.ensureVisible(find.byType(AnswerBox).first);
        await settle(t);
        await shot(t, '$name-50-answer');
        await t.runAsync(() => ark.vault.write([(kind: 'answer', id: '${at.key} tt40', fields: {'text': 'Something else, typed on another device.'})], by: 'other', knowing: const {}));
        await t.runAsync(() => ark.saveNote('again', title: 'Made up', text: ''));
        await settle(t);
        await shot(t, '$name-51-answer-apart');
        await t.tap(find.textContaining('Tap to choose').hitTestable());
        await shot(t, '$name-52-answer-choose');
        await back();
        await back();
        await settle(t);
        await go('Home');
        await tab('2 questions for you');
        await shot(t, '$name-53-answer-questions');
        await back();
      });
      await part('pdf', () async {
        final f = Platform.environment['PDF'], key = (await t.runAsync(() => ark.addOwn('A Made-up Booklet.pdf', f == null ? pubs.pdf() : File(f).readAsBytesSync())))!;
        final own = ark.own.firstWhere((o) => o.key == key), page = own.parts[f == null ? 0 : int.parse(Platform.environment['PAGE'] ?? '2')];
        final at = Place(symbol: key.split('|').first, language: 0, document: page.document);
        await t.runAsync(() async {
          await ark.highlight(Put(at), [[1, 2, 2, 12]], 1);
          final m = await ark.highlight(Put(at), [[1, 2, 16, 22]], 3);
          await ark.saveNote('onpdf', title: 'A made-up note', text: 'On words in the PDF itself.', put: Put(at, block: [1, 2]).on(m, 3));
        });
        await go('Library');
        await shot(t, '$name-20-library-own');
        t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => ArticlePage(ark: ark, publication: key, document: page.document)));
        await settle(t, until: () => find.byType(LivePage).evaluate().isNotEmpty);
        for (var i = 0; i < 12; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await t.pump(const Duration(milliseconds: 60));
        }
        await shot(t, '$name-21-pdf');
        final box = t.getRect(find.byKey(const ValueKey('paper')));
        final g = await t.startGesture(box.topLeft + Offset(box.width * .2, box.width * 153 / 612));
        await t.pump(const Duration(milliseconds: 700));
        await g.moveTo(box.topLeft + Offset(box.width * .5, box.width * 153 / 612));
        await t.pump(const Duration(milliseconds: 50));
        await g.up();
        await shot(t, '$name-22-pdf-chosen');
        await t.tap(find.text('Text').hitTestable());
        await settle(t, until: () => find.byType(MarkedText).evaluate().isNotEmpty);
        await shot(t, '$name-23-pdf-text');
      });
      await part('notes', () async {
        await go('Notes');
        await shot(t, '$name-08-notes');
        deskMenus = wide;
        wide ? await t.tap(find.textContaining('Pray first').hitTestable().first, buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse) : await t.longPress(find.textContaining('Pray first').hitTestable().first);
        await shot(t, '$name-08e-menu');
        await t.tapAt(wide ? const Offset(1262, 640) : const Offset(4, 300));
        await settle(t);
        deskMenus = false;
        await t.tap(find.text('All tags').hitTestable());
        await shot(t, '$name-08b-tags');
        await t.tapAt(wide ? const Offset(1262, 640) : const Offset(4, 300));
        await settle(t);
        await t.tap(find.text('Talks').hitTestable().first);
        await shot(t, '$name-08c-folder');
        await tab('Personal study ideas');
        await shot(t, '$name-08d-sticky');
        await back();
        await back();
      });
      await part('note', () async {
        await go('Notes');
        await tab('Made-up and formatted');
        await shot(t, '$name-09-note-read');
        await tab('Genesis 1:9, 10');
        await shot(t, '$name-11-verse-box');
        await t.tap(find.byTooltip('Close').hitTestable().last);
        await settle(t);
        await t.tap(find.byTooltip('Write').hitTestable());
        await shot(t, '$name-13-note-write');
        deskMenus = wide;
        await t.tap(find.byTooltip('Colour of the note').hitTestable());
        await shot(t, '$name-13b-colour');
        await t.tapAt(wide ? const Offset(1262, 640) : const Offset(4, 300));
        await settle(t);
        final adds = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Add a tag');
        await t.ensureVisible(adds);
        await t.tap(adds);
        await shot(t, '$name-13c-tag');
        if (name == 'small') return;
        await t.tap(find.text('All tags').hitTestable().last);
        await shot(t, '$name-13d-tags');
        await t.tap(find.text('Done').hitTestable().last);
        await settle(t);
        final q = find.byType(QuillEditor).last, w = t.getTopLeft(q) + const Offset(40, 12);
        await t.ensureVisible(q);
        await settle(t);
        wide ? await t.tapAt(w, buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse) : await t.longPressAt(w);
        await shot(t, '$name-13e-words');
        await t.tapAt(wide ? const Offset(1262, 640) : const Offset(4, 300));
        await settle(t);
        deskMenus = false;
        if (!wide) await back();
        await tab('A made-up talk');
        await shot(t, '$name-14-page-read');
        await t.tap(find.byTooltip('Write').hitTestable());
        await shot(t, '$name-15-page-write');
        if (!wide) await back();
      });
      await part('scroll', () async {
        late String id;
        await t.runAsync(() async {
          final p = await ark.addPicture(madeUpPicture(900, 520));
          final r = Rich.ops([
            {'insert': 'The first journey'}, {'insert': '\n', 'attributes': {'header': 2}}, {'insert': 'It began at Antioch, Acts 13:1-3.\n'}, {'insert': p.sized('half').says('A made-up coast').op}, {'insert': '\n'}, //
            {'insert': const TablePart([['Place', 'What happened', 'Verse'], ['Cyprus', 'They spoke from one end to the other', 'Acts 13:6'], ['Lystra', 'A man stood up and walked', 'Acts 14:10']]).op}, {'insert': '\nMore is in here:\n'}, {'insert': const ScrollPart('second').op}, {'insert': '\n'},
          ]);
          await ark.savePage('journeys', title: 'Paul\'s journeys', text: r.text, rich: r.kept, section: 'Talks', add: {'Talks'});
          await ark.savePage('second', title: 'The second journey', text: 'From Antioch again, over land.', under: 'journeys');
          await ark.savePage('third', title: 'The third journey', text: 'Ephesus, most of all.', under: 'journeys');
          await ark.picture(p.file);
          id = 'journeys';
        });
        await go('Notes');
        await shot(t, '$name-30-notes');
        await t.enterText(find.byType(TextField).hitTestable().first, 'words stand verse');
        await shot(t, '$name-31-search');
        await t.enterText(find.byType(TextField).hitTestable().first, '');
        await settle(t);
        t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page(id))));
        await settle(t);
        await settle(t);
        await shot(t, '$name-32-study');
        await t.tap(find.byTooltip('Write').hitTestable());
        await settle(t);
        await t.tap(find.byTooltip('Put something in').hitTestable());
        await shot(t, '$name-33-study-write');
        await t.drag(find.byType(CustomScrollView).hitTestable().last, const Offset(0, -220));
        await settle(t);
        await shot(t, '$name-35-ribbon');
        await t.ensureVisible(find.bySemanticsLabel(RegExp('Change the table')).first);
        await settle(t);
        await t.tap(find.bySemanticsLabel(RegExp('Change the table')).first);
        await shot(t, '$name-34-table');
        await t.tap(find.text('Done'));
        await settle(t);
        await back();
      });
      await part('talk', () async {
        const some = 'These words were made up to fill a paragraph, so there is something to say here beside Romans 12:2. ';
        final r = Rich.ops([
          {'insert': 'Introduction (2 min)'}, {'insert': '\n', 'attributes': {'header': 1}}, {'insert': '${some * 2}\n'}, {'insert': 'Read Matthew 6:33'}, {'insert': '\n', 'attributes': {'list': 'bullet'}}, {'insert': 'Ask what they think'}, {'insert': '\n', 'attributes': {'list': 'bullet'}}, //
          {'insert': 'Why it matters (5 min)'}, {'insert': '\n', 'attributes': {'header': 1}}, {'insert': '${some * 5}\n'}, {'insert': 'What to do (3 min)'}, {'insert': '\n', 'attributes': {'header': 1}}, {'insert': '${some * 4}\n'}, //
        ]);
        await t.runAsync(() => ark.savePage('talk', title: 'Keep on seeking', text: r.text, rich: r.kept, section: 'Talks'));
        t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('talk')))).ignore();
        await settle(t);
        await t.tap(find.byTooltip('More to do').hitTestable());
        await settle(t);
        await shot(t, '$name-A0-talk-menu');
        await t.tap(find.text('Print or share'));
        await settle(t);
        await shot(t, '$name-A1-share');
        t.state<NavigatorState>(find.byType(Navigator).first).pop();
        await settle(t);
        await t.tap(find.byTooltip('More to do').hitTestable());
        await settle(t);
        await t.tap(find.text('Give the talk'));
        await settle(t);
        await t.tap(find.byTooltip('Start the clock'));
        await t.pump(const Duration(milliseconds: 1300));
        await shot(t, '$name-A2-talk');
        await t.tap(find.byTooltip('Stop the clock'));
        await settle(t);
        await t.tap(find.byTooltip('Finish'));
        await settle(t);
        await shot(t, '$name-A3-talk-took');
        await t.tap(find.text('Once more'));
        await settle(t);
        await t.tap(find.byTooltip('Letters, time and recording'));
        await settle(t);
        await shot(t, '$name-A4-talk-set');
        t.state<NavigatorState>(find.byType(Navigator).first).pop();
        await settle(t);
        await t.tap(find.byTooltip('Leave'));
        await settle(t);
        await back();
      });
      // On the platform: a verse over the talk, a dark hall, a clock that was stopped.
      await part('platform', () async {
        const some = 'These words were made up to fill a paragraph, so there is something to say here. ';
        final r = Rich.ops([
          {'insert': 'Introduction (2 min)'}, {'insert': '\n', 'attributes': {'header': 1}}, {'insert': '${some * 2}\n'}, {'insert': 'Read Matthew 6:33'}, {'insert': '\n', 'attributes': {'list': 'bullet'}}, {'insert': 'See w23.04 p. 5'}, {'insert': '\n', 'attributes': {'list': 'bullet'}},
          for (final n in const ['Why it matters to everybody who was ever asked about it (5 min)', 'What to do (3 min)']) ...[{'insert': n}, {'insert': '\n', 'attributes': {'header': 1}}, {'insert': '${some * 6}\n'}],
        ]);
        await t.runAsync(() async {
          await ark.savePage('talk', title: 'Keep on seeking', text: r.text, rich: r.kept, section: 'Talks');
          await ark.choose('talk light', 2);
          await ark.choose('talk letters', 30);
        });
        t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('talk')))).ignore();
        await settle(t);
        await t.tap(find.byTooltip('More to do').hitTestable());
        await settle(t);
        await t.tap(find.text('Its points'));
        await settle(t);
        await shot(t, '$name-P4-points');
        t.state<NavigatorState>(find.byType(Navigator).first).pop();
        await settle(t);
        giveTalk(t.element(find.byType(PageEditor)), ark, ark.study.page('talk')!).ignore();
        await settle(t);
        await shot(t, '$name-P0-before');
        await t.tap(find.byTooltip('Start the clock'));
        await t.pump(const Duration(milliseconds: 900));
        Go.of(t.element(find.byType(TalkPage))).open(citesIn('Matthew 6:33').single);
        await settle(t);
        await shot(t, '$name-P1-verse');
        await t.sendKeyEvent(LogicalKeyboardKey.pageDown);
        await settle(t);
        await t.sendKeyEvent(LogicalKeyboardKey.pageDown);
        await settle(t);
        await t.tap(find.byTooltip('Stop the clock'));
        await settle(t);
        await shot(t, '$name-P2-stopped');
        await t.tap(find.byTooltip('Letters, time and recording').hitTestable().evaluate().isEmpty ? find.byTooltip('Finish') : find.byTooltip('Letters, time and recording'));
        await settle(t);
        await shot(t, '$name-P3-sheet');
        t.state<NavigatorState>(find.byType(Navigator).first).pop();
        await settle(t);
        await t.tap(find.byTooltip('Leave'));
        await settle(t);
        await back();
        // As when the device gave up in the middle.
        await t.runAsync(() async {
          await ark.choose('talk now talk', jsonEncode({'gone': 312, 'left': DateTime.now().millisecondsSinceEpoch, 'spent': [120, 192, 0], 'points': ['Introduction', 'Why', 'What to do'], 'spot': null, 'began': 7}));
          await ark.choose('talk last', 'talk');
        });
        await settle(t);
        await shot(t, '$name-P5-home');
      });
      await part('loose', () async {
        const some = 'These words were made up to fill a paragraph, so there is somthing that goes around whatever lies on the page beside Romans 12:2. ';
        await t.runAsync(() async {
          final p = await ark.addPicture(madeUpPicture(900, 520)), b = Bubble(citesIn('Romans 12:2').single);
          final r = Rich.ops([
            {'insert': 'The first journey'}, {'insert': '\n', 'attributes': {'header': 2}}, //
            {'insert': Placed('a', p.says('A made-up coast'), x: wide ? .62 : .5, y: 1.5, w: wide ? .38 : .5).op}, {'insert': '${some * (wide ? 6 : 3)}\n'}, //
            {'insert': Placed('b', b, x: .3, y: 1.6).op}, {'insert': '${some * 3}\n'}, {'insert': 'First this'}, {'insert': '\n', 'attributes': {'list': 'bullet'}}, //
            {'insert': const Placed('c', TablePart([['Place', 'Verse'], ['Cyprus', 'Acts 13:6'], ['Lystra', 'Acts 14:10']]), x: 0, y: 1.8, w: .48).op}, {'insert': '${some * 3}\n'}, //
            {'insert': 'And then that'}, {'insert': '\n', 'attributes': {'list': 'bullet'}}, {'insert': some}, {'insert': '\n', 'attributes': {'list': 'bullet'}}, {'insert': '$some\n'}, //
          ]);
          await ark.savePage('free', title: 'Paul\'s journeys', text: r.text, rich: r.kept, section: 'Talks', add: {'Talks'});
          await ark.picture(p.file);
        });
        t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('free'))));
        await settle(t);
        await settle(t);
        await shot(t, '$name-90-free-read');
        await t.tap(find.byTooltip('Write').hitTestable());
        await settle(t);
        Scrollable.of(t.element(find.byType(QuillEditor))).position.jumpTo(0);
        await settle(t);
        await shot(t, '$name-91-free-write');
        final g = await t.startGesture(t.getCenter(find.byType(LaidView).first));
        await t.pump(const Duration(milliseconds: 400));
        await g.moveBy(const Offset(-20, 20));
        await t.pump();
        await g.moveBy(wide ? const Offset(-280, 40) : const Offset(-60, 60));
        await t.pump();
        await shot(t, '$name-92-free-held');
        await g.up();
        await shot(t, '$name-93-free-chosen');
        await back();
        await settle(t);
      });
      await part('edit', () async {
        await t.runAsync(() => ark.savePage('es', title: 'A study', text: 'One\tafter a tab\nThink of Genesis 1:3b-4 and w26.02 2 with friends.'));
        t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('es')))).ignore();
        await settle(t);
        Future<void> edit(int at) async {
          final p = t.renderObject<RenderParagraph>(find.descendant(of: find.byType(RichView), matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('Think of'))).first);
          final g = await t.startGesture(p.localToGlobal(p.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + 3)).first.toRect().center));
          await t.pump(const Duration(milliseconds: 700));
          await g.up();
          await settle(t);
        }

        await edit(12);
        await shot(t, '$name-87-edit-menu');
        await t.tap(find.text('Edit the reference'));
        await shot(t, '$name-87b-edit-verse');
        await t.tap(find.text('Genesis').hitTestable().last);
        await shot(t, '$name-87c-chapters');
        await t.tap(find.text('Bible').hitTestable().first);
        await shot(t, '$name-87d-books');
        await t.tap(find.text('Back to it'));
        await settle(t);
        Navigator.of(t.element(find.byType(LinkFinder))).pop();
        await settle(t);
        await edit(32);
        await t.tap(find.text('Edit the reference'));
        await settle(t, until: () => find.textContaining('SOME words').evaluate().isNotEmpty);
        await shot(t, '$name-88-edit-article');
        await t.tap(find.textContaining('SOME words'));
        await shot(t, '$name-88b-paragraph');
        await t.tap(find.text('February'));
        await settle(t, until: () => find.text('Choose an article').evaluate().isNotEmpty);
        await shot(t, '$name-88c-issue');
        await t.tap(find.text('2026'));
        await shot(t, '$name-88d-year');
        Navigator.of(t.element(find.byType(LinkFinder))).pop();
        await settle(t);
        await back();
      });
      await part('twin', () async {
        if (size.width < 720) return;
        await t.runAsync(() => ark.savePage('tw', title: 'A study', text: 'Think of this, and of what comes after it.'));
        t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('tw')))).ignore();
        await settle(t);
        await t.tap(find.byTooltip('Read beside it').hitTestable());
        await shot(t, '$name-95-twin-books');
        await t.tap(find.descendant(of: find.byType(SecondHalf), matching: find.text('Ge')).first);
        await settle(t);
        await t.tap(find.byTooltip('Write').hitTestable().first);
        await shot(t, '$name-95b-twin-chapter');
        await t.tap(find.text('Library').hitTestable().last);
        await shot(t, '$name-95c-twin-library');
        await t.tap(find.byTooltip('Close this half'));
        await settle(t);
        await t.tap(find.text('Bible').hitTestable().last);
        await settle(t);
        if (find.byTooltip('Write beside it').hitTestable().evaluate().isEmpty) await t.tap(find.text('Ge').hitTestable().first);
        await settle(t);
        await t.tap(find.byTooltip('Write beside it').hitTestable());
        await shot(t, '$name-95d-twin-write');
        await t.tap(find.text('New study').hitTestable().first);
        await shot(t, '$name-95e-twin-new');
        await t.tap(find.byTooltip('Close this half'));
        await settle(t);
      });
      await part('along', () async {
        await t.runAsync(() => ark.savePage('al', title: 'A talk on patience', text: 'Farmers wait for the early rain and for the late rain.\n\nWhat do they do meanwhile?'));
        await go('Notes');
        Go.of(t.element(find.byType(NotesPage).first)).page(ark.study.page('al'));
        await settle(t);
        await t.tap(find.byTooltip('Write').hitTestable());
        await shot(t, '$name-97-editor');
        await t.tap(find.byTooltip('Take it along').hitTestable());
        await settle(t);
        await go('Bible');
        if (find.text('Ge').hitTestable().evaluate().isNotEmpty) await t.tap(find.text('Ge').hitTestable().first);
        await shot(t, '$name-97b-along');
        if (size.width < 720) {
          t.view.viewInsets = FakeViewPadding(bottom: 300 * t.view.devicePixelRatio);
          await shot(t, '$name-97c-keys');
          t.view.resetViewInsets();
          await settle(t);
        }
        await t.tap(find.byTooltip('Make it small'));
        await t.pump(const Duration(milliseconds: 16));
        await t.pump(const Duration(milliseconds: 130));
        await t.pump(const Duration(milliseconds: 30));
        await settle(t);
        await shot(t, '$name-97d-pill');
        await t.tap(find.byTooltip('Close').hitTestable().last);
        await settle(t);
      });
      await part('sticky', () async {
        await go('Notes');
        await shot(t, '$name-08-notes');
        Go.of(t.element(find.byType(NotesPage).first)).sticky(ark.study.page('st'));
        await shot(t, '$name-08d-sticky');
        await t.tap(find.byTooltip('Write').hitTestable().last);
        await shot(t, '$name-08f-sticky');
      });
      await part('slips', () async {
        await t.runAsync(() async {
          final two = Rich.ops([{'insert': 'See Romans 12:2 before the talk.\nCall them'}, {'insert': '\n', 'attributes': {'list': 'checked'}}, {'insert': 'Ask about Thursday'}, {'insert': '\n', 'attributes': {'list': 'unchecked'}}]);
          await ark.savePage('sa', title: 'For the visit', text: two.text, rich: two.kept, sticky: true, colour: 1);
          final n = Rich.ops([{'insert': 'The farmer doesn\'t dig it up to look. He waits, and he trusts the rain.\n'}]);
          await ark.saveNote('sb', title: 'Patience is work', text: n.text, colour: 3, put: const Put(Place.verse(59, 5), block: [2, 7]));
          final page = Rich.ops([{'insert': 'How to wait well'}, {'insert': '\n', 'attributes': {'header': 1}}, {'insert': 'What James says about it comes first.\n'}, {'insert': const NotePart('sb').op}, {'insert': '\nThen what we do meanwhile '}, {'insert': const Pin('sa').op}, {'insert': ' and after that '}, {'insert': const Pin('sb').op}, {'insert': ' again.\n'}, {'insert': const NotePart('sa').op}, {'insert': '\nAnd the end.\n'}]);
          await ark.savePage('sc', title: 'On patience', text: page.text, rich: page.kept);
        });
        await go('Notes');
        Go.of(t.element(find.byType(NotesPage).first)).page(ark.study.page('sc'));
        await shot(t, '$name-99-slips');
        await t.tap(find.byTooltip('Write').hitTestable().last);
        await shot(t, '$name-99b-slips');
        await t.tap(find.byTooltip('Put something in').hitTestable());
        await settle(t);
        await t.ensureVisible(find.text('Sticky note').last);
        await settle(t);
        await t.tap(find.text('Sticky note').hitTestable().last);
        await shot(t, '$name-99c-slips');
      });
      await part('asked', () async {
        await t.runAsync(() async {
          Rich made(String first, bool done) => Rich.ops([{'insert': first}, {'insert': '\n', 'attributes': {'list': done ? 'asked' : 'ask'}}, {'insert': 'The early rain softens the ground, the late rain fills the grain.\n\nSomething else.\n'}]);
          final a = made('What was the late rain in James 5:7?', false), b = made('Who was Apollos?', true);
          await ark.saveNote('qa', title: 'Waiting', text: a.text, rich: a.kept, put: const Put(Place.verse(59, 5), block: [2, 7]));
          await ark.savePage('qb', title: 'Corinth', text: b.text, rich: b.kept);
        });
        await go('Home');
        await t.ensureVisible(find.textContaining('to look up').first);
        await shot(t, '$name-99f-home');
        await t.tap(find.textContaining('to look up').first);
        await shot(t, '$name-99g-asks');
        await t.tap(find.textContaining('Waiting').hitTestable().last);
        await shot(t, '$name-99h-asked');
      });
      // Only a part of a verse is meant.
      await part('abc', () async {
        final verses = ark.boxBible!.chapter(1, 1);
        for (final l in ['a', 'b']) {
          Go.of(t.element(find.byType(Scaffold).last)).open([for (final v in verses.keys.where((v) => v > 1)) citesIn('Gen 1:$v$l').single].firstWhere((c) => c.part(c.first, verses[c.first]!) != null));
          await settle(t);
          await shot(t, '$name-99p-part-$l');
        }
      });
      // One menu on a reference, and a tick half drawn.
      await part('ref', () async {
        final r = Rich([RichLine([const Piece('Some words about Genesis 1:2 to go on with', {})], const {}), RichLine([const Piece('Ring Ann', {})], const {'list': 'unchecked'}), RichLine([const Piece('Read it again', {})], const {'list': 'unchecked'})]);
        await t.runAsync(() => ark.savePage('rr', title: 'A reference', text: r.text, rich: r.kept));
        Go.of(t.element(find.byType(Scaffold).last)).page(ark.study.page('rr'));
        await settle(t);
        final tick = find.byType(Tick).hitTestable().last;
        await t.tap(tick);
        await t.pump();
        await t.pump(const Duration(milliseconds: 190));
        await shot(t, '$name-99q-tick', now: true);
        await settle(t);
        deskMenus = true;
        final p = t.renderObject<RenderParagraph>(find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('about Genesis 1:2')).first);
        final g = await t.startGesture(p.localToGlobal(p.getBoxesForSelection(const TextSelection(baseOffset: 19, extentOffset: 22)).first.toRect().center), kind: PointerDeviceKind.mouse, buttons: kSecondaryButton);
        await g.up();
        await settle(t);
        await shot(t, '$name-99r-menu');
        deskMenus = false;
      });
      await part('shut', () async {
        ownerSays = (_) async => true;
        await t.runAsync(() async {
          await ark.save([(kind: 'page', id: 'k1', fields: {'title': 'For the elders', 'text': 'Made-up words that are nobody else\'s.', 'section': 'Private', 'gone': false}), (kind: 'page', id: 'k2', fields: {'title': 'Thoughts', 'text': 'More made-up words.', 'section': 'Private', 'gone': false})]);
          await ark.lockFolder('Private', true);
          ark.closeFolders();
        });
        await go('Notes');
        await shot(t, '$name-99m-notes');
        await t.tap(find.text('Private').last);
        await shot(t, '$name-99n-open');
        await t.tap(find.textContaining('For the elders', findRichText: true).first);
        await settle(t);
        ark.closeFolders();
        await shot(t, '$name-99o-covered');
        ownerSays = null;
      });
      await part('meeting', () async {
        await t.runAsync(() async {
          const at = Place(symbol: 'mwb', issue: 20270100, document: 500);
          await ark.saveNote('pa', title: 'On waiting', text: 'He trusts the rain, though he has never seen where it comes from.', put: const Put(at, block: [1, 7]), colour: 2);
          await ark.saveAnswer(at, 'tt20', 'The early rain softens the ground.');
          await Prep(ark).setDay(true, DateTime.now().weekday);
        });
        await go('Home');
        await shot(t, '$name-99i-home');
        await t.tap(find.text('Prepare').hitTestable().first);
        await settle(t, until: () => find.byType(Tick).evaluate().isNotEmpty);
        await shot(t, '$name-99j-prepare');
        await t.tap(find.byType(Tick).first);
        await shot(t, '$name-99k-next');
        await t.tap(find.byTooltip('Large, for at the meeting'));
        await shot(t, '$name-99l-large');
        await t.tap(find.text('Weekend'));
        await settle(t, until: () => find.byKey(const ValueKey('parts')).evaluate().isNotEmpty && find.textContaining('question 3').evaluate().isNotEmpty);
        await t.tap(find.text('3. What is made-up question 3?'));
        await settle(t);
        await shot(t, '$name-99l2-weekend');
      });
      await part('patterns', () async {
        await go('Notes');
        Go.of(t.element(find.byType(NotesPage).first)).page(null);
        await shot(t, '$name-99d-blank');
        await t.tap(find.text('Talk').hitTestable().last);
        await shot(t, '$name-99e-talk');
      });
      // What moves, caught in between.
      await part('moves', () async {
        Future<void> film(String n, List<int> at) async {
          for (final (i, ms) in at.indexed) {
            await t.pump(Duration(milliseconds: ms));
            await shot(t, '$name-98$n$i', now: true);
          }
          await settle(t);
        }

        await t.runAsync(() async {
          final r = Rich.ops([{'insert': 'Look at how the farmer waits.\nRead the verse'}, {'insert': '\n', 'attributes': {'list': 'unchecked'}}, {'insert': 'Write it down'}, {'insert': '\n', 'attributes': {'list': 'unchecked'}}]);
          await ark.savePage('mo', title: 'On patience', text: r.text, rich: r.kept);
        });
        await go('Bible');
        if (find.text('Ge').hitTestable().evaluate().isNotEmpty) await t.tap(find.text('Ge').hitTestable().first);
        await settle(t);
        Go.of(t.element(find.byType(ChapterPage).first)).along!(Along('mo', isNote: false));
        await settle(t);
        await t.tap(find.byTooltip('Write').hitTestable());
        await shot(t, '$name-98');
        await t.tap(find.byType(Tick).hitTestable().first);
        await t.pump();
        await film('a', [60, 100, 90]);
        final m = ark.study.marks.firstWhere((m) => m.book == 1 && m.chapter == 3);
        await t.runAsync(() => ark.recolour(m.id, 2));
        await t.pump();
        await film('b', [150, 100]);
        await t.runAsync(() => ark.unmark(m.id));
        await t.pump();
        await film('c', [150, 100]);
        final verse = find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('verse 1')), at = t.getRect(verse.first);
        final g = await t.startGesture(at.topLeft + const Offset(40, 14), kind: PointerDeviceKind.mouse);
        await t.pump(const Duration(milliseconds: 20));
        await g.moveTo(at.topLeft + const Offset(160, 14));
        await t.pump();
        await g.up();
        await settle(t);
        await t.tap(find.byTooltip('Put it in a study as a bubble').hitTestable());
        await t.pump();
        await film('d', [16, 130, 80, 80, 90]);
        await shot(t, '$name-98e');
      });
      await part('catch', () async {
        ark.catching.open(Caught(words: 'A page about something\nhttps://example.org/a', pictures: [dot, dot]));
        await settle(t);
        await shot(t, '$name-96-catch');
        ark.catching.close();
        await settle(t);
        await t.runAsync(() => ark.catching.keep('Ask about the third point', const []));
        await go('Home');
        await shot(t, '$name-96b-inbox');
        if (!name.startsWith('surface')) return;
        ark.catching.open(const Caught(small: true));
        await t.pump();
        t.view.physicalSize = const Size(470, 330) * t.view.devicePixelRatio;
        await settle(t);
        await shot(t, '$name-96c-small');
        t.view.physicalSize = size * t.view.devicePixelRatio;
        ark.catching.close();
        await settle(t);
      });
      await part('finder', () async {
        await t.runAsync(() => ark.savePage('fs', title: 'A study', text: 'Think of this'));
        await t.runAsync(() async {
          Future<void> put(VoidCallback does) async {
            does();
            await Future<void>.delayed(const Duration(milliseconds: 60));
          }

          await put(() => ark.reads(const Place.verse(1, 1), 'Genesis 1'));
          for (final (d, n) in const [(101, 'A Made-up Article'), (102, 'Another Made-up One'), (103, 'A Third')]) {
            await put(() => ark.reads(Place(symbol: 'w', issue: 20260200, language: 0, document: d), n));
          }
          await put(() => ark.reads(const Place(symbol: 'lff', language: 0, document: 104), 'A Made-up Lesson'));
          await put(() => ark.links(const Place.verse(1, 3), 'Genesis 3', 'Genesis 3:15'));
          await put(() => ark.links(const Place(symbol: 'w', issue: 20260200, language: 0, document: 102), 'Another Made-up One', 'w26.02 8'));
        });
        t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('fs')))).ignore();
        await settle(t);
        await t.tap(find.byTooltip('Write').hitTestable());
        await settle(t);
        await t.tap(find.byTooltip('Link a scripture or publication').hitTestable());
        await shot(t, '$name-80-finder');
        await t.scrollUntilVisible(find.text('Watchtower'), 80, scrollable: find.descendant(of: find.byType(LinkFinder), matching: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down)).last);
        await settle(t);
        await t.tap(find.text('Watchtower').last);
        await shot(t, '$name-80b-years');
        await t.tap(find.text('2024'));
        await shot(t, '$name-80c-year');
        await t.tap(find.byTooltip('Back').hitTestable());
        await settle(t);
        await t.tap(find.byTooltip('Back to the results').hitTestable());
        await settle(t);
        final field = find.descendant(of: find.byType(LinkFinder), matching: find.byType(TextField));
        for (final (i, q) in ['god made light', 'watchtower 2026 page 2', 'made-up'].indexed) {
          await t.enterText(field, q);
          await t.pump(const Duration(milliseconds: 200));
          await shot(t, '$name-8${i + 1}-found');
        }
        await t.enterText(field, 'gen 1:3-5');
        await t.pump(const Duration(milliseconds: 200));
        await settle(t);
        await t.tap(find.text('Genesis 1:3-5').last);
        await shot(t, '$name-84-verses');
        Offset word(String line, String word) {
          final p = t.renderObject<RenderParagraph>(find.descendant(of: find.byType(LinkFinder), matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains(line))).first), at = p.text.toPlainText().indexOf(word);
          return p.localToGlobal(p.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + word.length)).first.toRect().center);
        }

        final words = ark.bible!.chapter(1, 1)[4]!.split(' ');
        await t.tapAt(word(words.take(3).join(' '), words[1]));
        await settle(t);
        await t.tapAt(word(words.take(3).join(' '), words[4]));
        await shot(t, '$name-84b-words');
        await t.tap(find.text('Insert'));
        await shot(t, '$name-85-inserted');
        await back();
        final moving = ark.study.notes.firstWhere((n) => n.at != null);
        t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => NotePage(ark: ark, id: moving.id, note: moving))).ignore();
        await settle(t);
        await t.tap(find.byTooltip('More to do').hitTestable().last);
        await t.pumpAndSettle();
        await t.tap(find.text('Move to another place'));
        await shot(t, '$name-86-move');
        await t.enterText(field, 'gen 1:3');
        await settle(t);
        await t.tap(find.text('Genesis 1:3').last);
        await settle(t);
        final to = ark.bible!.chapter(1, 1)[3]!.split(' ');
        await t.tapAt(word(to.take(3).join(' '), to[2]));
        await settle(t);
        await t.tapAt(word(to.take(3).join(' '), to[3]));
        await shot(t, '$name-87-move-words');
        await t.tap(find.text('Put it here'));
        await shot(t, '$name-88-moved');
        await back();
      });
      await part('tags', () async {
        await t.runAsync(() async {
          for (final (i, v) in [(0, 2), (1, 16), (2, null)]) {
            await ark.setBookmark('nwtsty|0|0|||||1 $i', ark.bookmarkAt(Put(Place.verse(45, 12 - i), block: v == null ? null : [2, v])));
          }
        });
        t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => TagsPage(ark: ark, onOpen: (_) {})));
        await settle(t);
        await shot(t, '$name-36-tags');
        await back();
        await go('Bible');
        await t.tap(find.text('Ro').hitTestable().first);
        await settle(t);
        await t.tap(find.byTooltip('Bookmarks').hitTestable().first);
        await settle(t);
        await shot(t, '$name-37-bookmarks');
        await t.tap(find.byTooltip(RegExp('^Change ')).hitTestable().first);
        await shot(t, '$name-38-bookmark-menu');
      });
      await part('pin', () async {
        await t.runAsync(() async {
          final n = Rich.ops(const [{'insert': 'Compare Romans 12:2'}, {'insert': '\n', 'attributes': {'list': 'bullet'}}, {'insert': 'See w18.06 7'}, {'insert': '\n', 'attributes': {'list': 'bullet'}}, {'insert': 'Look for a picture'}, {'insert': '\n', 'attributes': {'list': 'unchecked'}}]);
          await ark.savePage('n1', title: 'What made the difference', text: n.text, rich: n.kept, section: 'Talks', sticky: true, colour: 1);
          await ark.savePage('n2', title: 'Ask about this', text: 'x', section: 'Talks', sticky: true, colour: 3);
          await ark.savePage('n3', title: 'No colour', text: 'x', section: 'Talks', sticky: true);
          final r = Rich.ops([
            {'insert': 'What changes a person?'}, {'insert': '\n', 'attributes': {'header': 2}}, //
            {'insert': 'It starts with the mind'}, {'insert': const Pin('n1').op}, {'insert': ' and that leads to what is done, day after day, until it is a habit.\nThen it shows'}, {'insert': const Pin('n2').op}, {'insert': ' in how others are treated.\nA last line'}, {'insert': const Pin('n3').op}, {'insert': '\n'},
          ]);
          await ark.savePage('pins', title: 'Being transformed', text: r.text, rich: r.kept, section: 'Talks');
        });
        await go('Notes');
        await t.tap(find.text('Talks').hitTestable().first);
        await shot(t, '$name-60-pin-list');
        await tab('Being transformed');
        await shot(t, '$name-61-pin-read');
        await t.tap(find.byTooltip('What made the difference').hitTestable());
        await shot(t, '$name-62-pin-open');
        await t.tapAt(t.getTopLeft(find.byType(QuillEditor).last) + const Offset(150, 14));
        await settle(t);
        await t.tap(find.textContaining('Open Romans').hitTestable());
        await settle(t);
        await shot(t, '$name-63-pin-verse');
        await back();
        await back();
        await t.tap(find.byTooltip('Write').hitTestable());
        await settle(t);
        await t.tap(find.byTooltip('Put something in').hitTestable());
        await shot(t, '$name-64-pin-write');
        await t.tap(find.text('Sticky note').hitTestable().last);
        await shot(t, '$name-65-pin-pick');
      });
      await part('bubble', () async {
        await t.runAsync(() async {
          final wave = [for (var i = 0; i < 96; i++) (4.5 + 4 * sin(i / 5) * sin(i / 17)).round()].join();
          await ark.addAudio(Uint8List.fromList([1, 2, 3]), 'Interview, second part', 'm4a', length: const Duration(seconds: 90), wave: wave);
          await ark.addAudio(Uint8List.fromList([1, 2]), 'A talk that was added', 'mp3', length: const Duration(minutes: 31));
          Bubble v(String x) => Bubble(ark.refs(x).single.to);
          final all = ark.clips, r = Rich.ops([
            {'insert': 'What changes a person?'}, {'insert': '\n', 'attributes': {'header': 2}}, //
            {'insert': v('Romans 12:1-3').op}, {'insert': ' starts with the mind, and that leads to '}, {'insert': v('Eph 4:17-20').op}, {'insert': ' and in the end to '}, {'insert': v('w18.06 7 ¶16').op}, {'insert': '.\n'},
            {'insert': ClipPart(all.firstWhere((c) => c.type == 'm4a').id).op}, {'insert': '\nListen to this one again:\n'}, {'insert': ClipPart(all.firstWhere((c) => c.type == 'mp3').id).op}, {'insert': '\n'}, {'insert': v('Song 138').op}, {'insert': ' '}, {'insert': v('Ps 1:1').op}, {'insert': '\n'},
          ]);
          await ark.savePage('b', title: 'Being transformed', text: r.text, rich: r.kept, section: '');
        });
        t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('b'))));
        await settle(t);
        await t.ensureVisible(find.byTooltip('Play Interview, second part'));
        await settle(t);
        await t.tap(find.byTooltip('Play Interview, second part').hitTestable());
        await settle(t);
        await t.runAsync(() => ark.player.seek(const Duration(seconds: 34)));
        await settle(t);
        await shot(t, '$name-40-bubbles');
        final wave = t.getRect(find.byType(SeekWave).first), g = await t.startGesture(wave.center);
        await g.moveBy(const Offset(30, 0));
        await g.moveBy(const Offset(20, 0));
        await t.pump(const Duration(milliseconds: 300));
        await shot(t, '$name-41-seeking');
        await g.up();
        await settle(t);
        await t.tap(find.byTooltip('Write').hitTestable());
        await settle(t);
        await t.ensureVisible(find.byType(BubbleView).at(1));
        await settle(t);
        final b = t.getCenter(find.byType(BubbleView).at(1)), h = await t.startGesture(b);
        await t.pump(const Duration(milliseconds: 400));
        await h.moveBy(const Offset(10, 20));
        await h.moveBy(const Offset(20, 25));
        await t.pump(const Duration(milliseconds: 100));
        await shot(t, '$name-42-dragging');
        await h.up();
        await settle(t);
        await ark.player.stop();
        await back();
        await settle(t);
      });
      await part('join', () async {
        final rooms = ark.rooms as TestRooms, nav = t.state<NavigatorState>(find.byType(Navigator).last);
        await t.runAsync(() => ark.choose('moves', false));
        ScanCode.camera = (_) => const ColoredBox(color: Color(0xFF39424E));
        addTearDown(() => ScanCode.camera = null);
        nav.push(MaterialPageRoute<void>(builder: (_) => AddDevice(ark: ark, camera: !wide)));
        await settle(t);
        await shot(t, '$name-45-add');
        final code = JoinCode.parse(t.widget<QrCard>(find.byType(QrCard)).text)!;
        File('$to/$name-code.txt').writeAsStringSync(code.text);
        await t.runAsync(() async {
          Joining(code, rooms).enter('A phone', (_) {}).ignore();
          await Future<void>.delayed(const Duration(milliseconds: 1700));
        });
        await t.pump(const Duration(seconds: 2));
        await settle(t);
        await shot(t, '$name-46-ask');
        nav.pop();
        await settle(t);
        nav.push(MaterialPageRoute<void>(builder: (_) => Scaffold(appBar: AppBar(title: const Text('Join your other device')), body: SafeArea(child: JoinPage(ark: ark, onType: () {}, scans: !wide)))));
        await settle(t);
        await shot(t, '$name-47-join');
        nav.pop();
        await settle(t);
        await t.runAsync(() => ark.choose('moves', true));
      });
      await part('quote', () async {
        await t.runAsync(() => ark.save([(kind: 'note', id: 'zz', fields: {'title': 'For the study', 'text': 'Compare w26.01 2 ¶1 with Romans 12:2, and see cl chap. 5.', 'modified': DateTime.now().toUtc().toIso8601String()})]));
        await settle(t);
        await go('Notes');
        for (var i = 0; i < 12 && find.text('For the study').hitTestable().evaluate().isEmpty; i++) {
          await t.drag(find.byType(CustomScrollView).hitTestable().first, const Offset(0, -60), warnIfMissed: false);
          await settle(t);
        }
        await settle(t);
        await t.tap(find.text('For the study').hitTestable().first);
        await settle(t);
        final pill = find.descendant(of: find.byType(NotePage), matching: find.widgetWithIcon(InkWell, Icons.auto_stories_rounded));
        for (var i = 0; i < 8 && pill.hitTestable().evaluate().isEmpty; i++) {
          await t.drag(find.byType(CustomScrollView).hitTestable().first, const Offset(0, -70), warnIfMissed: false);
          await settle(t);
        }
        await settle(t);
        await t.tap(pill.hitTestable().first);
        await settle(t, until: () => find.textContaining('stand here', findRichText: true).evaluate().isNotEmpty);
        await shot(t, '$name-39-quote');
        await t.tapOnText(find.textRange.ofSubstring('Ps. 1:1'));
        await shot(t, '$name-39-two');
        await t.tap(find.descendant(of: find.byType(VerseBox), matching: find.byTooltip('Close')));
        await settle(t);
        final inBox = t.state<ScrollableState>(find.descendant(of: find.byType(PubBox), matching: find.byType(Scrollable)).first).position;
        inBox.jumpTo(inBox.minScrollExtent);
        await shot(t, '$name-39-quote-up');
        await t.tap(find.byTooltip('Close').hitTestable().last);
        await settle(t);
        await back();
      });
      await part('history', () async {
        final nav = t.state<NavigatorState>(find.byType(Navigator).last), now = DateTime.now().millisecondsSinceEpoch, day = 86400000;
        await t.runAsync(() async {
          Change c(int seq, int ago, String kind, String id, Map<String, Object?> f) => Change(device: 'zz', seq: seq, at: now - ago, kind: kind, id: id, fields: f, seen: const {});
          await ark.vault.receive([
            c(1, 9 * day, 'setting', 'from:zz', {'name': 'Tablet'}), c(2, 9 * day, 'page', 'talk', {'title': 'Talk on hope', 'text': 'Hope is a sure expectation.', 'section': ''}), //
            c(3, 9 * day, 'note', 'old', {'title': 'Ask about the congress', 'text': 'Dates and rooms'}), c(4, 2 * day, 'page', 'talk', {'text': 'Hope is a sure expectation. Compare it with an anchor, firm and secure.'}),
            c(5, 2 * day - 9000000, 'page', 'talk', {'text': 'Compare it with an anchor.'}), c(6, day, 'note', 'old', {'gone': true}), c(7, 3 * 3600000, 'note', 'fresh', {'title': 'Good point from the meeting', 'text': 'x'}),
          ]);
          await ark.copies.make();
        });
        Future<void> page(Widget w, String n) async {
          nav.push(MaterialPageRoute<void>(builder: (_) => w)).ignore();
          await settle(t);
          await shot(t, '$name-$n');
        }

        await page(Scaffold(appBar: AppBar(title: const Text('Backups and history')), body: Safekeeping(ark: ark)), '51-safe');
        await page(Lately(ark: ark), '52-lately');
        await page(Versions(ark: ark, of: ark.records['page/talk']!), '53-versions');
        await t.tap(find.textContaining('5 words').hitTestable().first);
        await settle(t);
        await shot(t, '$name-54-one');
        await page(GoBack(ark: ark), '55-back');
        await t.tap(find.text('A week ago').hitTestable().first);
        await settle(t);
        await shot(t, '$name-56-picked');
        nav.popUntil((r) => r.isFirst);
        await settle(t);
        // A made-up JW Library beside it.
        final jw = running();
        note(jw.db, 'NEW');
        ark.folderOfJw = JwFolder(ark, packages: jw.packages, possible: true, host: 'Surface', wait: const Duration(milliseconds: 20));
        await does(t, ark.folderOfJw.look);
        await page(Scaffold(appBar: AppBar(title: const Text('JW Library')), body: Backups(ark: ark)), '57-folder');
        nav.pop();
        await settle(t);
        // While it comes in; still, as the pictures are.
        ark.folderOfJw.taking = true;
        await does(t, () => ark.choose('moves', false));
        await page(Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [FolderCard(ark: ark)])), '57-taking-in');
        ark.folderOfJw.taking = false;
        await does(t, () => ark.choose('moves', true));
        nav.pop();
        await settle(t);
        showKeys(nav.context).ignore();
        await settle(t);
        await shot(t, '$name-58-keys');
        await t.tap(find.text('Close'));
        await settle(t);
      });
      await part('daily', () async {
        final nav = t.state<NavigatorState>(find.byType(Navigator).last);
        await go('Bible');
        await shot(t, '$name-D0-daily-bible');
        await go('Home');
        nav.push(MaterialPageRoute<void>(builder: (_) => DailyPage(ark: ark))).ignore();
        await settle(t);
        await shot(t, '$name-D1-daily-plan');
        await back();
        await t.runAsync(() async {
          final now = dayOf(DateTime.now());
          await ark.setPlan(Plan(from: 0, to: Chapters.all.length - 1, start: 0, begun: dayAfter(now, -40), amount: 3));
          var c = 0;
          for (var i = 40; i > 0; i--) {
            if (const {4, 11, 12, 25, 33}.contains(i)) continue;
            await ark.markRead([c, c + 1, if (i != 9) c + 2], day: dayAfter(now, -i), whole: i != 9);
            c += i == 9 ? 2 : 3;
          }
          await ark.markRead([c]);
        });
        await go('Home');
        await shot(t, '$name-D2-daily-home');
        nav.push(MaterialPageRoute<void>(builder: (_) => DailyPage(ark: ark))).ignore();
        await settle(t);
        await shot(t, '$name-D3-daily');
        if (!wide) {
          await t.drag(find.byType(Scrollable).hitTestable().last, const Offset(0, -520));
          await settle(t);
          await shot(t, '$name-D4-daily-low');
          await t.drag(find.byType(Scrollable).hitTestable().last, const Offset(0, 900));
          await settle(t);
        }
        await t.tap(find.text('I\'ve read it'));
        await settle(t);
        await shot(t, '$name-D5-daily-done');
        ScaffoldMessenger.of(t.element(find.byType(DailyPage))).clearSnackBars();
        await t.ensureVisible(find.text('16').last);
        await settle(t);
        await t.tap(find.text('16').hitTestable().last);
        await settle(t);
        await shot(t, '$name-D6-daily-day');
        await back();
        await back();
        await t.runAsync(() => ark.markRead([ark.daily.portion.last], on: false));
        await settle(t);
        await t.tap(find.widgetWithText(FilledButton, 'Read'));
        await settle(t);
        await t.fling(find.byType(Scrollable).hitTestable().last, const Offset(0, -9000), 9000);
        await settle(t);
        await shot(t, '$name-D7-daily-foot');
        await go('Home');
        // For the midweek meeting, with a reminder.
        (ark.native as TestNative).lets = true;
        await t.runAsync(() async {
          final now = dayOf(DateTime.now()), to = dayAfter(now, 4), p = ark.daily.plan!;
          await ark.save([(kind: 'setting', id: 'meetings', fields: {for (var i = 0; i < 3; i++) dayKey(dayAfter(to, 1 - to.weekday + 7 * i)): [for (var c = 0; c < 4; c++) Chapters.at(23, 17 + i * 4 + c)]})]);
          await ark.setPlan(p.at(to.weekday));
          await ark.choose('remind', 19 * 60);
        });
        await settle(t);
        await shot(t, '$name-D8-meeting-home');
        nav.push(MaterialPageRoute<void>(builder: (_) => DailyPage(ark: ark))).ignore();
        await settle(t);
        await shot(t, '$name-D9-meeting');
        await t.drag(find.byType(Scrollable).hitTestable().last, const Offset(0, -900));
        await settle(t);
        await shot(t, '$name-Da-meeting-low');
        await t.tap(find.byTooltip('Your plan'));
        await settle(t);
        await shot(t, '$name-Db-meeting-plan');
        await back();
        await back();
        await t.runAsync(() => ark.markRead(ark.daily.weekOf(ark.daily.today)!));
        await settle(t);
        await shot(t, '$name-Dc-meeting-read');
      });
      await part('safe', () async {
        final nav = t.state<NavigatorState>(find.byType(Navigator).last), now = DateTime.now().millisecondsSinceEpoch, day = 86400000;
        Future<void> page(Widget w, String n) async {
          nav.push(MaterialPageRoute<void>(builder: (_) => w)).ignore();
          await settle(t, until: () => !ark.copies.proving);
          await shot(t, '$name-$n');
          await back();
        }

        await t.runAsync(() async {
          await ark.vault.receive([
            Change(device: 'zz', seq: 1, at: now - 19 * day, kind: 'setting', id: 'from:zz', fields: const {'name': 'Tablet'}),
            Change(device: 'yy', seq: 1, at: now - 3600000, kind: 'setting', id: 'from:yy', fields: const {'name': 'Surface'}),
          ], local: () => {'sync on': true, 'synced': now});
          ark.syncState = 'In step at 9:41';
          await ark.copies.make();
          await ark.copies.prove();
        });
        ark.steps.tell();
        await go('Home');
        await shot(t, '$name-B0-safe-home');
        await page(Scaffold(appBar: AppBar(title: const Text('Safety')), body: Safekeeping(ark: ark)), 'B1-safety');
        await page(SafePage(ark: ark), 'B2-safe-look');
        await t.runAsync(() async {
          await ark.leaveOut('zz');
          for (final s in ark.sources) {
            await ark.leaveOut(s.id, library: true);
          }
          // No real mailbox here: it would try for ever.
          await ark.setSync(false);
          await ark.vault.receive(const [], local: () => {'sync on': true});
          ark.syncState = 'In step at 9:41';
        });
        await page(SafePage(ark: ark), 'B3-safe-well');
        await page(TakeOutPage(ark: ark), 'B4-take-out');
        nav.push(MaterialPageRoute<void>(builder: (_) => ProofPage(ark: ark))).ignore();
        await settle(t);
        await t.tap(find.text('Check them'));
        await settle(t, until: () => find.text('Check again').evaluate().isNotEmpty);
        await shot(t, '$name-B5-proof');
        await back();
        await t.runAsync(() => ark.setSync(false));
      });
      await part('written', () async {
        await t.runAsync(() async {
          await ark.saveNote('w1', title: 'A new way of thinking', text: 'Romans 12:2 speaks of a change that goes on and on.', put: Put(const Place.verse(49, 4), block: const [2, 23]));
          await ark.savePage('w2', title: 'Talk: Not like the world', text: 'Read Romans 12:1-3 and ask what shapes us.\n', section: 'Talks');
        });
        Go.of(t.element(find.byType(Scaffold).last)).verse(45, 12);
        await settle(t);
        await shot(t, '$name-C0-mentioned');
        showWritten(t.element(find.byType(Scaffold).last), ark, const Place.verse(45, 12), 2).ignore();
        await settle(t);
        await shot(t, '$name-C1-written');
        t.state<NavigatorState>(find.byType(Navigator).first).pop();
        await settle(t);
      });
      await part('questions', () async {
        await go('Home');
        await tab('1 question for you');
        await shot(t, '$name-20-questions');
        await tab('Romans 12:2');
        await shot(t, '$name-21-compare');
        await back();
        await back();
      });
      await part('clouds', () async {
        final box = TestStore();
        ark.clouds.open = (_) async => box;
        await t.runAsync(() async {
          for (final c in ark.clips) {
            if (c.type == 'mp3') await ark.clouds.put(c);
          }
          for (var i = 0; i < 100 && !ark.clips.any((c) => ark.clouds.has(c.id)); i++) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          await ark.clouds.leave(ark.clips.firstWhere((c) => c.type == 'mp3'));
          final file = await ark.vault.keepFile([9, 9]);
          await ark.vault.dropFile(file);
          await ark.save([(kind: 'audio', id: 'far', fields: {'title': 'On my other one', 'type': 'm4a', 'file': file, 'on': 'another', 'size': 7200000, 'ms': 900000, 'made': DateTime.now().toIso8601String()})]);
          final c = ark.clips.firstWhere((c) => c.title.startsWith('Practice'));
          ark.clouds.going[c.id] = (up: true, part: .4);
        });
        await go('Audio');
        await shot(t, '$name-50-clouds');
        await t.tap(find.byTooltip('More for A made-up talk').hitTestable());
        await settle(t);
        await shot(t, '$name-51-clouds-menu');
        await t.tapAt(const Offset(30, 60));
        await settle(t);
        t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, children: [for (final c in ark.clips) ClipCard(id: c.id)])))))).ignore();
        await settle(t);
        await shot(t, '$name-52-clouds-cards');
        t.state<NavigatorState>(find.byType(Navigator).last).pop();
        await settle(t);
      });
      await part('audio', () async {
        final mic = ark.player.sound as Mic, ears = ark.ears = FakeEars();
        ears.whole = madeUpTalk;
        await t.runAsync(() async {
          await ark.addAudio(Uint8List.fromList([1, 2, 3]), 'Visit, first talk', 'm4a', length: const Duration(seconds: 95), wave: '045768975310467897543213456787654320567897654567890124567897654321024567898765432567898765' '43210456', id: 'told', said: madeUpTalk);
          await ark.savePage('shot-rec', title: 'The harvest', text: 'Notes while I listen.', section: '');
        });
        await go('Audio');
        await shot(t, '$name-22-audio');
        await t.tap(find.text('Visit, first talk').hitTestable());
        await settle(t);
        await t.tap(find.byTooltip('Find in this recording').hitTestable());
        await settle(t);
        await t.enterText(find.byType(TextField).hitTestable().last, 'harvest');
        await settle(t);
        await shot(t, '$name-22-words-find');
        await t.tap(find.byTooltip('Done').hitTestable());
        await settle(t);
        await t.tap(find.byTooltip('Play').hitTestable().last);
        await settle(t);
        await t.runAsync(() => ark.player.seek(const Duration(seconds: 9)));
        await settle(t);
        await shot(t, '$name-22-words');
        await t.tap(find.byTooltip('More to do').hitTestable().last);
        await settle(t);
        await shot(t, '$name-22-words-menu');
        await t.tap(find.text('Cut').hitTestable());
        await settle(t);
        await t.drag(find.byType(CutWave), Offset(t.getSize(find.byType(CutWave)).width * .3, 0), warnIfMissed: false);
        await settle(t);
        await shot(t, '$name-22-words-cut');
        await t.runAsync(() => ark.player.stop());
        Navigator.of(t.element(find.byType(RecordingPage))).pop();
        await settle(t);
        Future<void> live(String what) async {
          final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer;
          await t.runAsync(() async {
            final i = await layer.toImage(Offset.zero & t.view.physicalSize);
            File('$to/$name-23-$what.png').writeAsBytesSync((await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
          });
        }

        await t.runAsync(() => ark.tape.start(of: 'The harvest'));
        for (var i = 0; i < 60; i++) {
          mic.sings(i);
          await t.pump(const Duration(milliseconds: 60));
        }
        ears.on!(Heard(madeUpTalk.turns, 'and so we come to the'));
        await settle(t);
        await live('recording');
        await t.tap(find.byTooltip('The whole screen').hitTestable().last);
        await settle(t);
        await live('recorder');
        await t.tap(find.byTooltip('Smaller, and go on with something else').hitTestable());
        await settle(t);
        final id = ark.tape.id;
        final rich = Rich([RichLine(const [Piece('Notes while I listen.', {})], const {}), RichLine([], const {}, part: ClipPart(id)), RichLine(const [Piece('He began with Ruth.', {})], const {})]);
        await t.runAsync(() => ark.savePage('shot-rec', rich: rich.kept, text: rich.text));
        Go.maybeOf(t.element(find.byType(AudioPage)))!.page(ark.study.page('shot-rec'));
        await settle(t);
        await live('study');
        await t.runAsync(() => ark.tape.drop());
        await settle(t);
      });
      await part('browse', () async {
        await go('Browse');
        await settle(t, until: () => find.text('My list').evaluate().isNotEmpty);
        await shot(t, '$name-24-browse');
        await t.tap(find.textContaining('Highlights').hitTestable().last);
        await shot(t, '$name-25-browse-highlights');
        for (final s in ['Publications', 'Files']) {
          await t.ensureVisible(find.textContaining(s).last);
          await t.tap(find.textContaining(s).last);
          await settle(t);
          await shot(t, '$name-25-browse-$s');
        }
      });
      await part('settings', () async {
        if (find.byType(NavigationDestination).evaluate().isNotEmpty) {
          await t.tap(find.byType(NavigationDestination).at(4));
          await shot(t, '$name-15b-more');
          await back();
        }
        await go('Settings');
        await shot(t, '$name-16-settings');
        for (final s in ['JW Library', 'Devices', 'Safety', 'Appearance', 'Reading', 'Notes and writing', 'Downloads', 'Updates']) {
          final line = find.byWidgetPredicate((w) => w is Line && w.title == s && w.icon != null);
          await t.ensureVisible(line.first);
          await settle(t);
          await t.tap(line.hitTestable().first);
          await shot(t, '$name-17-$s');
          if (line.hitTestable().evaluate().isEmpty) await back();
        }
      });
      debugDisableShadows = true;
    });
  }
  // A note that grows to the whole screen, and goes back, caught on its way.
  for (final (name, size, mode) in const [('grow-phone', Size(390, 844), Brightness.light), ('grow-tablet', Size(800, 1280), Brightness.light), ('grow-surface', Size(1280, 800), Brightness.dark)]) {
    testWidgets(name, (t) async {
      debugDisableShadows = false;
      final ark = await open(t, size, mode: mode, bible: true, samples: false);
      await t.runAsync(() async {
        for (final v in const [2, 4, 9]) {
          await ark.saveNote('n$v', title: 'A made-up note on $v', text: 'Some made-up words, and Rom 12:1, to grow with. ' * 5, colour: v ~/ 2, put: Put(const Place.verse(45, 12), block: [2, v]));
        }
      });
      Go.of(t.element(find.byType(Scaffold).last)).verse(45, 12);
      await settle(t);
      Future<void> film(String n) async {
        for (var i = 0; i < 24; i++) {
          if (i % 4 == 1 || i == 23) {
            final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer;
            await t.runAsync(() async {
              final p = await layer.toImage(Offset.zero & (t.view.physicalSize));
              File('$to/$name-$n${'$i'.padLeft(2, '0')}.png').writeAsBytesSync((await p.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
            });
          }
          await t.pump(const Duration(milliseconds: 20));
        }
      }

      await t.ensureVisible(find.textContaining('A made-up note on 4', findRichText: true).first);
      await settle(t);
      await t.tap(find.textContaining('A made-up note on 4', findRichText: true).hitTestable().first);
      await settle(t);
      t.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.open_in_full_rounded).hitTestable().first).onPressed!();
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pump();
      await film('a');
      await settle(t);
      await t.tap(find.byTooltip('Close').hitTestable().last);
      await t.pump();
      await film('b');
      await settle(t);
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
      await t.tap(find.descendant(of: find.byType(MarkBar), matching: find.text('Note')));
      await settle(t);
      await t.pump(const Duration(milliseconds: 300));
      await shot(t, '$name-4-note');
      // The same words once they have a note: a pencil.
      await t.enterText(find.byType(TextField).first, 'A made-up note');
      await settle(t);
      await t.tap((find.byTooltip('Close').hitTestable().evaluate().isEmpty ? find.byTooltip('Done') : find.byTooltip('Close')).hitTestable().last);
      await settle(t);
      await t.tapAt(word(4, 'stand').center);
      await settle(t);
      await shot(t, '$name-5-noted');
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
