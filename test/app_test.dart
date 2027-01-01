import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ark/answer.dart';
import 'package:ark/ark.dart';
import 'package:ark/follow.dart';
import 'package:ark/library.dart' show rightName;
import 'package:ark/jw/backup.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/joining.dart';
import 'package:ark/notes.dart' show NotePage;
import 'package:ark/mark_bar.dart';
import 'package:ark/page_view.dart';
import 'package:ark/player.dart';
import 'package:ark/parts.dart';
import 'package:ark/questions.dart';
import 'package:ark/reading.dart';
import 'package:ark/rich.dart';
import 'package:ark/version.dart';
import 'package:ark/speed.dart';
import 'package:ark/study.dart';
import 'package:ark/vault/change.dart' show Change;
import 'package:ark/verse_box.dart';
import 'package:ark/writing.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';

import 'jw/folder_test.dart' show does;
import 'jw/made_up.dart';
import 'made_up_pubs.dart' as pubs;
import 'try_ark.dart';

const phone = Size(390, 844), surface = Size(1280, 800);

/// Goes to a tab. On a phone some are behind More.
Future<void> to(WidgetTester t, String name) async {
  if (find.byKey(ValueKey('tab $name')).evaluate().isNotEmpty) {
    await t.ensureVisible(find.byKey(ValueKey('tab $name')));
    await t.tap(find.byKey(ValueKey('tab $name')));
  } else {
    final i = ['Home', 'Bible', 'Library', 'Notes'].indexOf(name);
    await t.tap(find.byType(NavigationDestination).at(i < 0 ? 4 : i));
    await settle(t);
    if (i < 0) {
      await t.ensureVisible(find.widgetWithText(Line, name).last);
      await t.tap(find.widgetWithText(Line, name).last);
    }
  }
  await settle(t);
}

Future<void> press(WidgetTester t, Finder f) async {
  // Lists build what's near; go down until it's there.
  for (var i = 0; i < 40 && f.evaluate().isEmpty; i++) {
    final list = find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical).hitTestable();
    await t.drag(list.at([for (final e in list.evaluate()) find.descendant(of: find.byElementPredicate((x) => x == e), matching: find.byKey(const ValueKey('tab Home'))).evaluate().isEmpty].indexOf(true)), const Offset(0, -120), warnIfMissed: false);
    await settle(t);
  }
  await t.ensureVisible(f.last);
  await t.pumpAndSettle();
  await t.tap(f.last);
  await settle(t);
}

/// Types into the formatted field that's open.
Future<void> write(WidgetTester t, String words) async {
  final c = t.widget<QuillEditor>(find.byType(QuillEditor).last).controller;
  c.replaceText(0, c.document.length - 1, words, TextSelection.collapsed(offset: words.length));
  await t.pump(const Duration(seconds: 2));
  await settle(t);
}

Future<void> scrollTo(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 160, scrollable: find.descendant(of: find.byType(ListView).hitTestable().first, matching: find.byType(Scrollable)).first);
  await t.pumpAndSettle();
}

