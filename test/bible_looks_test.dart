import 'package:ark/bible_looks.dart';
import 'package:ark/book_map.dart';
import 'package:ark/chapter.dart';
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

void main() {
  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    testWidgets('book, chapters, text: page by page or over the whole screen (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, bible: true);
      await t.tap(find.text('Bible').first);
      await settle(t);
      final book = find.descendant(of: find.byType(BookMap), matching: find.text('Mt'));
      expect(find.byType(ColourStrip), ark.study.marks.isEmpty || size.width < 800 ? findsNothing : findsWidgets);
      // The way it always was.
      final list = find.descendant(of: find.byType(BookMap), matching: find.byType(Scrollable)).first;
      await t.scrollUntilVisible(book, 200, scrollable: list);
      await settle(t);
      await t.tap(book);
      await settle(t);
      expect((find.byType(ChapterPage).evaluate().length, find.byType(ChaptersPage).evaluate().length), (1, 0));
      if (size.width < 800) {
        await t.tap(find.byType(BackButton));
        await settle(t);
      }
      await t.tap(find.byTooltip('How it looks').hitTestable());
      await settle(t);
      await t.tap(find.text('Full screen'));
      await settle(t);
      await t.tap(find.text('Books by their full names'));
      await settle(t);
      await t.tapAt(const Offset(195, 12));
      await settle(t);
      // Nothing beside the books, and their whole names.
      expect(find.byType(ChapterPage), findsNothing);
      final full = find.descendant(of: find.byType(BookMap), matching: find.text('Matthew'));
      await t.scrollUntilVisible(full, 200, scrollable: list);
      await settle(t);
      await t.tap(full);
      await settle(t);
      expect(find.byType(ChaptersPage), findsOneWidget);
      expect(find.text('28').hitTestable(), findsOneWidget);
      await t.tap(find.text('5').hitTestable());
      await settle(t);
      expect(find.byType(ChapterPage), findsOneWidget);
      expect(find.text('Matthew 5'), findsWidgets);
      expect(t.getSize(find.byType(ChapterPage)).width, size.width, reason: 'the whole screen');
      await t.tap(find.byType(BackButton).hitTestable());
      await settle(t);
      expect(find.byType(ChaptersPage).hitTestable(), findsOneWidget);
      await t.tap(find.byType(BackButton).hitTestable());
      await settle(t);
      expect(find.byType(BookMap).hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('the colours on books and on chapters can each be turned off', (t) async {
    final ark = await open(t, const Size(390, 844), bible: true);
    final m = ark.study.marks.first, all = ark.study.chapterColours(m.book, m.chapter);
    expect(all.values.fold(0, (a, b) => a + b), ark.study.marks.where((x) => x.book == m.book && x.chapter == m.chapter).length);
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => ChaptersPage(ark: ark, book: m.book))).ignore();
    await settle(t);
    expect(find.byType(ColourStrip), findsWidgets);
    await t.runAsync(() => ark.choose('chapter colours', false));
    await settle(t);
    expect(find.byType(ColourStrip), findsNothing);
  });
}
