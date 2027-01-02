import 'package:ark/ark.dart';
import 'package:ark/home.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/motion.dart' show Tick;
import 'package:ark/prepare.dart';
import 'package:ark/reader/article.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface;
import 'made_up_pubs.dart';
import 'try_ark.dart';

void main() {
  test('the parts of a meeting: what has a number, and each question', () {
    final mid = Part.of(Article.read(500, workbookPage), workbook: true), end = Part.of(Article.read(501, studyPage), workbook: false);
    expect([for (final p in mid) (p.title, p.section, p.minutes, p.pid)], [('1. “The Farmer Waits”', 'FIRST HEADING', 10, 5), ('2. Made-up Gems', 'FIRST HEADING', 10, 10), ('3. A Short Talk', 'SECOND HEADING', 5, 19)]);
    expect(mid[1].boxes, ['tt20']);
    expect([for (final p in end) (p.title, p.section, p.pid, p.boxes.join(' '))], [('1. What does a farmer do?', '', 7, 'tt46'), ('2-3. What do we do?', 'WHILE WE WAIT', 11, 'tt50'), ('WHAT WOULD YOU ANSWER?', '', 30, 'tt27')]);
    expect(end[1].pids, {11, 12});
  });

  for (final size in [phone, surface]) {
    testWidgets('a meeting is prepared, comes first on its day, and is read out in large letters (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, shelf: MeetingShelf.new), now = DateTime.now();
      expect(find.byKey(const ValueKey('meeting today')), findsNothing);
      await t.runAsync(() async {
        await ark.saveNote('pa', title: 'On waiting', text: 'He trusts the rain.', put: const Put(Place(symbol: 'mwb', issue: 20270100, document: 500), block: [1, 7]));
        await ark.saveAnswer(const Place(symbol: 'mwb', issue: 20270100, document: 500), 'tt20', 'The early rain');
      });
      await settle(t);
      await t.ensureVisible(find.text('Prepare'));
      await settle(t);
      await t.tap(find.text('Prepare'));
      await settle(t, until: () => find.byType(Tick).evaluate().isNotEmpty);
      if (find.text('1. “The Farmer Waits”').evaluate().isEmpty) {
        await t.tap(find.text('Midweek'));
        await settle(t, until: () => find.text('1. “The Farmer Waits”').evaluate().isNotEmpty);
      }
      // The first is open, with its note and the text.
      expect(find.text('On waiting', findRichText: true, skipOffstage: false), findsWidgets);
      await t.tap(find.byType(Tick).first);
      await settle(t);
      expect(Prep(ark).said(500), '1 of 3 prepared');
      // And on to the next, with what was typed in its box.
      expect(find.text('The early rain', skipOffstage: false), findsWidgets);
      await t.tap(find.byTooltip('Large, for at the meeting'));
      await settle(t);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('At the meeting'), findsOneWidget);
      expect(find.textContaining('The early rain', findRichText: true, skipOffstage: false), findsWidgets);
      await t.binding.handlePopRoute();
      await settle(t);
      await t.runAsync(() => Prep(ark).setDay(true, now.weekday));
      await settle(t);
      await t.drag(find.byType(Dashboard), const Offset(0, 3000));
      await settle(t);
      expect(find.byKey(const ValueKey('meeting today')), findsOneWidget);
      expect(find.byType(Dashboard), findsOneWidget);
    });
  }

  testWidgets('a study with twenty answers: each is one tap away, and turned over the same one stays', (t) async {
    final ark = await open(t, phone, shelf: LongStudy.new, native: TestNative()..phone = true);
    await t.runAsync(() async {
      for (var n = 1; n <= 20; n++) {
        if (n != 7) await ark.saveAnswer(const Place(symbol: 'w', issue: 20270100, document: 501), 'q$n', 'Answer $n: ${'made-up words to say ' * 4}');
      }
    });
    openPrepare(t.element(find.byType(Dashboard)), ark, DateTime(2027, 1, 4), workbook: false, reading: true).ignore();
    await settle(t, until: () => find.textContaining('Answer 1:', findRichText: true).evaluate().isNotEmpty);
    expect(ark.podium.letters, ark.letters * 1.3, reason: 'a verse opened here is as large');
    double y(String s) => t.getTopLeft(find.textContaining(s, findRichText: true, skipOffstage: false).first).dy;
    Finder number(String n) => find.descendant(of: find.byKey(const ValueKey('parts')), matching: find.text(n));
    await t.tap(number('6'));
    await settle(t);
    expect(y('Answer 6:'), inInclusiveRange(80, 260));
    await t.ensureVisible(number('15'));
    await settle(t);
    await t.tap(number('15'));
    await settle(t);
    expect(y('Answer 15:'), inInclusiveRange(80, 260));
    for (final s in const [Size(844, 390), phone, Size(1280, 800), phone]) {
      t.view.physicalSize = s;
      await settle(t);
      expect(y('question 15'), inInclusiveRange(20, 220), reason: '$s');
    }
    // Nothing was written at the seventh: a tap brings its paragraph.
    await t.ensureVisible(number('7'));
    await settle(t);
    await t.tap(number('7'));
    await settle(t);
    expect(find.textContaining('Paragraph 7 says', findRichText: true, skipOffstage: false), findsNothing);
    await t.tap(find.text('7. What is made-up question 7?'));
    await settle(t);
    expect(y('Paragraph 7 says'), inInclusiveRange(80, 500));
    await t.tap(find.byTooltip('Back to preparing'));
    await settle(t);
    expect(ark.podium.letters, isNull);
  });
}