void main() {
  for (final size in const [Size(320, 568), phone, Size(844, 390), surface]) {
    for (final text in [1.0, 2.0]) {
      testWidgets('every screen fits ${size.width.toInt()} × ${size.height.toInt()}, text × $text', (t) async {
        final ark = await open(t, size, text: text, mode: text == 2 ? Brightness.dark : Brightness.light, bible: true);
        await t.runAsync(() async {
          await ark.save([
            (kind: 'page', id: 'p', fields: {'title': 'A made-up page', 'text': '# One\n- two **three**\n[ ] Romans 12:2', 'section': 'Talks', 'modified': '2026-12-01T00:00:00Z'}),
            (kind: 'note', id: 'gone', fields: {'title': 'Old', 'gone': true}),
          ]);
          await ark.take(await Ark.look(madeUp()), ours: true);
        });
        await settle(t);
        void good(String what) => expect(t.takeException(), isNull, reason: what);
        good('home');
        Future<void> go(String name) async {
          await to(t, name);
          good(name);
        }

        await go('Bible');
        await press(t, find.text('Ro'));
        good('chapter');
        await go('Library');
        await go('Notes');
        await press(t, find.byTooltip('New note'));
        good('new note');
        await t.binding.handlePopRoute();
        await settle(t);
        await go('Audio');
        await go('Browse');
        for (final part in ['Typed answers', 'Bookmarks', 'Highlights', 'Files']) {
          await press(t, find.textContaining(part));
          good('Browse, $part');
        }
        await go('Settings');
        Finder row(String g) => find.byWidgetPredicate((w) => w is Line && w.title == g && w.icon != null);
        for (final group in ['Appearance', 'Reading', 'Notes and writing', 'Devices', 'Downloads', 'Safety', 'Updates', 'About', 'JW Library']) {
          final list = find.byType(ListView).hitTestable().first;
          await t.drag(list, const Offset(0, 3000), warnIfMissed: false);
          await settle(t);
          for (var i = 0; i < 40 && row(group).hitTestable().evaluate().isEmpty; i++) {
            await t.drag(list, const Offset(0, -80), warnIfMissed: false);
            await t.pumpAndSettle();
          }
          await t.tap(row(group).hitTestable().first);
          await settle(t);
          good(group);
          if (find.byType(BackButton).hitTestable().evaluate().isNotEmpty) {
            await t.tap(find.byType(BackButton).hitTestable());
            await settle(t);
          }
        }
      });
    }
  }

  testWidgets('phone: a book opens at its newest note, and back returns', (t) async {
    await open(t, phone);
    await to(t, 'Bible');
    await press(t, find.text('Ro'));
    expect(find.text('Romans 12'), findsOneWidget);
    expect(find.text('What shapes my thinking').hitTestable(), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Ro').hitTestable(), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Recent notes').hitTestable(), findsOneWidget);
  });

  testWidgets('home leads to a recent note, and to the search', (t) async {
    await open(t, phone);
    await press(t, find.text('What shapes my thinking'));
    expect(find.byType(NoteForm), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    await t.drag(find.byType(ListView).hitTestable().first, const Offset(0, 3000));
    await settle(t);
    await press(t, find.text('Search everything'));
    await t.enterText(find.byType(TextField).hitTestable(), 'lamp psalms');
    await settle(t);
    expect(find.textContaining('Three parts', findRichText: true).hitTestable(), findsNothing);
    expect(find.textContaining('A lamp, then a light', findRichText: true).hitTestable(), findsOneWidget);
    // Only the Bible: the notes go.
    await press(t, find.text('Bible').hitTestable().last);
    expect(find.textContaining('A lamp, then a light', findRichText: true).hitTestable(), findsNothing);
  });

  testWidgets('Surface: books and chapter side by side', (t) async {
    await open(t, surface);
    await to(t, 'Bible');
    expect(find.text('Hebrew-Aramaic Scriptures'), findsOneWidget);
    expect(find.text('Romans 12'), findsOneWidget);
    await press(t, find.text('Pr'));
    expect(find.text('Proverbs 3'), findsOneWidget);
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

  testWidgets('first start: begin here, or type the key of another device', (t) async {
    final ark = await open(t, phone, fresh: true);
    ScanCode.camera = (_) => const SizedBox.expand();
    addTearDown(() => ScanCode.camera = null);
    await t.tap(find.text('I have Ark on another device'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('Type the key instead').hitTestable());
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
    expect(find.text('Bring in your JW Library notes'), findsOneWidget);
  });

  for (final size in [phone, surface]) {
    testWidgets('a verse number writes a note right there, no questions asked (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, samples: false, bible: true);
      await to(t, 'Bible');
      await press(t, find.text('Ro'));
      await t.tap(find.bySemanticsLabel('Verse 2, write a note'));
      await settle(t);
      expect(find.byType(AlertDialog), findsNothing);
      await t.enterText(find.widgetWithText(TextField, 'Title'), 'Made here');
      await write(t, 'First words');
      final n = ark.study.notes.single;
      expect((n.title, n.text, n.place), ('Made here', 'First words', 'Romans 1:2'));

      // A tag is typed in its own label.
      await t.enterText(find.widgetWithText(TextField, 'Add a tag'), 'Talks,');
      await settle(t);
      await t.tap(find.byTooltip('Close'));
      await settle(t);
      expect(ark.study.notes.single.tags, ['Talks']);
      expect(find.byType(NoteForm), findsNothing);

      await press(t, find.text('Made here'));
      await write(t, 'Better words');
      expect(ark.study.notes.single.text, 'Better words');
      await t.tap(find.byTooltip('More to do').hitTestable().last);
      await settle(t);
      await t.tap(find.text('Delete note').hitTestable());
      await settle(t);
      expect(ark.bin.single.record['title'], 'Made here');
      await t.tap(find.text('Undo'));
      await settle(t);
      expect(ark.study.notes.single.text, 'Better words');
    });
  }

  testWidgets('a note on the whole chapter goes to its very start', (t) async {
    final ark = await open(t, phone, samples: false, bible: true);
    await to(t, 'Bible');
    await press(t, find.text('Ro'));
    await press(t, find.text('Note on this chapter'));
    await write(t, 'About all of it');
    expect((ark.study.notes.single.verse, ark.study.notes.single.chapter), (null, 1));
  });

  testWidgets('opening a note and leaving it changes nothing at all', (t) async {
    final ark = await open(t, phone);
    final before = ark.records.seen.toString();
    await press(t, find.text('What shapes my thinking'));
    await t.tap(find.byTooltip('Write'));
    await settle(t);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(ark.records.seen.toString(), before);
  });

  testWidgets('formatting stays in Ark, and survives new words from JW Library', (t) async {
    final ark = await open(t, surface, samples: false);
    await t.runAsync(() async {
      final rich = Rich.ops([{'insert': 'Wait '}, {'insert': 'three', 'attributes': {'bold': true}}, {'insert': ' seconds\n'}]);
      await ark.saveNote('n', title: 'T', text: rich.text, rich: rich.kept, put: const Put(null));
      expect(ark.records['note/n']!['text'], 'Wait three seconds');
      await ark.save([(kind: 'note', id: 'n', fields: {'text': 'Wait three long seconds'})]);
    });
    await settle(t);
    await press(t, find.text('T'));
    await t.tap(find.byTooltip('Write'));
    await settle(t);
    final asks = find.text('These words come from JW Library.');
    expect(asks, findsOneWidget);
    await t.tap(find.text('Use mine from before'));
    await settle(t, until: () => ark.study.notes.single.text == 'Wait three seconds');
    expect(ark.study.notes.single.text, 'Wait three seconds');
    expect(asks, findsNothing);
    // Taken back, and then left as JW Library has it: it doesn't ask again.
    await t.tap(find.text('Undo'));
    await t.pump(const Duration(seconds: 2));
    await settle(t, until: () => ark.study.notes.single.text == 'Wait three long seconds');
    expect(Rich.parse(ark.study.notes.single.before)!.text, 'Wait three seconds');
    expect(asks, findsOneWidget);
    await t.tap(find.byTooltip('Keep these words'));
    await settle(t, until: () => ark.study.notes.single.before == null);
    expect(asks, findsNothing);
    final n = ark.study.notes.single;
    expect((n.text, n.before, n.rich.changed, n.rich.rich.text), ('Wait three long seconds', null, false, 'Wait three long seconds'));
  });

  testWidgets('JW Library\'s words are left as they are with one tap, before anything was typed', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.runAsync(() async {
      final rich = Rich.ops([{'insert': 'Wait '}, {'insert': 'three', 'attributes': {'bold': true}}, {'insert': ' seconds\n'}]);
      await ark.saveNote('n', title: 'T', text: rich.text, rich: rich.kept, put: const Put(null));
      await ark.save([(kind: 'note', id: 'n', fields: {'text': 'Wait three long seconds'})]);
    });
    await settle(t);
    await press(t, find.text('T'));
    await t.tap(find.byTooltip('Keep these words'));
    await settle(t, until: () => !ark.study.notes.single.rich.changed);
    expect(find.text('These words come from JW Library.'), findsNothing);
    expect((ark.study.notes.single.rich.changed, ark.study.notes.single.text, ark.study.notes.single.before), (false, 'Wait three long seconds', null));
  });

  testWidgets('a note open in two places here isn\'t another device; one that really became two is said once', (t) async {
    final ark = await open(t, surface, samples: false);
    await t.runAsync(() => ark.saveNote('n', title: 'T', text: 'First words', put: const Put(null)));
    await settle(t);
    await press(t, find.text('T'));
    await t.tap(find.byTooltip('Write').hitTestable());
    await settle(t);
    final under = find.byType(SheetField).hitTestable().evaluate().single.widget as SheetField;
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => NotePage(ark: ark, id: 'n', note: ark.study.notes.single))).ignore();
    await settle(t);
    if (find.byTooltip('Write').hitTestable().evaluate().isNotEmpty) {
      await t.tap(find.byTooltip('Write').hitTestable());
      await settle(t);
    }
    final here = (find.byType(SheetField).hitTestable().evaluate().last.widget as SheetField).sheet;
    expect(identical(here, under.sheet), isFalse);
    final said = find.textContaining('Both versions are kept');
    for (final more in const [' and', ' some', ' more']) {
      here.control.replaceText(here.control.document.length - 1, 0, more, null);
      await t.pump(const Duration(seconds: 2));
      await settle(t);
      expect(said, findsNothing, reason: more);
    }
    expect(ark.study.notes.single.text, 'First words and some more');
    expect(under.sheet.rich.text, 'First words and some more');
    // Now another device had it too, without knowing of these.
    here.control.replaceText(0, 5, 'Last', null);
    await t.runAsync(() => ark.vault.receive([Change(device: 'elsewhere', seq: 1, at: 9, kind: 'note', id: 'n', fields: const {'text': 'Something else'})]));
    await t.pump(const Duration(seconds: 2));
    await settle(t, until: () => ark.study.notes.length > 1);
    expect(said, findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await settle(t);
    here.control.replaceText(0, 4, 'Once', null);
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(said, findsNothing);
    expect(ark.study.notes, hasLength(2));
  });

  testWidgets('a scripture in a note opens the floating box, and from there the Bible', (t) async {
    final ark = await open(t, surface, samples: false, bible: true);
    await t.runAsync(() => ark.saveNote('n', title: 'T', text: 'See Gen 1:5, 6 today', put: const Put(null)));
    await t.runAsync(() => ark.setBubbles(true));
    await settle(t);
    await press(t, find.text('T'));
    await t.tap(find.text('Genesis 1:5, 6'));
    await settle(t);
    final box = find.byType(VerseBox);
    expect(box, findsOneWidget);
    // The whole chapter is there from the start, a line shows on either side,
    // and scrolling changes neither shape nor place.
    final view = find.descendant(of: box, matching: find.byType(Scrollable)), at = t.getRect(box), s = t.state<ScrollableState>(view).position;
    expect(s.pixels, greaterThan(0));
    expect(s.maxScrollExtent, greaterThan(s.pixels));
    final whole = s.maxScrollExtent;
    await t.drag(view, const Offset(0, 60));
    await t.pumpAndSettle();
    expect(t.getRect(box), at);
    expect(s.maxScrollExtent, whole);
    await t.tap(find.descendant(of: box, matching: find.byTooltip('Open in the Bible')));
    await settle(t);
    expect(find.text('Genesis 1'), findsOneWidget);
    expect(box, findsNothing);
  });

  testWidgets('a backup is shared to Ark, and a file to restore is made from it', (t) async {
    // The boat that sails while it's brought in would never let the clock settle.
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    final native = TestNative()..inbox.add(('Made up.jwlibrary', madeUp(made: DateTime.now())));
    final ark = await open(t, phone, samples: false, native: native);
    await settle(t, until: () => find.text('Whose backup is this?').evaluate().isNotEmpty);
    await t.tap(find.textContaining('This P'));
    await settle(t, until: () => ark.study.notes.length == 4);
    expect(ark.study.publications.map((p) => p.key), contains('w|20260100'));
    expect(ark.study.bookmarks.single.title, 'Romans 12');
    await t.runAsync(() => ark.saveNote(Ark.newId(), title: 'From Ark', text: 'x', add: {'New'}, put: const Put(Place.verse(40, 5), block: [2, 3])));
    await settle(t);
    await to(t, 'Settings');
    await press(t, find.text('JW Library'));
    await press(t, find.text('Make a file to restore'));
    await t.tap(find.text('Nothing new since'));
    for (var i = 0; i < 100 && find.text('Saved and checked').evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 50));
    }
    await settle(t, until: () => find.text('Saved and checked').evaluate().isNotEmpty);
    final out = (await t.runAsync(() => Ark.look(native.saved!)))!;
    expect(out.holding.values.where((v) => v['title'] == 'From Ark'), hasLength(1));
    expect(out.holding.keys.where((k) => k.startsWith('note/')), hasLength(5));

    // On a phone it can go straight to JW Library; going back changes nothing.
    await t.tap(find.text('Got it'));
    await settle(t);
    native
      ..phone = true
      ..picksApp = false;
    Future<void> again() async {
      await press(t, find.text('Make a file to restore'));
      await t.tap(find.text('Nothing new since'));
      for (var i = 0; i < 100 && find.text('The file is ready').evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pump(const Duration(milliseconds: 400)); // a bar goes on meanwhile
      await t.tap(find.text('Share'));
      await settle(t);
    }

    await again();
    expect(native.sent, isNull);
    expect(find.text('Nothing new since'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await settle(t);
    native.picksApp = true;
    await again();
    await settle(t, until: () => find.text('Checked and shared').evaluate().isNotEmpty);
    expect((await t.runAsync(() => Ark.look(native.sent!)))!.holding.keys.where((k) => k.startsWith('note/')), hasLength(5));
  });

  testWidgets('a highlight in two colours is judged on the page itself', (t) async {
    final ark = await open(t, phone, samples: false, bible: true);
    await t.runAsync(() async {
      await ark.take(await Ark.look(madeUp()), ours: true);
      await ark.take(await Ark.look(madeUp(device: 'Other', also: (db) => db.execute('update UserMark set ColorIndex = 5 where UserMarkId = 1'))), ours: false);
    });
    await settle(t);
    expect(ark.questions.length, 1);
    await press(t, find.text('1 question for you'));
    await press(t, find.text('Romans 12:2'));
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.descendant(of: find.byType(Dialog), matching: find.byType(MarkedText)), findsWidgets);
    await t.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Other')));
    await settle(t);
    await t.tap(find.text('Keep this one'));
    await settle(t, until: () => ark.questions.isEmpty);
    await settle(t);
    expect(ark.study.marks.firstWhere((m) => m.id == 'M-1').colour, 5);
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('All answered.'), findsOneWidget);
  });

  testWidgets('two versions of a note both stay, and empty words give way', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.runAsync(() async {
      await ark.take(await Ark.look(madeUp()), ours: true);
      await ark.take(await Ark.look(madeUp(device: 'Other', also: (db) => db.execute("update Note set Content = 'Other words' where NoteId = 1; update Note set Content = '' where NoteId = 2; update Note set Content = 'Filled' where NoteId = 3"))), ours: false);
      await ark.keepBoth();
    });
    await settle(t);
    expect(ark.questions, isEmpty);
    expect(ark.study.notes.where((n) => n.title == 'On two verses').map((n) => n.text).toSet(), {'Line one\nLine two', 'Other words'});
    expect(ark.study.notes.firstWhere((n) => n.id == 'N-2').text, 'No title here');
    expect(ark.study.notes.firstWhere((n) => n.id == 'N-3').text, 'Filled');
  });

  testWidgets('a bookmark that differs is chosen, and goes into the file', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.runAsync(() async {
      await ark.take(await Ark.look(madeUp()), ours: true);
      await ark.take(await Ark.look(madeUp(device: 'Other', also: (db) => db.execute("insert into Location values (9,40,5,null,null,0,'nwtsty',0,0,'Matthew 5'); update Bookmark set LocationId = 9, Title = 'Matthew 5', BlockIdentifier = 3"))), ours: false);
    });
    await settle(t);
    final apart = ark.bookmarksApart.single;
    await t.runAsync(() => ark.pickBookmark(apart.record, apart.other));
    expect(ark.bookmarksApart, isEmpty);
    expect(ark.study.bookmarks.single.title, 'Matthew 5');
    final (_, holds) = (await t.runAsync(() async => Backup.open(madeUp()).merged(ark.records, DateTime.now())))!;
    expect(holds['bookmark/nwtsty|0|0|||||1 0']!['place'], const Place.verse(40, 5).key);
  });

  testWidgets('the verse box follows the finger exactly, from the middle', (t) async {
    final ark = await open(t, surface, samples: false, bible: true);
    await t.runAsync(() => ark.saveNote('n', title: 'T', text: 'See Gen 1:5, 6 today', put: const Put(null)));
    await settle(t);
    await press(t, find.text('T'));
    await t.tap(find.text('Genesis 1:5, 6'));
    await settle(t);
    final box = find.byType(VerseBox), at = t.getRect(box);
    expect((at.center.dx - surface.width / 2).abs(), lessThan(60));
    expect((at.center.dy - surface.height / 2).abs(), lessThan(20));
    final g = await t.startGesture(at.topCenter + const Offset(0, 14), kind: PointerDeviceKind.mouse);
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(-12, 7));
      await t.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await t.pumpAndSettle();
    final moved = t.getRect(box).topLeft - at.topLeft;
    expect((moved.dx + 120).abs(), lessThan(4));
    expect((moved.dy - 70).abs(), lessThan(4));
  });

  testWidgets('folders hold pages, and a sticky note is ticked off in the list', (t) async {
    final ark = await open(t, phone, samples: false);
    final r = Rich.ops([{'insert': 'Find a picture'}, {'insert': '\n', 'attributes': {'list': 'unchecked'}}]);
    await t.runAsync(() async {
      await ark.savePage('p', title: 'A talk', text: 'x', section: 'Talks/Public');
      await ark.savePage('s', title: 'Study ideas', text: r.text, rich: r.kept, section: 'Talks', sticky: true);
    });
    await to(t, 'Notes');
    expect(ark.folders, ['Talks', 'Talks/Public']);
    await press(t, find.text('2 inside').hitTestable());
    expect(find.text('Study ideas').hitTestable(), findsOneWidget);
    expect(find.text('A talk').hitTestable(), findsNothing);
    await press(t, find.text('Find a picture').hitTestable());
    expect(ark.study.pages.firstWhere((p) => p.id == 's').rich.lines.first.block['list'], 'checked');
    await press(t, find.text('1 inside').hitTestable());
    expect(find.text('A talk').hitTestable(), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.text('Study ideas').hitTestable(), findsOneWidget);
    await t.runAsync(() => ark.renameFolder('Talks', 'Speaking'));
    expect(ark.folders, ['Speaking', 'Speaking/Public']);
    await t.runAsync(() => ark.dropFolder('Speaking/Public'));
    expect(ark.study.pages.firstWhere((p) => p.id == 'p').section, 'Speaking');
  });

  testWidgets('a recording is kept encrypted, plays, and comes back from the bin', (t) async {
    final native = TestNative()..sound = ('My talk.mp3', Uint8List.fromList([9, 9, 9]));
    final ark = await open(t, phone, samples: false, native: native);
    await to(t, 'Audio');
    await t.tap(find.bySemanticsLabel('Record'));
    for (var i = 0; i < 10; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await t.pump(const Duration(milliseconds: 60));
    }
    expect(find.text('Recording'), findsOneWidget);
    await t.tap(find.text('Stop and keep'));
    await settle(t, until: () => ark.clips.isNotEmpty);
    await settle(t);
    expect(File(ark.tape.path).existsSync(), isFalse);
    expect(await t.runAsync(() => ark.vault.file(ark.clips.single.file)), [1, 2, 3, 4]);
    await t.tap(find.text('Add a file'));
    await settle(t, until: () => ark.clips.length == 2);
    final c = ark.clips.firstWhere((c) => c.title == 'My talk');
    expect((c.type, c.size), ('mp3', 3));
    await press(t, find.text('My talk'));
    await press(t, find.byTooltip('Play').hitTestable());
    expect(ark.player.id, c.id);
    await t.pageBack();
    await settle(t);
    expect(find.byType(SeekWave), findsOneWidget);
    await press(t, find.byTooltip('More for My talk'));
    await press(t, find.text('Delete'));
    expect(ark.clips.length, 1);
    await t.runAsync(() => ark.eraseAudio(ark.bin.single.record));
    expect(ark.bin, isEmpty);
    expect(await t.runAsync(() => ark.vault.hasFile(c.file)), isFalse);
  });

  testWidgets('browse counts everything, and shows what JW Library keeps to itself', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.runAsync(() async => ark.take(await Ark.look(madeUp()), ours: true));
    await to(t, 'Browse');
    await settle(t, until: () => find.text('My list').evaluate().isNotEmpty);
    expect(find.text('highlights'), findsOneWidget);
    await press(t, find.text('A made-up item'));
    await press(t, find.textContaining('Typed answers'));
    expect(find.text('A typed answer'), findsOneWidget);
  });

  testWidgets('a typed answer stands in its box in the article, and can be changed there', (t) async {
    final ark = await open(t, phone, samples: false);
    const at = Place(symbol: 'w', issue: 20261200, language: 0, document: 101);
    await does(t, () => ark.saveAnswer(at, 'tt40', 'Made-up answer', title: 'A Made-up Article'));
    await to(t, 'Library');
    await press(t, find.text('Watchtower').hitTestable().first);
    await t.enterText(find.byType(TextField).hitTestable(), '2026');
    await settle(t);
    await press(t, find.text('December 2026').hitTestable().first);
    await settle(t, until: () => find.text('A Made-up Article').evaluate().isNotEmpty);
    await press(t, find.text('A Made-up Article').hitTestable().last);
    await settle(t, until: () => find.byType(AnswerBox).evaluate().isNotEmpty);
    expect(find.text('Made-up answer'), findsOneWidget);
    await t.enterText(find.byType(AnswerBox), 'Changed here');
    await t.pump(const Duration(seconds: 2));
    await settle(t, until: () => ark.study.answers[101]!.single.text == 'Changed here');
    // Another device had something else: it's chosen, not written over.
    await does(t, () => ark.vault.write([(kind: 'answer', id: '${at.key} tt40', fields: {'text': 'From elsewhere'})], by: 'other', knowing: const {}));
    FocusManager.instance.primaryFocus?.unfocus();
    await does(t, () => ark.saveNote('new', title: 'So Ark looks again'));
    await settle(t);
    await press(t, find.byType(AnswerBox));
    expect(find.text('Both'), findsOneWidget);
    await press(t, find.text('Both'));
    await press(t, find.text('Keep both'));
    await settle(t, until: () => ark.questions.isEmpty);
    expect(ark.study.answers[101]!.single.text, 'Changed here\nFrom elsewhere');
    await t.enterText(find.byType(AnswerBox), '');
    await t.pump(const Duration(seconds: 2));
    await settle(t, until: () => ark.study.answers.isEmpty);
  });

  testWidgets('answers that differ are settled for a whole article at once', (t) async {
    final ark = await open(t, phone, samples: false);
    const at = Place(symbol: 'w', issue: 20261200, language: 0, document: 101);
    await does(t, () async {
      for (final (by, word) in [('a', 'one'), ('b', 'two')]) {
        await ark.vault.write([for (var i = 1; i < 4; i++) (kind: 'answer', id: '${at.key} tt$i', fields: {'place': at.key, 'text': 'Answer $i, $word'})], by: by, knowing: const {});
      }
      await ark.vault.write([(kind: 'setting', id: 'from:${ark.vault.device}.a', fields: {'name': 'Tablet'})]);
    });
    await does(t, () => ark.saveNote('new', title: 'So Ark looks again'));
    expect(ark.questions.length, 3);
    unawaited(Navigator.of(t.element(find.byType(Scaffold).first)).push(MaterialPageRoute<void>(builder: (_) => Questions(ark: ark))));
    await settle(t);
    await press(t, find.text('Use all from Tablet'));
    await settle(t, until: () => ark.questions.isEmpty);
    expect([for (final a in ark.study.answers[101]!) a.text], ['Answer 1, one', 'Answer 2, one', 'Answer 3, one']);
  });

  testWidgets('publications shared to Ark go to the library, whatever the phone calls them', (t) async {
    final book = (await t.runAsync(pubs.jwpub))!;
    expect(rightName('w_E_209901.bin', book), 'w_E_209901.jwpub');
    expect(rightName('File', pubs.epub(padding: 10)), 'File.epub');
    expect(rightName('a.b.zip', pubs.pdf()), 'a.b.pdf');
    expect(rightName('Backup.zip', madeUp(made: DateTime.now())), 'Backup.jwlibrary');
    final native = TestNative();
    final ark = await open(t, phone, samples: false, native: native);
    native.inbox.addAll([('First.txt', Uint8List.fromList(utf8.encode('Made-up words'))), ('Second.html', Uint8List.fromList(utf8.encode('<p>More made-up words</p>')))]);
    native.ready!();
    await settle(t, until: () => ark.own.length == 2);
    expect(ark.own.map((o) => o.name), unorderedEquals(['First', 'Second']));
    expect(t.takeException(), isNull);
  });

  testWidgets('one shared while the last is still being added is taken too', (t) async {
    final native = TestNative(), ark = await open(t, phone, samples: false, native: native);
    (String, Uint8List) file(int i) => ('File $i.txt', Uint8List.fromList(utf8.encode('Made-up words $i')));
    native.inbox.add(file(0));
    native.ready!();
    for (var i = 1; i < 6; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
      await t.pump();
      native.inbox.add(file(i));
      native.ready!();
    }
    for (var i = 0; i < 5 && ark.own.length < 6; i++) {
      await settle(t, until: () => ark.own.length == 6);
    }
    expect(ark.own.map((o) => o.name), unorderedEquals([for (var i = 0; i < 6; i++) 'File $i']));
    expect(native.inbox, isEmpty);
  });

  testWidgets('many shared at once: a bad one stops no other, and no page opens for each', (t) async {
    final native = TestNative(), ark = await open(t, phone, samples: false, native: native);
    (String, Uint8List) file(int i) => ('File $i.txt', Uint8List.fromList(utf8.encode('Made-up words $i')));
    native.inbox.addAll([file(0), file(1), ('broken', Uint8List(0)), file(2), ('Odd.pdf', Uint8List.fromList([1, 2, 3])), file(3)]);
    native.ready!();
    await settle(t, until: () => native.inbox.isEmpty && ark.own.length == 4);
    await settle(t);
    expect(ark.own.map((o) => o.name), unorderedEquals(['File 0', 'File 1', 'File 2', 'File 3']));
    expect(find.textContaining('4 files added to the Library. 2 weren\'t.'), findsOneWidget);
    expect(find.text('Library').hitTestable(), findsWidgets);
    expect(native.inbox, isEmpty);
  });

  testWidgets('a page that isn\'t seen isn\'t drawn again until it is', (t) async {
    final news = ValueNotifier(0), seen = ValueNotifier(true);
    var drawn = 0;
    await t.pumpWidget(ValueListenableBuilder(
      valueListenable: seen,
      child: Follow(to: news, builder: (_, _) => Text('${news.value} ${drawn++}', textDirection: TextDirection.ltr)),
      builder: (_, on, child) => TickerMode(enabled: on, child: child!),
    ));
    seen.value = false;
    await t.pump();
    final before = drawn;
    news.value = 1;
    await t.pump();
    news.value = 2;
    await t.pump();
    expect(drawn, before);
    seen.value = true;
    await t.pump();
    expect(find.textContaining('2 '), findsOneWidget);
  });

  testWidgets('a file of one\'s own is read and marked like any other, and never leaves the device', (t) async {
    final native = TestNative()..book = ('Private talk.txt', Uint8List.fromList(utf8.encode('First made-up part\n\nSecond made-up part')));
    final ark = await open(t, phone, samples: false, native: native);
    await to(t, 'Library');
    await t.tap(find.byTooltip('Add a file'));
    await settle(t);
    await t.tap(find.text('Choose a file'));
    await settle(t, until: () => find.text('Your own file. It stays on this device.').evaluate().isNotEmpty);
    final f = ark.own.single;
    await press(t, find.widgetWithText(Line, 'Private talk'));
    await settle(t, until: () => find.byType(MarkedText).evaluate().isNotEmpty);
    expect(find.byTooltip('Open in JW Library'), findsNothing);
    final at = Place(symbol: f.key.split('|').first, language: 0, document: f.parts.single.document);
    await t.runAsync(() async {
      await ark.highlight(Put(at, title: 'Private talk'), [[1, 1, 0, 1]], 3);
      await ark.saveNote('mine', title: 'On it', text: 'x', put: Put(at, block: [1, 2], title: 'Private talk'));
    });
    await settle(t);
    expect(ark.study.notes.single.where, contains('Private talk'));
    // Neither the words of the file nor its name is in anything that's sent.
    final sent = jsonEncode([for (final r in ark.records.all) [r.key, r.values]]);
    expect(sent.contains('Private'), isFalse);
    expect(sent.contains('made-up'), isFalse);
    // Clearing what was downloaded leaves it.
    await t.runAsync(ark.shelf.clear);
    expect((await t.runAsync(() async => (await ark.shelf.open(f.key)).contents))!.single.title, 'Private talk');
    // JW Library's file is made without it, and still passes its check.
    final (_, holds) = (await t.runAsync(() async => Backup.open(madeUp()).merged(ark.records, DateTime.now())))!;
    expect(holds.containsKey('note/mine'), isFalse);
    await t.runAsync(() => ark.dropOwn(f));
    expect(await t.runAsync(() => ark.vault.hasFile(f.file)), isFalse);
    expect(ark.study.notes.single.id, 'mine');
  });

  for (final size in [phone, surface]) {
    testWidgets('a PDF is shown as it looks, and its words are marked on it (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, samples: false);
      final key = (await t.runAsync(() => ark.addOwn('Booklet.pdf', pubs.pdf())))!;
      await to(t, 'Library');
      await press(t, find.text('Booklet'));
      await settle(t, until: () => find.text('Page 1').evaluate().isNotEmpty);
      await press(t, find.text('Page 1'));
      await settle(t, until: () => find.byType(LivePage).evaluate().isNotEmpty);
      final box = t.getRect(find.byKey(const ValueKey('paper'))), by = box.width / 612;
      Offset on(double x, double y) => box.topLeft + Offset(x, y) * by;
      // "Some made-up words", in the first line of its second piece.
      if (size == surface) {
        final g = await t.startGesture(on(64, 117), kind: PointerDeviceKind.mouse);
        await t.pump(const Duration(milliseconds: 50));
        await g.moveTo(on(140, 117));
        await t.pump(const Duration(milliseconds: 50));
        await g.moveTo(on(190, 117));
        await t.pump(const Duration(milliseconds: 50));
        await g.up();
        await g.removePointer();
      } else {
        final g = await t.startGesture(on(70, 117));
        await t.pump(const Duration(milliseconds: 700));
        await g.moveTo(on(190, 117));
        await t.pump(const Duration(milliseconds: 50));
        await g.up();
      }
      await settle(t);
      expect(find.byType(MarkBar), findsOneWidget);
      await t.tap(find.descendant(of: find.byType(MarkBar), matching: find.bySemanticsLabel('Green')));
      await settle(t, until: () => ark.study.inDocuments.isNotEmpty);
      final m = ark.study.inDocuments.values.single.single;
      expect((m.verse, m.colour, m.start), (2, 2, 0));
      expect(ark.counting.count.span('Some made-up words stand here', m.start, m.end), (0, 18));
      // A tap on it brings the bar back, for a note on it.
      await t.tapAt(on(100, 117));
      await settle(t);
      await t.tap(find.descendant(of: find.byType(MarkBar), matching: find.text('Note')));
      await settle(t);
      expect(find.byType(NoteForm), findsOneWidget);
      expect(find.text('Some made-up words'), findsOneWidget);
      // Its words alone, with the same highlight.
      await press(t, find.text('Text'));
      await settle(t, until: () => find.byType(MarkedText).evaluate().isNotEmpty);
      expect(t.widgetList<MarkedText>(find.byType(MarkedText)).expand((w) => w.marks).length, 1);
      expect(ark.isOwn(key), isTrue);
    });
  }

  testWidgets('highlights sit on the words themselves', (t) async {
    final ark = await open(t, surface, bible: true);
    await to(t, 'Bible');
    final marked = t.widgetList<MarkedText>(find.byType(MarkedText)).where((m) => m.marks.isNotEmpty).toList();
    expect(marked, isNotEmpty);
    expect(ark.counting.of, ark.study.marks.length);
    expect(ark.counting.placed, greaterThan(ark.counting.of * .8));
  });

  for (final size in [phone, surface]) {
    testWidgets('words are highlighted, recoloured, noted and cleared (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, samples: false, bible: true);
      await to(t, 'Bible');
      await press(t, find.text('Ro'));
      final state = find.byType(MarkedText).evaluate().map((e) => (e as StatefulElement).state as MarkedTextState).firstWhere((s) => s.widget.block.pid == 2);
      final text = state.widget.block.text;
      Rect word(String w) => state.place(text.indexOf(w), text.indexOf(w) + w.length)!;
      if (size == surface) {
        final g = await t.startGesture(word('words').centerLeft + const Offset(3, 0), kind: PointerDeviceKind.mouse);
        await t.pump(const Duration(milliseconds: 50));
        await g.moveTo(word('stand').center);
        await t.pump(const Duration(milliseconds: 50));
        await g.up();
        await g.removePointer();
      } else {
        await t.longPressAt(word('words').center);
      }
      await settle(t);
      expect(find.byType(MarkBar), findsOneWidget);
      expect(find.byTooltip('Take the highlight off'), findsNothing);
      await t.tap(find.descendant(of: find.byType(MarkBar), matching: find.bySemanticsLabel('Green')));
      await settle(t);
      // "Made-up words stand": whole words, even when the end was in the middle of one.
      final m = ark.study.marks.single;
      expect((m.colour, m.book, m.chapter, m.verse, m.start, m.end), (2, 45, 1, 2, 1, size == surface ? 2 : 1));
      expect(ark.records['mark/${m.id}']!['place'], const Place.verse(45, 1).key);
      expect(find.byType(MarkBar), findsNothing);

      Future<void> touch() async {
        await t.tapAt(word('words').center);
        await settle(t);
      }

      await touch();
      await t.tap(find.descendant(of: find.byType(MarkBar), matching: find.bySemanticsLabel('Pink')));
      await settle(t);
      expect((ark.study.marks.single.id, ark.study.marks.single.colour), (m.id, 4));

      await touch();
      await t.tap(find.widgetWithText(TextButton, 'Note'));
      await settle(t);
      await write(t, 'About these words');
      final n = ark.study.notes.single;
      expect((n.mark, n.colour, n.text, n.place), (m.id, 4, 'About these words', 'Romans 1:2'));
      await t.tap(find.byTooltip('Close'));
      await settle(t);

      await touch();
      await t.tap(find.byTooltip('Take the highlight off'));
      await settle(t);
      expect(ark.study.marks, isEmpty);
      // The note stays, in its colour.
      expect((ark.study.notes.single.mark, ark.study.notes.single.colour), (null, 4));
      await t.tap(find.text('Undo'));
      await settle(t);
      expect((ark.study.marks.single.id, ark.study.notes.single.mark), (m.id, m.id));
    });
  }

  testWidgets('a highlight can run over several verses, and goes when tapped elsewhere', (t) async {
    final ark = await open(t, surface, samples: false, bible: true);
    await to(t, 'Bible');
    await press(t, find.text('Ro'));
    MarkedTextState verse(int v) => find.byType(MarkedText).evaluate().map((e) => (e as StatefulElement).state as MarkedTextState).firstWhere((s) => s.widget.block.pid == v);
    Offset at(int v, String w) => verse(v).place(verse(v).widget.block.text.indexOf(w), verse(v).widget.block.text.indexOf(w) + w.length)!.center;
    Future<void> drag(Offset a, Offset b) async {
      final g = await t.startGesture(a, kind: PointerDeviceKind.mouse);
      await t.pump(const Duration(milliseconds: 50));
      await g.moveTo(b);
      await t.pump(const Duration(milliseconds: 50));
      await g.up();
      await g.removePointer();
      await settle(t);
    }

    await drag(at(1, 'stand'), at(3, 'stand'));
    await t.tap(find.descendant(of: find.byType(MarkBar), matching: find.bySemanticsLabel('Blue')));
    await settle(t);
    expect(ark.records.of('mark').length, 1);
    expect([for (final m in ark.study.marks) m.verse], [1, 2, 3]);
    expect(ark.study.marks.last.end, 2);

    await drag(at(2, 'stand'), at(2, 'verse'));
    expect(find.byType(MarkBar), findsOneWidget);
    await t.tapAt(at(5, 'stand'));
    await settle(t);
    expect(find.byType(MarkBar), findsNothing);
    expect(ark.records.of('mark').length, 1);
  });

  testWidgets('an article is read here, and a note goes on its paragraph', (t) async {
    final ark = await open(t, phone, samples: false);
    await to(t, 'Library');
    await t.enterText(find.byType(TextField).hitTestable(), 'enjoy life forever!');
    await settle(t);
    await press(t, find.textContaining('An Interactive Bible Course'));
    await press(t, find.text('A Made-up Article'));
    await settle(t, until: () => find.bySemanticsLabel('Paragraph 1, write a note').evaluate().isNotEmpty);
    await t.tap(find.bySemanticsLabel('Paragraph 1, write a note'));
    await settle(t);
    await write(t, 'On the paragraph');
    final n = ark.study.notes.single;
    expect((n.at!.key, n.paragraph), ('lff|0|0|||101||0', 7));
    expect(ark.study.titles[n.at!.key], 'A Made-up Article');
    expect(ark.reading.first.title, 'A Made-up Article');
  });

  testWidgets('a page saves itself, formatted, when Ark goes to the background', (t) async {
    final ark = await open(t, phone, samples: false);
    await press(t, find.text('New study'));
    final c = t.widget<QuillEditor>(find.byType(QuillEditor)).controller;
    c.replaceText(0, 0, 'See Rom. 12:2', const TextSelection(baseOffset: 0, extentOffset: 3));
    await t.pump();
    await t.tap(find.byTooltip('Bold'));
    await t.pump(const Duration(milliseconds: 350));
    expect(find.text('Romans 12:2'), findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await settle(t, until: () => ark.study.pages.isNotEmpty);
    expect(ark.mentions(45, 12).keys, [2]);
    expect(ark.study.pages.single.text, 'See Rom. 12:2');
    expect(ark.study.pages.single.rich.lines.first.pieces.first.style, {'bold': true});
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
  });

  testWidgets('nothing typed, nothing saved', (t) async {
    final ark = await open(t, phone, samples: false);
    await press(t, find.text('New study'));
    await t.binding.handlePopRoute();
    await settle(t);
    expect(ark.study.pages, isEmpty);
    expect(find.byType(PageEditor), findsNothing);
  });

  testWidgets('a place is typed any way it is written', (t) async {
    final ark = await open(t, phone, samples: false, bible: true);
    for (final q in ['Gen 1:1', 'ge 1:1', 'Gen. 1:1-5', 'genesis 1:1, 2']) {
      expect(placesFor(ark, q).first.$1, 'Genesis 1:1', reason: q);
    }
    expect(placesFor(ark, '1 cor 13').first.$1, '1 Corinthians 13');
    expect(placesFor(ark, '').single.$1, 'On its own');
  });

  test('verses named in a text', () {
    expect(versesIn('Ro 12:2, Psalm 83:18; 1 John 4:8 and John 3:16. Not Romans 99:1.').map((v) => '${v.book} ${v.chapter}:${v.verse}'), ['45 12:2', '19 83:18', '62 4:8', '43 3:16']);
  });

  test('the version shown is the version built', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('version: $appVersion+'));
  });

  test('pictures a second, by the usual gap and not by one that was late', () {
    expect(perSecond([for (var i = 0; i < 100; i++) i * 8333]), 120);
    expect(perSecond([0, 16667, 33333, 90000, 106667]), 60);
    expect(perSecond([]), 0);
  });
}
