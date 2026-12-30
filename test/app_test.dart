import 'dart:io';

import 'package:ark/ark.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/mark_bar.dart';
import 'package:ark/parts.dart';
import 'package:ark/reading.dart';
import 'package:ark/rich.dart';
import 'package:ark/settings.dart' show appVersion;
import 'package:ark/study.dart';
import 'package:ark/verse_box.dart';
import 'package:ark/writing.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';

import 'jw/made_up.dart';
import 'try_ark.dart';

const phone = Size(390, 844), surface = Size(1280, 800);

Finder tab(String name) => find.byKey(ValueKey('tab $name')).evaluate().isNotEmpty ? find.byKey(ValueKey('tab $name')) : find.byType(NavigationDestination).at(['Home', 'Bible', 'Library', 'Notes', 'Settings'].indexOf(name));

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
        Future<void> to(String name) async {
          await t.tap(tab(name));
          await settle(t);
          good(name);
        }

        await to('Bible');
        await press(t, find.text('Ro'));
        good('chapter');
        await to('Library');
        await to('Notes');
        await press(t, find.byTooltip('New note'));
        good('new note');
        await t.binding.handlePopRoute();
        await settle(t);
        await to('Settings');
        for (final group in ['Look', 'Reading', 'Editor', 'Devices', 'Publications', 'Security', 'Bin', 'About', 'JW Library']) {
          final list = find.byType(ListView).hitTestable().first;
          await t.drag(list, const Offset(0, 3000), warnIfMissed: false);
          await settle(t);
          for (var i = 0; i < 40 && find.widgetWithText(Line, group).hitTestable().evaluate().isEmpty; i++) {
            await t.drag(list, const Offset(0, -80), warnIfMissed: false);
            await t.pumpAndSettle();
          }
          await t.tap(find.widgetWithText(Line, group).hitTestable().first);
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
    await t.tap(tab('Bible'));
    await settle(t);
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
    await press(t, find.text('Search notes, pages and the Bible'));
    await t.enterText(find.byType(TextField).hitTestable(), 'lamp psalms');
    await settle(t);
    expect(find.text('Three parts').hitTestable(), findsNothing);
    expect(find.text('A lamp, then a light').hitTestable(), findsOneWidget);
  });

  testWidgets('Surface: books and chapter side by side', (t) async {
    await open(t, surface);
    await t.tap(tab('Bible'));
    await settle(t);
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
    expect(find.text('Bring in your JW Library notes'), findsOneWidget);
  });

  for (final size in [phone, surface]) {
    testWidgets('a verse number writes a note right there, no questions asked (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, samples: false, bible: true);
      await t.tap(tab('Bible'));
      await settle(t);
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
      await t.tap(find.byTooltip('Done'));
      await settle(t);
      expect(ark.study.notes.single.tags, ['Talks']);
      expect(find.byType(NoteForm), findsNothing);

      await press(t, find.text('Made here'));
      await write(t, 'Better words');
      expect(ark.study.notes.single.text, 'Better words');
      await t.tap(find.byTooltip('Delete note'));
      await settle(t);
      expect(ark.bin.single.record['title'], 'Made here');
      await t.tap(find.text('Undo'));
      await settle(t);
      expect(ark.study.notes.single.text, 'Better words');
    });
  }

  testWidgets('a note on the whole chapter goes to its very start', (t) async {
    final ark = await open(t, phone, samples: false, bible: true);
    await t.tap(tab('Bible'));
    await settle(t);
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
    expect(find.text('Its words were changed in JW Library.'), findsOneWidget);
    await t.tap(find.text('Swap with the version from before'));
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(ark.study.notes.single.text, 'Wait three seconds');
    expect(Rich.parse(ark.study.notes.single.before)!.text, 'Wait three long seconds');
  });

  testWidgets('a scripture in a note opens the floating box, and from there the Bible', (t) async {
    final ark = await open(t, surface, samples: false, bible: true);
    await t.runAsync(() => ark.saveNote('n', title: 'T', text: 'See Gen 1:5, 6 today', put: const Put(null)));
    await t.runAsync(() => ark.choose('bubbles', true));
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
    final native = TestNative()..shared = madeUp(made: DateTime.now());
    final ark = await open(t, phone, samples: false, native: native);
    await settle(t, until: () => find.text('Whose backup is this?').evaluate().isNotEmpty);
    await t.tap(find.textContaining('This P'));
    await settle(t, until: () => ark.study.notes.length == 4);
    expect(ark.study.publications.map((p) => p.key), contains('w|20260100'));
    expect(ark.study.bookmarks.single.title, 'Romans 12');
    await t.runAsync(() => ark.saveNote(Ark.newId(), title: 'From Ark', text: 'x', add: {'New'}, put: const Put(Place.verse(40, 5), block: [2, 3])));
    await settle(t);
    await t.tap(tab('Settings'));
    await settle(t);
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
  });

  testWidgets('a question is answered with a tap', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.runAsync(() async {
      await ark.take(await Ark.look(madeUp()), ours: true);
      await ark.take(await Ark.look(madeUp(device: 'Other', also: (db) => db.execute("update Note set Content = 'Other words' where NoteId = 1"))), ours: false);
    });
    await settle(t);
    await press(t, find.text('1 question for you'));
    await t.tap(find.text('Other words'));
    await settle(t, until: () => ark.questions.isEmpty);
    expect(find.text('All answered.'), findsOneWidget);
    expect(ark.study.notes.firstWhere((n) => n.id == 'N-1').text, 'Other words');
  });

  testWidgets('highlights sit on the words themselves', (t) async {
    final ark = await open(t, surface, bible: true);
    await t.tap(tab('Bible'));
    await settle(t);
    final marked = t.widgetList<MarkedText>(find.byType(MarkedText)).where((m) => m.marks.isNotEmpty).toList();
    expect(marked, isNotEmpty);
    expect(ark.counting.of, ark.study.marks.length);
    expect(ark.counting.placed, greaterThan(ark.counting.of * .8));
  });

  for (final size in [phone, surface]) {
    testWidgets('words are highlighted, recoloured, noted and cleared (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, samples: false, bible: true);
      await t.tap(tab('Bible'));
      await settle(t);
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
      await t.tap(find.byTooltip('Write a note on it'));
      await settle(t);
      await write(t, 'About these words');
      final n = ark.study.notes.single;
      expect((n.mark, n.colour, n.text, n.place), (m.id, 4, 'About these words', 'Romans 1:2'));
      await t.tap(find.byTooltip('Done'));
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
    await t.tap(tab('Bible'));
    await settle(t);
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
    await t.tap(tab('Library'));
    await settle(t);
    await scrollTo(t, find.text('Books and brochures'));
    await press(t, find.text('Enjoy Life Forever!'));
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
    await press(t, find.text('New page'));
    final c = t.widget<QuillEditor>(find.byType(QuillEditor)).controller;
    c.replaceText(0, 0, 'See Rom. 12:2', const TextSelection(baseOffset: 0, extentOffset: 3));
    await t.pump();
    await t.tap(find.byTooltip('Bold'));
    await t.pump();
    expect(find.text('Romans 12:2'), findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await settle(t, until: () => ark.study.pages.isNotEmpty);
    expect(ark.study.mentions(45, 12).keys, [2]);
    expect(ark.study.pages.single.text, 'See Rom. 12:2');
    expect(ark.study.pages.single.rich.lines.first.pieces.first.style, {'bold': true});
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
  });

  testWidgets('nothing typed, nothing saved', (t) async {
    final ark = await open(t, phone, samples: false);
    await press(t, find.text('New page'));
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
}
