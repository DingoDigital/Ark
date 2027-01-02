import 'package:ark/mark_bar.dart';
import 'package:ark/go.dart';
import 'package:ark/reader/quote.dart';
import 'package:ark/reading.dart';
import 'package:ark/scripture.dart';
import 'package:ark/verse_box.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface;
import 'try_ark.dart';

/// Words can be marked and noted in the floating boxes, as on the page itself.
void main() {
  final bar = find.byType(MarkBar);
  Finder inBar(String colour) => find.descendant(of: bar, matching: find.bySemanticsLabel(colour));

  /// Drags over these letters of the text in [box] that has [part].
  Future<Rect> over(WidgetTester t, Finder box, String part, [String after = '']) async {
    final p = t.renderObjectList<RenderParagraph>(find.descendant(of: box, matching: find.byType(RichText))).firstWhere((p) => p.text.toPlainText().contains(part));
    final at = p.text.toPlainText().indexOf(after + part) + after.length, r = p.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + part.length)).first.toRect();
    return p.localToGlobal(r.topLeft) & r.size;
  }

  Future<void> choose(WidgetTester t, Rect r) async {
    final g = await t.startGesture(r.centerLeft + const Offset(2, 0), kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 20));
    await g.moveTo(r.centerRight - const Offset(2, 0));
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
  }

  testWidgets('part a, b or c of a verse opens in its box, and its words can be marked', (t) async {
    for (final size in [surface, phone]) {
      final ark = await open(t, size, samples: false, bible: true), verses = ark.boxBible!.chapter(1, 1), box = find.byType(VerseBox);
      var parts = 0;
      for (final name in [for (final v in verses.keys.where((v) => v > 0).take(8)) for (final l in ['a', 'b', 'c']) 'Gen 1:$v$l', 'Gen 1:2b-4a']) {
        final c = citesIn(name).single;
        if (verses.keys.every((v) => c.part(v, verses[v]!) == null)) continue;
        parts++;
        Go.of(t.element(find.byType(Scaffold).last)).open(c);
        await settle(t);
        expect(t.takeException(), isNull, reason: name);
        expect(find.descendant(of: box, matching: find.byType(ErrorWidget)), findsNothing, reason: name);
        expect(find.descendant(of: box, matching: find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains(verses[c.first]!))), findsWidgets, reason: name);
      }
      expect(parts, greaterThan(2));

      // Behind a verse of which only a part is meant, letters are still counted right.
      final c = [for (final v in verses.keys.where((v) => v > 0)) citesIn('Gen 1:${v}b').single].firstWhere((c) => c.part(c.first, verses[c.first]!) != null), text = verses[c.first]!;
      Go.of(t.element(find.byType(Scaffold).last)).open(c);
      await settle(t);
      final (from, to) = c.part(c.first, text)!;
      final word = RegExp(r'\w{4,}').firstMatch(text.substring(from, to))!;
      final a = from + word.start, r = await over(t, box, word[0]!, '${c.first}\u00a0${text.substring(0, a)}');
      await choose(t, r);
      await t.tap(inBar('Green'));
      await settle(t);
      final m = ark.study.marks.single;
      expect((m.verse, text.substring(ark.counting.count.span(text, m.start, m.end)!.$1).startsWith(word[0]!)), (c.first, true));
    }
  });

  testWidgets('words in a verse box take a colour, change it, lose it and get a note', (t) async {
    for (final size in [surface, phone]) {
      final ark = await open(t, size, samples: false, bible: true);
      Go.of(t.element(find.byType(Scaffold).last)).open(citesIn('Gen 1:5').single);
      await settle(t);
      final box = find.byType(VerseBox), text = ark.boxBible!.chapter(1, 1)[5]!, word = RegExp(r'\w{4,}').firstMatch(text)![0]!;
      final place = t.getRect(box), r = await over(t, box, word, '5\u00a0${text.substring(0, text.indexOf(word))}');
      await choose(t, r);
      expect(bar, findsOneWidget);
      expect(t.getRect(find.descendant(of: bar, matching: find.byType(Material)).first).bottom <= r.top || t.getRect(find.descendant(of: bar, matching: find.byType(Material)).first).top >= r.bottom, isTrue, reason: 'beside the words');
      await t.tap(inBar('Green'));
      await settle(t);
      final m = ark.study.marks.single;
      expect((m.book, m.chapter, m.verse, m.colour), (1, 1, 5, 2));
      expect(ark.counting.count.span(text, m.start, m.end), ark.counting.count.touched(text, text.indexOf(word), text.indexOf(word) + 1).let((w) => (w!.from, w.to)));
      expect(bar, findsNothing);
      expect(t.getRect(box), place, reason: 'nothing moves');

      // Tapped, it's the one: another colour, and the bar goes along with the box.
      await t.tapAt(r.center);
      await settle(t);
      expect(bar, findsOneWidget);
      final was = t.getRect(find.descendant(of: bar, matching: find.byType(Material)).first), g = await t.startGesture(place.topLeft + const Offset(60, 22), kind: PointerDeviceKind.mouse);
      await t.pump();
      for (var i = 0; i < 4; i++) {
        await g.moveBy(const Offset(0, 10));
        await t.pump();
      }
      final moved = t.getRect(box).top - place.top;
      expect(moved, greaterThan(30));
      expect(t.getRect(find.descendant(of: bar, matching: find.byType(Material)).first).top - was.top, closeTo(moved, 1));
      await g.moveBy(const Offset(0, -40));
      await g.up();
      await settle(t);
      await t.tap(inBar('Pink'));
      await settle(t);
      expect(ark.study.marks.single.colour, 4);

      // A note on it.
      await t.tapAt(r.center);
      await settle(t);
      expect(find.descendant(of: bar, matching: find.byIcon(Icons.add_rounded)), findsOneWidget);
      await t.tap(find.descendant(of: bar, matching: find.text('Note')));
      await settle(t);
      await t.enterText(find.byType(TextField).first, 'Made-up note');
      await settle(t);
      await t.tapAt(const Offset(4, 4));
      await settle(t, until: () => ark.study.notes.isNotEmpty);
      final n = ark.study.notes.single;
      expect((n.title, n.mark, n.verse), ('Made-up note', ark.study.marks.single.id, 5));
      expect(box, findsOneWidget);

      await t.tapAt(r.center);
      await settle(t);
      // It has one now: a pencil, and it opens that one.
      expect(find.descendant(of: bar, matching: find.byIcon(Icons.add_rounded)), findsNothing);
      expect(find.descendant(of: bar, matching: find.byIcon(Icons.edit_outlined)), findsOneWidget);
      await t.tap(find.descendant(of: bar, matching: find.byTooltip('Take the highlight off')));
      await settle(t);
      expect(ark.study.marks, isEmpty);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('words in a publication box take a colour on their paragraph', (t) async {
    final ark = await open(t, surface, samples: false, bible: true);
    Go.of(t.element(find.byType(Scaffold).last)).open(pubsIn('w26.01 2 ¶1').single);
    final box = find.byType(PubBox);
    await settle(t, until: () => find.descendant(of: box, matching: find.byType(MarkedText)).evaluate().isNotEmpty);
    final r = await over(t, box, 'words');
    await choose(t, r);
    await t.tap(inBar('Blue'));
    await settle(t);
    final marks = ark.study.inDocuments.values.expand((m) => m).toList();
    expect(marks.single.colour, 3);
    final w = t.widgetList<MarkedText>(find.descendant(of: box, matching: find.byType(MarkedText))).firstWhere((w) => w.marks.isNotEmpty);
    expect(w.block.pid, marks.single.verse);
    // Chosen words are let go of with a tap outside the box.
    await choose(t, await over(t, box, 'words'));
    expect(bar, findsOneWidget);
    await t.tapAt(t.getRect(box).bottomRight + const Offset(20, 20));
    await settle(t);
    expect(bar, findsNothing);
    // A right click has the same choices as on the page.
    await t.tapAt(r.center, kind: PointerDeviceKind.mouse, buttons: kSecondaryButton);
    await settle(t);
    expect(find.text('Take the highlight off'), findsOneWidget);
    expect(find.text('Write a note'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('one verse is bookmarked from what a tap or a right click brings up', (t) async {
    for (final size in [surface, phone]) {
      final ark = await open(t, size, samples: false, bible: true);
      Go.of(t.element(find.byType(Scaffold).last)).verse(1, 1);
      await settle(t);
      Offset verse(int v) {
        final s = find.byType(MarkedText).evaluate().map((e) => (e as StatefulElement).state as MarkedTextState).firstWhere((s) => s.widget.block.pid == v);
        return s.place(0, 4)!.center;
      }

      await t.tapAt(verse(2));
      await settle(t);
      await t.tap(find.byTooltip('Bookmark this').hitTestable());
      await settle(t);
      final b = ark.study.bookmarks.single;
      expect((b.at.book, b.at.chapter, b.block.toString(), b.title), (1, 1, '[2, 2]', 'Genesis 1:2'));
      if (size == surface) {
        await t.tapAt(verse(3), kind: PointerDeviceKind.mouse, buttons: kSecondaryButton);
        await settle(t);
        await t.tap(find.text('Bookmark this verse'));
        await settle(t);
        expect(ark.study.bookmarks.length, 2);
      }
      await t.tapAt(verse(2));
      await settle(t);
      await t.tap(find.byTooltip('Take the bookmark off').hitTestable());
      await settle(t);
      expect(ark.study.bookmarks.where((b) => b.title == 'Genesis 1:2'), isEmpty);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('the shape of the chosen tab stands right behind its sign', (t) async {
    await open(t, surface, samples: false);
    for (final tab in ['Home', 'Bible', 'Settings']) {
      await t.tap(find.byKey(ValueKey('tab $tab')));
      await settle(t);
      final pill = t.getRect(find.byKey(const ValueKey('tab pill'))), sign = t.getRect(find.descendant(of: find.byKey(ValueKey('tab $tab')), matching: find.byType(AnimatedScale)).first);
      expect((pill.center - sign.center).distance, lessThan(1.5), reason: '$tab: $pill $sign');
    }
  });
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);

}
