import 'package:ark/ark.dart';
import 'package:ark/home.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/motion.dart' show Tick;
import 'package:ark/prepare.dart';
import 'package:ark/reader/article.dart';
import 'package:ark/reader/shelf.dart';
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

  testWidgets('at the meeting nothing he wrote is missing: on a question, on all of it, and without the article', (t) async {
    final ark = await open(t, phone, shelf: _Gone.new, native: TestNative()..phone = true), shelf = ark.shelf as _Gone;
    const at = Place(symbol: 'w', issue: 20270100, document: 501);
    await t.runAsync(() async {
      await ark.saveAnswer(at, 'q1', 'My first answer');
      await ark.saveNote('n1', title: 'On the question', text: 'Asked well', put: const Put(at, block: [1, 901]));
      await ark.saveNote('n2', title: 'On all of it', text: 'The whole point', put: const Put(at));
    });
    Future<void> there() async {
      openPrepare(t.element(find.byType(Dashboard)), ark, DateTime(2027, 1, 4), workbook: false, reading: true).ignore();
      await settle(t, until: () => find.textContaining('My first answer', findRichText: true).evaluate().isNotEmpty);
      for (final s in const ['My first answer', 'Asked well', 'The whole point']) {
        expect(find.textContaining(s, findRichText: true, skipOffstage: false), findsWidgets, reason: s);
      }
    }

    await there();
    expect(t.getTopLeft(find.text('Weekend')).dy - t.getBottomLeft(find.byType(AppBar).hitTestable()).dy, lessThan(40), reason: 'a short page begins at the top');
    Navigator.of(t.element(find.byType(PreparePage))).pop();
    await settle(t);
    shelf.gone = true;
    await there();
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('on its day the article is fetched while there is a connection', (t) async {
    final ark = await open(t, phone, shelf: _Gone.new, native: TestNative()..phone = true), shelf = ark.shelf as _Gone;
    await t.runAsync(() => Prep(ark).setDay(false, DateTime.now().weekday));
    await settle(t, until: () => shelf.asked > 0);
    expect(shelf.asked, 1);
  });
}

/// A study article with a number on its questions, that can be out of reach.
class _Gone extends LongStudy {
  _Gone(super.folder);
  bool gone = false;
  int asked = 0;
  @override
  Future<Article> article(Volume v, int id) async {
    asked++;
    if (gone) throw const ShelfError('There\'s no connection.');
    return Article.read(id, '<html><body><h1 data-pid="3">How to Wait</h1><p class="qu" data-pid="901">1. What is asked?</p><div class="gen-field"><textarea id="q1"></textarea></div><p data-pid="4">Made-up words.</p></body></html>');
  }
}
