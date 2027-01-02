import 'dart:async';
import 'dart:convert';

import 'package:ark/ark.dart';
import 'package:ark/home.dart' show Dashboard;
import 'package:ark/options.dart' show copyStudy;
import 'package:ark/parts.dart';
import 'package:ark/points.dart';
import 'package:ark/rich.dart';
import 'package:ark/talk.dart';
import 'package:ark/verse_box.dart';
import 'package:ark/writing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'inside_test.dart' show madeUpPicture;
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

  String said(WidgetTester t) => [for (final x in t.widgetList<Text>(find.descendant(of: find.byType(TalkPage), matching: find.byType(Text)))) x.data ?? ''].join('|');
  Map<String, Object?> kept(Ark ark, String name) => jsonDecode(ark.choice('$name talk', '{}')) as Map<String, Object?>;

  /// As if it had been going for [gone] seconds and the device gave up.
  Future<void> stopped(WidgetTester t, Ark ark, int gone, {String point = 'Point 3'}) => t.runAsync(() async {
        await ark.choose('talk last', 'talk');
        await ark.choose('talk now talk', jsonEncode({'gone': gone, 'left': DateTime.now().millisecondsSinceEpoch - 60000, 'spent': [0, 240, gone - 240, 0, 0, 0, 0, 0, 0], 'points': ['', for (var n = 1; n <= 8; n++) 'Point $n'], 'spot': null, 'began': 77}));
      });

  testWidgets('the device gave up in the middle: one tap on Home, and the clock and its points go on', (t) async {
    final ark = await start(t, const Size(390, 844));
    await stopped(t, ark, 600);
    await settle(t);
    expect(find.text('Your talk stopped at 10:00'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('talk waiting')));
    await settle(t, until: () => find.byTooltip('Stop the clock').evaluate().isNotEmpty);
    expect(said(t), contains(RegExp(r'\b10:\d\d')));
    await leave(t);
    // The clock goes by real seconds, also on a slow machine.
    expect(kept(ark, 'talk now')['gone'], inInclusiveRange(600, 630));
    expect(kept(ark, 'talk now')['began'], 77);
    expect(find.byKey(const ValueKey('talk waiting')), findsNothing, reason: 'he left it himself');
  });

  testWidgets('the large button goes on as well, and only From the start begins anew', (t) async {
    final ark = await start(t, const Size(390, 844));
    await stopped(t, ark, 600);
    await give(t, ark);
    await t.tap(find.byTooltip('Start the clock'));
    await settle(t);
    expect(said(t), contains(RegExp(r'\b10:\d\d')));
    await leave(t);
    await give(t, ark);
    await t.tap(find.text('From the start'));
    await settle(t);
    await t.tap(find.byTooltip('Start the clock'));
    await settle(t);
    expect(said(t), contains('0:0'));
    expect(said(t), isNot(contains(RegExp(r'\b10:\d\d'))));
    await leave(t);
  });

  testWidgets('a point he goes to is the one, also when all of them are in sight', (t) async {
    final short = Rich.ops([for (final n in ['One', 'Two', 'Three']) ...[{'insert': '$n (1 min)'}, {'insert': '\n', 'attributes': {'header': 2}}, {'insert': 'A few words.\n'}]]);
    final ark = await start(t, const Size(1280, 800), rich: short);
    await give(t, ark);
    Finder now(String n) => find.descendant(of: find.byType(Pill), matching: find.text(n));
    expect(now('One'), findsOneWidget);
    await t.tap(now('One'));
    await settle(t);
    await t.tap(find.text('Two').last);
    await settle(t);
    expect(now('Two'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.pageDown); // the page can't go further: the next point
    await settle(t);
    expect(now('Three'), findsOneWidget);
    await leave(t);
  });

  testWidgets('under a picture the page waits, and the remote closes the picture', (t) async {
    final ark = await start(t, const Size(390, 844));
    await t.runAsync(() async {
      final p = await ark.addPicture(madeUpPicture(900, 520));
      final r = Rich([...Rich.ops([{'insert': p.op}, {'insert': '\n'}]).lines, ...talk().lines]);
      await ark.savePage('talk', text: r.text, rich: r.kept);
      await ark.choose('talk rolls', 15);
    });
    await give(t, ark);
    await t.tap(find.byTooltip('Start the clock'));
    await t.pump(const Duration(milliseconds: 100));
    await t.tapAt(t.getCenter(find.descendant(of: find.byType(TalkPage), matching: find.byType(ClipRRect)).first));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 60));
    }
    expect(find.byType(InteractiveViewer), findsOneWidget);
    final at = page(t).offset;
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(page(t).offset, at);
    await t.sendKeyEvent(LogicalKeyboardKey.pageDown);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 60));
    }
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(page(t).offset, lessThan(at + 60), reason: 'the same place');
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
    await leave(t);
  });

  test('all the minutes in the title aren\'t counted once more', () {
    Rich r(List<(int, String)> all) => Rich.ops([for (final (h, t) in all) ...[{'insert': t}, {'insert': '\n', if (h > 0) 'attributes': {'header': h}}]]);
    List<(String, double?)> of(Rich r) => [for (final p in pointsOf(r)) (p.name, p.minutes)];
    expect(of(r(const [(1, 'A talk (30 min.)'), (2, 'One (10 min)'), (0, 'a'), (2, 'Two (20 min)'), (0, 'b')])), [('', null), ('One', 10.0), ('Two', 20.0)]);
    expect(of(r(const [(1, 'Start (3 min.)'), (2, 'One (10 min)'), (0, 'a'), (2, 'Two (20 min)'), (0, 'b')])), [('Start', 3.0), ('One', 10.0), ('Two', 20.0)]);
  });

  testWidgets('without a Bible on the device it says so before the talk', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false, native: TestNative()..phone = true);
    await t.runAsync(() => ark.savePage('talk', title: 'A talk', text: 'See Romans 12:2.', rich: Rich.plain('See Romans 12:2.').kept));
    await give(t, ark);
    expect(find.textContaining('no Bible on this device'), findsOneWidget);
    await leave(t);
  });

  testWidgets('a wrong tap on the flag loses nothing, and what it took can be seen again', (t) async {
    final ark = await start(t, const Size(1280, 800));
    await stopped(t, ark, 600);
    await give(t, ark);
    await t.tap(find.text('Go on'));
    await settle(t);
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
    for (final (button, gone) in const [('Go on', true), ('Done', false)]) {
      await t.tap(find.byTooltip('Finish'));
      await settle(t);
      await t.tap(find.text(button));
      await settle(t);
      if (!gone) break;
      expect(said(t), contains(RegExp(r'\b10:\d\d')));
      await t.tap(find.byTooltip('Stop the clock'));
      await settle(t);
    }
    expect(find.byType(TalkPage), findsNothing);
    expect(jsonDecode(ark.choice('talk times talk', '[]')) as List, hasLength(1), reason: 'the same talk once');
    await give(t, ark);
    await t.tap(find.byTooltip('Letters, time and recording'));
    await settle(t);
    await t.tap(find.text('The last time'));
    await settle(t);
    expect(find.textContaining(RegExp(r'^10:\d\d$')), findsWidgets);
    await t.tap(find.text('Done'));
    await settle(t);
    await t.binding.handlePopRoute();
    await settle(t);
    await leave(t);
  });

  testWidgets('recorded: the times come at once while it is put away, and a microphone that goes by itself is said', (t) async {
    final sound = TestSound(), ark = await open(t, const Size(1280, 800), samples: false, bible: true, sound: sound, native: TestNative()..phone = true), r = talk();
    await t.runAsync(() => ark.savePage('talk', title: 'A made-up talk', text: r.text, rich: r.kept));
    await give(t, ark);
    Future<void> record() async {
      await t.tap(find.byTooltip('Letters, time and recording'));
      await settle(t);
      await t.tap(find.text('Record it'));
      await settle(t);
      await t.binding.handlePopRoute();
      await settle(t);
      await t.tap(find.byTooltip('Start the clock'));
      await settle(t, until: () => find.byIcon(Icons.fiber_manual_record_rounded).evaluate().isNotEmpty);
    }

    await record();
    // As when a call takes the microphone.
    ark.tape.stop().ignore();
    await settle(t, until: () => find.textContaining('The recording stopped').evaluate().isNotEmpty);
    expect(find.byIcon(Icons.fiber_manual_record_rounded), findsNothing);
    expect(find.textContaining('The recording stopped by itself'), findsOneWidget);
    expect(find.byTooltip('Stop the clock'), findsOneWidget, reason: 'the talk goes on');
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
    await t.tap(find.byTooltip('Finish'));
    await settle(t);
    await t.tap(find.text('Once more'));
    await settle(t);
    await t.tap(find.byTooltip('Start the clock'));
    await settle(t, until: () => find.byIcon(Icons.fiber_manual_record_rounded).evaluate().isNotEmpty);
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
    // A wrong tap on the flag: what comes after it is recorded too.
    await t.tap(find.byTooltip('Finish'));
    await settle(t);
    await t.tap(find.text('Go on'));
    await settle(t, until: () => find.byIcon(Icons.fiber_manual_record_rounded).evaluate().isNotEmpty);
    expect(find.byIcon(Icons.fiber_manual_record_rounded), findsOneWidget);
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
    final slow = sound.ends = Completer<void>();
    await t.tap(find.byTooltip('Finish'));
    await settle(t, until: () => find.text('Saving the recording…').evaluate().isNotEmpty);
    expect(find.text('Saving the recording…'), findsOneWidget);
    // Begun again before it's put away: the clock runs at once, and the recording follows.
    await t.tap(find.text('Once more'));
    await settle(t);
    await t.tap(find.byTooltip('Start the clock'));
    await settle(t);
    expect(find.byTooltip('Stop the clock'), findsOneWidget);
    expect(find.byIcon(Icons.fiber_manual_record_rounded), findsNothing);
    sound.ends = null;
    slow.complete();
    await settle(t, until: () => find.byIcon(Icons.fiber_manual_record_rounded).evaluate().isNotEmpty);
    expect(find.byIcon(Icons.fiber_manual_record_rounded), findsOneWidget);
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
    await t.tap(find.byTooltip('Finish'));
    await settle(t, until: () => find.text('The recording is in Audio.').evaluate().isNotEmpty);
    expect(ark.records.everyone('audio'), hasLength(4));
    await t.tap(find.text('Done'));
    await settle(t);
  });

  testWidgets('back while the clock stands leaves like the cross does', (t) async {
    final ark = await start(t, const Size(390, 844));
    await stopped(t, ark, 1900);
    await give(t, ark);
    await t.tap(find.text('Go on'));
    await settle(t);
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
    await t.binding.handlePopRoute();
    await settle(t, until: () => find.byType(TalkPage).evaluate().isEmpty);
    expect(ark.choice('talk last', ''), '');
    expect(jsonDecode(ark.choice('talk times talk', '[]')) as List, hasLength(1));
  });

  testWidgets('going on is at the same point where all are in sight, and going back to a short one stays there', (t) async {
    Rich r(List<String> all, int lines) => Rich.ops([for (final n in all) ...[{'insert': '$n (1 min)'}, {'insert': '\n', 'attributes': {'header': 2}}, {'insert': 'A few words.\n' * lines}]]);
    final ark = await start(t, const Size(1280, 800), rich: r(const ['One', 'Two', 'Three'], 1));
    Finder now(String n) => find.descendant(of: find.byType(Pill), matching: find.text(n));
    await give(t, ark);
    await t.tap(find.byTooltip('Start the clock'));
    await settle(t);
    for (var i = 0; i < 2; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await settle(t);
    }
    expect(now('Three'), findsOneWidget);
    final kept = jsonDecode(ark.choice('talk now talk', '{}')) as Map<String, Object?>;
    await leave(t);
    await t.runAsync(() => ark.choose('talk now talk', jsonEncode({...kept, 'gone': 90})));
    await give(t, ark);
    await t.tap(find.text('Go on'));
    await settle(t);
    expect(now('Three'), findsOneWidget);
    await leave(t);

    final many = r(const ['P1', 'P2', 'P3', 'P4', 'P5', 'P6', 'P7', 'P8', 'P9'], 2);
    await t.runAsync(() => ark.savePage('talk', text: many.text, rich: many.kept));
    await t.runAsync(() => ark.choose('talk now talk', ''));
    await settle(t);
    // Opened anew: the page that's given is the one that was open.
    t.state<NavigatorState>(find.byType(Navigator).last).pop();
    await settle(t);
    await give(t, ark);
    for (final n in ['P7', 'P2']) {
      await t.tap(find.descendant(of: find.byType(Pill), matching: find.textContaining(RegExp(r'^P\d$'))));
      await settle(t);
      await t.tap(find.text(n).last);
      await settle(t);
      expect(now(n), findsOneWidget);
    }
    await leave(t);
  });

  testWidgets('words that came from another device while the points are open aren\'t written over', (t) async {
    final ark = await start(t, const Size(390, 844)), had = talk();
    var now = had;
    showPoints(t.element(find.byType(Dashboard)), now: () => now, put: (r) => now = r, go: (_, _) {}).ignore();
    await settle(t);
    now = Rich([...had.lines, ...Rich.plain('Typed on the tablet').lines]);
    await t.tap(find.byTooltip('Take out Point 2'));
    await settle(t);
    expect(now.text, allOf(contains('Typed on the tablet'), contains('N2K1')));
    expect(find.textContaining('changed on another device'), findsOneWidget);
    await t.tap(find.byTooltip('Take out Point 2'));
    await settle(t);
    expect(now.text, allOf(contains('Typed on the tablet'), isNot(contains('N2K1'))));
    expect(ark.study.pages, hasLength(1));
  });

  test('minutes at two levels are counted once', () {
    Rich r(List<(int, String)> all) => Rich.ops([for (final (h, t) in all) ...[{'insert': t}, {'insert': '\n', if (h > 0) 'attributes': {'header': h}}]]);
    final p = pointsOf(r(const [(1, 'Main (20 min)'), (0, 'x'), (2, 'A (10 min)'), (0, 'a'), (2, 'B (10 min)'), (0, 'b'), (1, 'End (5 min)'), (0, 'c')]));
    List<(String, double?)> of(Rich r) => [for (final p in pointsOf(r)) (p.name, p.minutes)];
    expect(of(r(const [(1, 'Intro (3 min)'), (0, 'x'), (2, 'A (10 min)'), (0, 'a')])), [('Intro', 3.0), ('A', 10.0)], reason: 'not parts of it');
    expect(of(r(const [(1, 'Main (20 min)'), (0, 'x'), (2, 'A (5 min)'), (0, 'a'), (2, 'B'), (0, 'b')])), [('Main', 15.0), ('A', 5.0), ('B', null)]);
    expect([for (final x in p) (x.name, x.minutes, x.holds)], [('Main', null, true), ('A', 10.0, false), ('B', 10.0, false), ('End', 5.0, false)]);
  });

  testWidgets('a copy has its own sticky notes and the studies in it', (t) async {
    final ark = await start(t, const Size(390, 844), rich: Rich.ops([{'insert': const NotePart('box').op}, {'insert': '\n'}, {'insert': const NotePart('note').op}, {'insert': '\n'}, {'insert': const Placed('at', NotePart('free'), x: .1, y: 0).op}, {'insert': const Pin('pin').op}, {'insert': 'Words\n'}, {'insert': const ScrollPart('in').op}, {'insert': '\n'}, {'insert': const ScrollPart('else').op}, {'insert': '\n'}]));
    await t.runAsync(() async {
      for (final id in const ['pin', 'box', 'free']) {
        await ark.savePage(id, text: 'Stick', sticky: true);
      }
      await ark.savePage('in', title: 'Inside', text: 'Deep', under: 'talk');
      await ark.savePage('else', title: 'Elsewhere', text: 'Other');
    });
    copyStudy(t.element(find.byType(Dashboard)), ark, ark.study.page('talk')!).ignore();
    await settle(t, until: () => find.byType(PageEditor).evaluate().isNotEmpty);
    final copy = ark.study.pages.firstWhere((p) => p.name.endsWith('(copy)')), kept = copy.rich.kept;
    expect(kept, allOf(isNot(contains('"pin":"pin"')), isNot(contains('"scroll":"in"')), isNot(contains('"inside":"box"')), contains('"inside":"note"'), isNot(contains('free')), contains('"scroll":"else"')));
    final inside = ark.study.within(copy.id).single;
    expect((inside.title, inside.text), ('Inside', 'Deep'));
    expect(kept, contains('"scroll":"${inside.id}"'));
    expect(ark.study.pages.where((p) => p.sticky && p.text == 'Stick'), hasLength(6));
  });

  testWidgets('a time set in the talk stays when its heading is worded otherwise, and the points say it too', (t) async {
    final all = pointsOf(talk()), names = namesOf(all), own = <String, Object?>{names[1]: 90, inOrder: names};
    expect(timed(all, own)[1].minutes, 1.5);
    final other = [for (final (i, p) in all.indexed) i == 1 ? Point('Worded otherwise', p.minutes, p.rich) : p];
    expect(timed(other, own)[1].minutes, 1.5);
    expect(timed([other[0], ...other.skip(2)], own).map((p) => p.minutes), [other[0], ...other.skip(2)].map((p) => p.minutes), reason: 'one that was taken out gives its time to nobody');
    await start(t, const Size(390, 844));
    showPoints(t.element(find.byType(Dashboard)), now: talk, put: (_) {}, go: (_, _) {}, own: own).ignore();
    await settle(t);
    expect(find.text('1:30'), findsOneWidget);
  });
}
