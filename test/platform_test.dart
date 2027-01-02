import 'package:ark/ark.dart';
import 'package:ark/points.dart';
import 'package:ark/rich.dart';
import 'package:ark/talk.dart';
import 'package:ark/verse_box.dart';
import 'package:ark/writing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

/// On the platform: whatever happens to the device, the next words are where
/// they were. Made-up talks only.
Rich talk([bool Function(int)? keeps]) => Rich.ops([
      {'insert': 'Welcome, made-up friends.\n'},
      for (var n = 1; n <= 8; n++)
        if (keeps == null || keeps(n)) ...[
          {'insert': 'Point $n (4 min)'}, {'insert': '\n', 'attributes': {'header': 2}},
          for (var k = 1; k <= 6; k++) {'insert': 'N${n}K$k, where ${'some made-up words go on ' * (4 + k)}and end. ${k == 2 ? 'See Romans 12:2.' : ''}\n'},
        ],
    ]);

void main() {
  Future<Ark> start(WidgetTester t, Size size, {Rich? rich}) async {
    final ark = await open(t, size, samples: false, bible: true, native: TestNative()..phone = true), r = rich ?? talk();
    await t.runAsync(() => ark.savePage('talk', title: 'A made-up talk', text: r.text, rich: r.kept));
    return ark;
  }

  Future<void> give(WidgetTester t, Ark ark) async {
    final nav = t.state<NavigatorState>(find.byType(Navigator).last);
    if (find.byType(PageEditor).evaluate().isEmpty) {
      nav.push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('talk')))).ignore();
      await settle(t);
    }
    await t.tap(find.byTooltip('More to do').hitTestable());
    await settle(t);
    await t.tap(find.text('Give the talk'));
    await settle(t, until: () => find.byType(TalkPage).evaluate().isNotEmpty);
  }

  ScrollController page(WidgetTester t) => t.widget<SingleChildScrollView>(find.descendant(of: find.byType(TalkPage), matching: find.byType(SingleChildScrollView)).first).controller!;

  /// The first paragraph that's in sight, a line below the top.
  String top(WidgetTester t) {
    final all = t.renderObjectList<RenderParagraph>(find.descendant(of: find.byType(TalkPage), matching: find.byType(RichText))).where((p) => RegExp(r'^N\dK\d').hasMatch(p.text.toPlainText()));
    return all.firstWhere((p) => p.localToGlobal(Offset(0, p.size.height)).dy > 62).text.toPlainText().substring(0, 4);
  }

  Future<void> to(WidgetTester t, String words) async {
    final p = t.renderObjectList<RenderParagraph>(find.descendant(of: find.byType(TalkPage), matching: find.byType(RichText))).firstWhere((p) => p.text.toPlainText().startsWith(words));
    page(t).jumpTo(page(t).offset + p.localToGlobal(Offset.zero).dy - 50);
    await t.pump();
    expect(top(t), words);
  }

  Future<void> leave(WidgetTester t) async {
    await t.tap(find.byTooltip('Leave'));
    await settle(t);
    if (find.text('Leave').evaluate().isNotEmpty) await t.tap(find.text('Leave'));
    await settle(t, until: () => find.byType(TalkPage).evaluate().isEmpty);
  }

  testWidgets('turned over and back, or a window dragged, the same words stay in front', (t) async {
    final ark = await start(t, const Size(800, 1280));
    await give(t, ark);
    await to(t, 'N5K4');
    for (final s in const [Size(1280, 800), Size(800, 1280), Size(500, 900), Size(640, 900), Size(900, 900), Size(1280, 800)]) {
      t.view.physicalSize = s;
      await settle(t);
      expect(top(t), 'N5K4', reason: '$s');
    }
  });

  testWidgets('going on after a pause finds the words, also with other letters and after a point was cut', (t) async {
    final ark = await start(t, const Size(390, 844));
    await give(t, ark);
    await t.tap(find.byTooltip('Start the clock'));
    await to(t, 'N5K4');
    await leave(t);
    final had = ark.choice('talk now talk', '');
    // As if ten minutes had gone by, then other letters, and point 2 cut.
    await t.runAsync(() async {
      await ark.choose('talk now talk', had.replaceFirst(RegExp(r'"gone":\d+'), '"gone":600').replaceFirst(RegExp(r'"spent":\[[^\]]*\]'), '"spent":[5,120,130,140,150,55,0,0,0]'));
      await ark.choose('talk letters', 34);
      final r = talk((n) => n != 2);
      await ark.savePage('talk', text: r.text, rich: r.kept);
    });
    await settle(t);
    await give(t, ark);
    expect(find.text('You stopped at 10:00.'), findsOneWidget);
    await t.tap(find.text('Go on'));
    await settle(t);
    expect(top(t), 'N5K4');
    expect(find.textContaining('3:05 here'), findsOneWidget, reason: 'the fifth point keeps its own 55 seconds');
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
    expect(find.textContaining('Stopped'), findsOneWidget);
  });

  testWidgets('a verse in the middle: as large and as dark as the talk, the page waits, and the remote goes on', (t) async {
    final ark = await start(t, const Size(390, 844));
    await t.runAsync(() async {
      await ark.choose('talk light', 2);
      await ark.choose('talk letters', 30);
      await ark.choose('talk rolls', 10);
    });
    await give(t, ark);
    await t.tap(find.byTooltip('Start the clock'));
    await to(t, 'N1K2');
    final words = find.descendant(of: find.byType(TalkPage), matching: find.textContaining('See Romans 12:2', findRichText: true)).first;
    final box = t.renderObject<RenderParagraph>(find.descendant(of: words, matching: find.byType(RichText), matchRoot: true).first), at = box.text.toPlainText().indexOf('Romans');
    page(t).jumpTo(page(t).offset + box.localToGlobal(box.getOffsetForCaret(TextPosition(offset: at), Rect.zero)).dy - 300);
    await t.pump();
    await t.tapAt(box.localToGlobal(box.getOffsetForCaret(TextPosition(offset: at + 2), Rect.zero) + const Offset(0, 14)));
    // It moves by itself: nothing ever settles.
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(Theme.of(t.element(find.descendant(of: find.byType(VerseBox), matching: find.byType(Material)).first)).brightness, Brightness.dark);
    expect(ark.boxLetters, 27);
    final off = page(t).offset;
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(page(t).offset, off, reason: 'the page waits under the verse');
    // The box was tapped, so the keys are with it.
    await t.tapAt(t.getCenter(find.byType(VerseBox)));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(VerseBox), findsNothing);
    final here = page(t).offset;
    await t.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 500));
    expect(page(t).offset, greaterThan(here + 200));
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
    await t.tap(find.byTooltip('Leave'));
    await settle(t, until: () => find.byType(TalkPage).evaluate().isEmpty);
    expect(ark.podium.letters, isNull);
  });

  testWidgets('once more begins at the start; two points of one name have a time each', (t) async {
    final r = Rich.ops([
      for (final (n, name) in const [(1, 'Illustration'), (2, 'Illustration')]) ...[
        {'insert': name}, {'insert': '\n', 'attributes': {'header': 2}}, {'insert': 'N${n}K1 ${'Made-up words go on. ' * 120}\n'},
      ],
    ]);
    final ark = await start(t, const Size(390, 844), rich: r);
    await t.runAsync(() => ark.choose('talk points talk', '{"Illustration":120}'));
    await give(t, ark);
    await t.tap(find.byTooltip('Letters, time and recording'));
    await settle(t);
    await t.scrollUntilVisible(find.text('Time for each point'), 80, scrollable: find.byType(Scrollable).last);
    await t.tap(find.text('Time for each point'));
    await settle(t);
    expect(find.text('2:00'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    await t.tapAt(const Offset(190, 20));
    await settle(t);
    await t.tapAt(const Offset(190, 20));
    await settle(t);
    await t.tap(find.byTooltip('Start the clock'));
    await t.pump();
    page(t).jumpTo(page(t).position.maxScrollExtent);
    await t.pump();
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
    await t.tap(find.byTooltip('Finish'));
    await settle(t);
    await t.tap(find.text('Once more'));
    await settle(t);
    expect(page(t).offset, 0);
  });

  test('a point goes with what stands under it, and the start stays first', () {
    Rich r(List<(int, String)> all) => Rich.ops([for (final (h, t) in all) ...[{'insert': t}, {'insert': '\n', if (h > 0) 'attributes': {'header': h}}]]);
    final all = pointsOf(r(const [(0, 'Welcome'), (1, 'A (2 min)'), (0, 'a'), (2, 'A1'), (0, 'a1'), (1, 'B'), (0, 'b'), (1, 'C'), (0, 'c')]));
    List<String>? names(int from, int to) => movedPoint(all, from, to)?.map((p) => p.name).toList();
    expect(names(1, 4), ['', 'B', 'A', 'A1', 'C']);
    expect(names(1, 5), ['', 'B', 'C', 'A', 'A1']);
    expect(names(4, 1), ['', 'C', 'A', 'A1', 'B']);
    expect([names(1, 2), names(1, 3), names(1, 0), names(0, 3)], [null, null, null, null]);
    expect(joined(movedPoint(all, 1, 4)!).text, 'Welcome\nB\nb\nA (2 min)\na\nA1\na1\nC\nc');
  });

  testWidgets('ten minutes before: a point is cut and another moved, without selecting a word', (t) async {
    final ark = await start(t, const Size(390, 844));
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('talk')))).ignore();
    await settle(t);
    Future<void> points() async {
      await t.tap(find.byTooltip('More to do').hitTestable());
      await settle(t);
      await t.tap(find.text('Its points'));
      await settle(t);
    }

    await points();
    expect(find.text('Together 32:00'), findsOneWidget);
    await t.tap(find.byTooltip('Take out Point 3'));
    await settle(t);
    expect(find.text('Together 28:00'), findsOneWidget);
    await t.tap(find.byTooltip('Take out Point 4'));
    await settle(t);
    await t.tap(find.text('Undo'));
    await settle(t);
    final from = t.getCenter(find.byIcon(Icons.drag_indicator_rounded).at(1)), g = await t.startGesture(from);
    await t.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(0, 10));
      await t.pump(const Duration(milliseconds: 50));
    }
    await g.up();
    await settle(t);
    await t.tap(find.text('Point 7'));
    await settle(t);
    expect(t.getTopLeft(find.textContaining('Point 7', findRichText: true).first).dy, inInclusiveRange(60, 400));
    await settle(t, until: () => ark.study.page('talk')!.text.contains('Point 4'));
    final p = ark.study.page('talk')!;
    expect([for (final x in pointsOf(p.rich)) x.name], ['', 'Point 1', 'Point 4', 'Point 2', 'Point 5', 'Point 6', 'Point 7', 'Point 8']);
    expect(p.rich.kept, joined(pointsOf(p.rich)).kept);
    expect(pointsOf(p.rich)[3].rich.lines.length, 7, reason: 'with all that stands under it');
  });

  testWidgets('what the talk refers to and isn\'t on the device is said before it begins', (t) async {
    final ark = await start(t, const Size(390, 844), rich: Rich.plain('A talk\nSee w19.07 p. 5 and Romans 12:2.'));
    await give(t, ark);
    await settle(t, until: () => find.textContaining('Not on this device').evaluate().isNotEmpty);
    expect(find.textContaining('with a connection: w19.07 p. 5'), findsOneWidget);
    await t.tap(find.byTooltip('Start the clock'));
    await settle(t);
    expect(find.textContaining('Not on this device'), findsNothing);
    await leave(t);
  });
}
