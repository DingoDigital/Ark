import 'dart:io';

import 'package:ark/ark.dart';
import 'package:ark/backups.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/pages.dart';
import 'package:ark/note_search.dart';
import 'package:ark/study.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'jw/made_up.dart';
import 'try_ark.dart';

const phone = Size(390, 844), surface = Size(1280, 800);

void main() {
  for (final size in const [Size(320, 568), phone, Size(844, 390), surface]) {
    for (final text in [1.0, 2.0]) {
      testWidgets('map, chapter and search fit ${size.width.toInt()} × ${size.height.toInt()}, text × $text', (t) async {
        await open(t, size, text: text, mode: text == 2 ? Brightness.dark : Brightness.light);
        expect(find.text('Ark'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(find.byTooltip('Search notes'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.tap(find.byTooltip('Back to the books'));
        await t.pumpAndSettle();
        await t.tap(find.text('Ge'));
        await t.pumpAndSettle();
        expect(find.textContaining('Genesis '), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('phone: a book opens at its newest note, and back returns to the map', (t) async {
    await open(t, phone);
    await t.tap(find.text('Ro'));
    await t.pumpAndSettle();
    expect(find.text('Romans 12'), findsOneWidget);
    expect(find.text('What shapes my thinking'), findsOneWidget);
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    expect(find.text('Hebrew-Aramaic Scriptures'), findsOneWidget);
  });

  testWidgets('search narrows, and a note opens its chapter', (t) async {
    await open(t, phone);
    await t.tap(find.byTooltip('Search notes'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'lamp psalms');
    await t.pumpAndSettle();
    expect(find.text('Three parts'), findsNothing);
    await t.tap(find.text('A lamp, then a light'));
    await t.pumpAndSettle();
    expect(find.text('Psalms 119'), findsOneWidget);
    // Opened scrolled to the verse and its chapter number, both in sight.
    expect(find.text('A lamp, then a light').hitTestable(), findsOneWidget);
    expect(find.text('119').hitTestable(), findsOneWidget);
  });

  testWidgets('phone: the system back closes search instead of the app', (t) async {
    await open(t, phone);
    await t.tap(find.byTooltip('Search notes'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Hebrew-Aramaic Scriptures'), findsOneWidget);
  });

  testWidgets('Surface: map and chapter side by side, and resizing keeps a search', (t) async {
    await open(t, surface);
    expect(find.text('Hebrew-Aramaic Scriptures'), findsOneWidget);
    expect(find.text('Romans 12'), findsOneWidget);
    await t.tap(find.text('Pr'));
    await t.pumpAndSettle();
    expect(find.text('Proverbs 3'), findsOneWidget);
    await t.tap(find.byTooltip('Search notes'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'lamp');
    t.view.physicalSize = const Size(700, 800);
    await t.pumpAndSettle();
    expect(find.text('lamp'), findsOneWidget);
    expect(find.text('A lamp, then a light'), findsOneWidget);
  });

  test('66 books, 1,189 chapters', () {
    expect(books.length, 66);
    expect(books.fold(0, (n, b) => n + b.chapters), 1189);
    expect(books[hebrewBooks].name, 'Matthew');
  });

  test('a chapter keeps every note and highlight, whole-chapter notes first', () {
    final when = DateTime(2026);
    final s = Study(marks: const [Mark(1, 45, 12, 9, 4, 8), Mark(2, 45, 12, 9, 0, 3), Mark(3, 45, 11, 1, 0, 1)], notes: [
      Note(title: 'whole', text: '', changed: when, device: 'x', book: 45, chapter: 12),
      Note(title: 'one', text: '', changed: when, device: 'x', book: 45, chapter: 12, verse: 9),
      Note(title: 'two', text: '', changed: when, device: 'x', book: 45, chapter: 12, verse: 9),
    ]);
    final c = s.chapter(45, 12);
    expect(c.map((v) => v.verse), [0, 9]);
    expect(c[1].marks.map((m) => m.colour), [2, 1]);
    expect(c[1].notes.length, 2);
  });

  test('days are named by the calendar, not by 24 hours', () {
    final now = DateTime(2026, 1, 1, 0, 5);
    expect(dayName(DateTime(2026, 1, 1, 0, 1), now), 'Today');
    expect(dayName(DateTime(2025, 12, 31, 23, 59), now), 'Yesterday');
    expect(dayName(DateTime(2025, 12, 12), now), '12 December 2025');
  });

  for (final size in const [Size(320, 568), phone, surface]) {
    for (final text in [1.0, 2.0]) {
      testWidgets('every other screen fits ${size.width.toInt()} × ${size.height.toInt()}, text × $text', (t) async {
        final ark = await open(t, size, text: text, bible: true);
        await t.runAsync(() => ark.save([
              (kind: 'page', id: 'p', fields: {'title': 'A made-up page', 'text': '# One\n- two **three**\n[ ] Romans 12:2', 'section': 'Talks', 'modified': '2026-12-01T00:00:00Z'}),
              (kind: 'note', id: 'gone', fields: {'title': 'Old', 'gone': true}),
            ]));
        await t.runAsync(() async => ark.take(await Ark.look(madeUp()), ours: true));
        await t.pumpAndSettle();
        Future<void> see(Future<void> Function() go, String what) async {
          await go();
          await settle(t);
          expect(find.text(what), findsWidgets, reason: what);
          expect(t.takeException(), isNull, reason: what);
          if (Navigator.of(t.element(find.byType(Scaffold).last)).canPop()) {
            await t.tap(find.byType(BackButton).last);
            await settle(t);
          }
        }

        Future<void> reach(String text) async {
          await t.scrollUntilVisible(find.text(text), 200, scrollable: find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first);
          await t.pumpAndSettle();
          await t.tap(find.text(text).first);
        }

        await see(() => reach('The Watchtower, January 2026'), 'A made-up article');
        await see(() => reach('Notes on their own'), 'To ask on Sunday');
        await see(() => t.tap(find.text('Pages').last), 'New page');
        await see(() => t.tap(find.text('A made-up page')), 'Romans 12:2');
        await see(() => t.tap(find.text('Backups').last), 'Test phone');
        await see(() => reach('Recovery key'), 'Copy');
        await see(() => reach('Bin'), 'Old');
        await reach('Dark');
        await settle(t, until: () => ark.theme == ThemeMode.dark);
        expect(ark.theme, ThemeMode.dark);
      });
    }
  }

  testWidgets('first start: begin here, or type the key of another device', (t) async {
    final ark = await open(t, phone, fresh: true);
    await t.tap(find.text('I have Ark on another device'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'ABCD-EFGH');
    await t.tap(find.text('Join'));
    await settle(t);
    expect(find.textContaining('typing mistake'), findsOneWidget);
    expect(ark.stage, Stage.fresh);
    await t.tap(find.text('Back'));
    await t.pumpAndSettle();
    await t.tap(find.text('Start here'));
    await settle(t, until: () => ark.stage == Stage.open);
    expect(find.textContaining('Nothing here yet'), findsOneWidget);
  });

  testWidgets('a note is written on a verse, changed, deleted and brought back', (t) async {
    final ark = await open(t, phone, samples: false, bible: true);
    await t.tap(find.text('Ro'));
    await settle(t);
    await t.tap(find.byTooltip('New note'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '2');
    await t.tap(find.text('Write'));
    await t.pumpAndSettle();
    expect(find.text('Romans 1:2'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Title'), 'Made here');
    await t.enterText(find.widgetWithText(TextField, 'Your note'), 'First words');
    await t.tap(find.byType(BackButton));
    await settle(t, until: () => ark.study.notes.isNotEmpty);
    final n = ark.study.notes.single;
    expect((n.title, n.text, n.place), ('Made here', 'First words', 'Romans 1:2'));

    await t.tap(find.text('Made here'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'First words'), 'Better words');
    await t.tap(find.byType(BackButton));
    await settle(t, until: () => ark.study.notes.single.text == 'Better words');
    expect(ark.records.of('note').length, 1);

    await t.tap(find.text('Made here'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Delete note'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await settle(t, until: () => ark.study.notes.isEmpty);
    expect(ark.bin.single.record['title'], 'Made here');
    await t.runAsync(() => ark.bringBack(ark.bin.single.record));
    expect(ark.study.notes.single.text, 'Better words');
  });

  testWidgets('a backup is shared to Ark, and a file to restore is made from it', (t) async {
    final native = TestNative()..shared = madeUp(made: DateTime.now());
    final ark = await open(t, phone, samples: false, native: native);
    await settle(t, until: () => find.text('Whose backup is this?').evaluate().isNotEmpty);
    await t.tap(find.textContaining('This P'));
    await settle(t, until: () => ark.study.notes.length == 4);
    expect(ark.study.publications.map((p) => p.key), contains('w|20260100'));
    expect(ark.study.bookmarks.single.title, 'Romans 12');
    await t.runAsync(() => ark.saveNote(null, id: Ark.newId(), title: 'From Ark', text: 'x', tags: {'New'}, place: const Place.verse(40, 5).key, verse: 3));
    await t.pumpAndSettle();
    await t.tap(find.text('Backups').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Make a file to restore'));
    await t.pump(); // the progress line never settles
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Nothing new since'));
    await settle(t, until: () => find.text('Saved and checked').evaluate().isNotEmpty);
    final out = (await t.runAsync(() => Ark.look(native.saved!)))!;
    expect(out.holding.values.where((v) => v['title'] == 'From Ark'), hasLength(1));
    expect(out.holding.keys.where((k) => k.startsWith('note/')), hasLength(5));
  });

  testWidgets('a question is answered with a tap', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.runAsync(() async {
      await ark.take(await Ark.look(madeUp()), ours: true);
      await ark.take(await Ark.look(madeUp(device: 'Other', also: (db) => db.execute("update Note set Content = 'Other words' where NoteId = 1"))), ours: false);
    });
    await t.pumpAndSettle();
    await t.tap(find.text('Backups').last);
    await t.pumpAndSettle();
    await t.tap(find.text('1 question for you'));
    await t.pumpAndSettle();
    await t.tap(find.text('Other words'));
    await settle(t, until: () => ark.questions.isEmpty);
    expect(find.text('All answered.'), findsOneWidget);
    expect(ark.study.notes.firstWhere((n) => n.id == 'N-1').text, 'Other words');
  });

  testWidgets('Bible text: verses beside notes, and words are found', (t) async {
    final native = TestNative();
    await open(t, phone, bible: true, native: native);
    await t.tap(find.text('Ro'));
    await t.pumpAndSettle();
    expect(find.textContaining('for verse 2,'), findsOneWidget);
    await t.tap(find.text('2').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Open in JW Library'));
    await t.pumpAndSettle();
    expect(native.opened, ['45 12 2']);
  });

  testWidgets('a page saves itself when Ark goes to the background', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.tap(find.text('Pages').last);
    await t.pumpAndSettle();
    await t.tap(find.text('New page'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'See Romans 12:2');
    await t.pump();
    expect(find.text('Romans 12:2'), findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await settle(t, until: () => ark.study.pages.isNotEmpty);
    expect(ark.study.mentions(45, 12).keys, [2]);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
  });

  testWidgets('nothing typed, nothing saved', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.tap(find.text('Pages').last);
    await t.pumpAndSettle();
    await t.tap(find.text('New page'));
    await t.pumpAndSettle();
    await t.tap(find.byType(BackButton));
    await settle(t);
    expect(ark.study.pages, isEmpty);
    expect(find.byType(PageEditor), findsNothing);
  });

  test('page signs: headings, to-dos and bold go on and off again', () {
    final c = StyledText(text: 'one\ntwo')..selection = const TextSelection.collapsed(offset: 5);
    c.line('# ');
    expect(c.text, 'one\n# two');
    c.line('[ ] ');
    c.line('[ ] ');
    expect(c.text, 'one\n[x] two');
    c.line('[ ] ');
    expect(c.text, 'one\ntwo');
    c.selection = const TextSelection(baseOffset: 0, extentOffset: 3);
    c.around('**');
    expect(c.text, '**one**\ntwo');
    c.around('**');
    expect(c.text, 'one\ntwo');
  });

  test('verses named in a text', () {
    expect(versesIn('Ro 12:2, Psalm 83:18; 1 John 4:8 and John 3:16. Not Romans 99:1.').map((v) => '${v.book} ${v.chapter}:${v.verse}'), ['45 12:2', '19 83:18', '62 4:8', '43 3:16']);
  });

  test('the version shown is the version built', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('version: $appVersion+'));
  });
}
