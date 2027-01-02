import 'dart:async';
import 'dart:io';

import 'package:ark/ark.dart';
import 'package:ark/parts.dart';
import 'package:ark/reading.dart';
import 'package:ark/rich.dart';
import 'package:ark/sound.dart';
import 'package:ark/talk.dart';
import 'package:ark/writing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'inside_test.dart' show madeUpPicture;
import 'try_ark.dart';
import 'vault/join_test.dart' show TestRooms;

Rich talk() => Rich.ops([
      {'insert': 'Welcome, made-up friends.\n'}, {'insert': 'Introduction (1 min)'}, {'insert': '\n', 'attributes': {'header': 1}}, {'insert': 'Some made-up words. See Romans 12:2. ' * 12}, {'insert': '\n'}, //
      {'insert': 'The journey (1:30 min)'}, {'insert': '\n', 'attributes': {'header': 2}}, {'insert': 'Some more made-up words. ' * 30}, {'insert': '\nThe end'}, {'insert': '\n', 'attributes': {'header': 2}}, {'insert': 'That was it.\n'}, //
    ]);

void main() {
  test('the headings are the points, with their minutes', () {
    final p = pointsOf(talk());
    expect(p.map((p) => (p.name, p.minutes)), [('', null), ('Introduction', 1.0), ('The journey', 1.5), ('The end', null)]);
    expect(p.expand((p) => p.rich.lines).length, talk().lines.length);
    expect(pointsOf(Rich.plain('')), isEmpty);
    double? long(String s) => pointsOf(Rich.ops([{'insert': s}, {'insert': '\n', 'attributes': {'header': 1}}])).single.minutes;
    for (final (said, want) in const [
      ('A (6:45)', 6.75), ('A (6 mins 45 secs)', 6.75), ('A (6m45s)', 6.75), ('A (6 min, 45 sec.)', 6.75), ('A [6 minutes and 45 seconds]', 6.75), ("A (6' 45\")", 6.75), ('A (6′45″)', 6.75), ('A (6:45 mins)', 6.75), //
      ('A (45 sec)', .75), ('A (1½ min)', 1.5), ('A (½ min)', .5), ('A (1 hr 5 min)', 65.0), ('A (1:05:00)', 65.0), ('A (about 5 min.)', 5.0), ('A (5-6 min)', 6.0), ('(4 min) A', 4.0), ('A - 5 min', 5.0), ('A: 90 seconds', 1.5), ('A 3 mins', 3.0), //
      ('Matthew (6:45)', null), ('Matthew 6:33', null), ('A (6:75)', null), ('A (7:30 pm)', null), ('A (part 2)', null), ('The 5 minutes that count', null), ('A (0 min)', null), ('A ()', null), ('Psalm 23', null),
    ]) {
      expect(long(said), want == null ? isNull : closeTo(want, .001), reason: said);
      if (want != null) expect(pointsOf(Rich.ops([{'insert': said}, {'insert': '\n', 'attributes': {'header': 1}}])).single.name, 'A', reason: said);
    }
    for (final (said, want) in const [('INTRODUCTION (3 min. or less)', 3.0), ('A (Time: 3 min.)', 3.0), ('A (No more than 4 min.)', 4.0), ('A (4 min. max.)', 4.0), ('A (maximum 5 minutes)', 5.0), ('A (under 2 min.)', 2.0), ('A (or less)', null), ('A (in total)', null)]) {
      expect(long(said), want, reason: said);
    }
    // Without headings: a short line that ends in a time, or one in bold.
    final plain = pointsOf(Rich.ops([{'insert': 'Opening (6:45)\nSome words that take (2 min) to say.\n'}, {'insert': 'The middle, 3 mins', 'attributes': {'bold': true}}, {'insert': '\nIt took him 3 mins\n'}]));
    expect([for (final p in plain) (p.name, p.minutes)], [('Opening', 6.75), ('The middle', 3.0)]);
    expect([long('A (3 minutes)'), long('B [2 min.]'), long('C (1.5 min)'), long('Psalm (23)'), long('D (min 3)')], [3, 2, 1.5, null, null]);
  });

  testWidgets('a talk is given with a clock, and never lets the screen go dark', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false, bible: true, native: TestNative()..phone = true);
    await t.runAsync(() async {
      await ark.choose('awake', 0);
      await ark.savePage('talk', title: 'A made-up talk', text: talk().text, rich: talk().kept);
    });
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('talk')))).ignore();
    await settle(t);
    await t.tap(find.byTooltip('More to do').hitTestable());
    await settle(t);
    await t.tap(find.text('Give the talk'));
    await settle(t, until: () => find.byType(TalkPage).evaluate().isNotEmpty);
    expect(ark.awake.on, isTrue);
    expect(find.text(' / 2:30'), findsOneWidget);

    // A remote control's keys turn the page.
    final s = t.widget<SingleChildScrollView>(find.descendant(of: find.byType(TalkPage), matching: find.byType(SingleChildScrollView)).first).controller!;
    await t.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await settle(t);
    expect(s.offset, greaterThan(100));
    await t.sendKeyEvent(LogicalKeyboardKey.pageUp);
    await settle(t);
    expect(s.offset, 0);

    // Leaving while the clock runs asks first.
    await t.tap(find.byTooltip('Start the clock'));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.byTooltip('Leave'));
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Stop the clock and leave?'), findsOneWidget);
    await t.tap(find.text('Stay'));
    await t.pump(const Duration(milliseconds: 600));
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
    await t.tap(find.byTooltip('Finish'));
    await settle(t);
    expect(find.text('The journey'), findsOneWidget);
    await t.tap(find.text('Done'));
    await settle(t);
    expect(find.byType(TalkPage), findsNothing);
    expect(ark.awake.on, isFalse);
  });

  testWidgets('left open on a table the screen goes dark, sooner if the clock doesn\'t run', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false), a = ark.awake, page = Object();
    var now = DateTime(2027);
    a.now = () => now;
    Future<void> wait(Duration d) async {
      now = now.add(d);
      await t.pump(d);
    }

    a.long(page, const Duration(minutes: 30));
    await wait(const Duration(minutes: 29));
    expect(a.on, isTrue);
    a.touched();
    await wait(const Duration(minutes: 29));
    expect(a.on, isTrue);
    await wait(const Duration(minutes: 2));
    expect(a.on, isFalse);
    a.touched();
    expect(a.on, isTrue);
    a.long(page, const Duration(hours: 3)); // the clock runs
    await wait(const Duration(hours: 2, minutes: 50));
    expect(a.on, isTrue);
    await wait(const Duration(minutes: 20));
    expect(a.on, isFalse);
    a.touched();
    a.long(page, null);
    expect(a.on, isFalse);
  });

  testWidgets('a talk goes on where it was left, with the times and the look that were chosen', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false);
    await t.runAsync(() async {
      await ark.savePage('talk', title: 'A made-up talk', text: talk().text, rich: talk().kept);
      await ark.choose('talk now talk', '{"gone":70,"left":${DateTime.now().millisecondsSinceEpoch},"spent":[5,65,0,0],"off":0}');
      await ark.choose('talk shows', 1);
    });
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => TalkPage(ark: ark, page: ark.study.page('talk')!))).ignore();
    await settle(t);
    await t.tap(find.text('Go on'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('You stopped at 1:10.'), findsNothing);
    expect(find.text(' left'), findsOneWidget);
    expect(find.text('1:20'), findsOneWidget); // of 2:30
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
    // Letters, by a key: the words stay where they are.
    await t.sendKeyEvent(LogicalKeyboardKey.equal);
    await settle(t);
    expect(ark.choice('talk letters', 0), 26);
    await t.tap(find.byTooltip('Leave'));
    await settle(t);
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => TalkPage(ark: ark, page: ark.study.page('talk')!))).ignore();
    await settle(t);
    await t.tap(find.text('From the start'));
    await settle(t);
    await t.tap(find.byTooltip('Letters, time and recording'));
    await settle(t);
    await t.ensureVisible(find.text('Dark'));
    await settle(t);
    await t.tap(find.text('Dark'));
    await settle(t);
    expect(Theme.of(t.element(find.byType(RichView).first)).brightness, Brightness.dark);
    await t.ensureVisible(find.text('Time for each point'));
    await t.tap(find.text('Time for each point'));
    await settle(t);
    expect(find.text('Together 2:30'), findsOneWidget);
    await t.tap(find.byTooltip('More').last);
    await settle(t);
    expect(find.text('Together 3:00'), findsOneWidget);
    await t.tap(find.text('As written in the study'));
    await settle(t);
    expect(find.text('Together 2:30'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('the page moves by itself while the clock runs, and a tap at the side turns it', (t) async {
    final ark = await open(t, const Size(390, 500), samples: false);
    await t.runAsync(() async {
      await ark.savePage('talk', title: 'A made-up talk', text: talk().text, rich: talk().kept);
      await ark.choose('talk rolls', 10);
      await ark.choose('talk sides', true);
    });
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => TalkPage(ark: ark, page: ark.study.page('talk')!))).ignore();
    await settle(t);
    final s = t.widget<SingleChildScrollView>(find.descendant(of: find.byType(TalkPage), matching: find.byType(SingleChildScrollView)).first).controller!;
    await t.tap(find.byTooltip('Start the clock'));
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(s.offset, inExclusiveRange(10, 60));
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
    final was = s.offset;
    await t.pump(const Duration(seconds: 1));
    expect(s.offset, was);
    await t.tapAt(const Offset(370, 300));
    await settle(t);
    expect(s.offset, greaterThan(was + 100));
    await t.tapAt(const Offset(10, 300));
    await settle(t);
    expect(s.offset, closeTo(was, 1));
  });

  testWidgets('practising keeps a recording under the talk\'s name', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false);
    await t.runAsync(() => ark.savePage('talk', title: 'A made-up talk', text: talk().text, rich: talk().kept));
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => TalkPage(ark: ark, page: ark.study.page('talk')!))).ignore();
    await settle(t);
    await t.tap(find.byTooltip('Letters, time and recording'));
    await settle(t);
    await t.tap(find.text('Record it'));
    await settle(t);
    await t.tapAt(const Offset(200, 60));
    await settle(t);
    await t.tap(find.byTooltip('Start the clock'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pump(const Duration(milliseconds: 300));
    expect(ark.tape.going, isTrue);
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
    await t.tap(find.byTooltip('Finish'));
    await settle(t, until: () => find.text('The recording is in Audio.').evaluate().isNotEmpty);
    expect(ark.clips.single.title, startsWith('A made-up talk, Recording'));
  });

  testWidgets('tapped twice, the clock and the recording still go together, and the words are left alone', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false);
    await t.runAsync(() => ark.savePage('talk', title: 'A made-up talk', text: talk().text, rich: talk().kept));
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => TalkPage(ark: ark, page: ark.study.page('talk')!))).ignore();
    await settle(t);
    await t.tap(find.byTooltip('Letters, time and recording'));
    await settle(t);
    await t.tap(find.text('Record it'));
    await settle(t);
    await t.tapAt(const Offset(200, 60));
    await settle(t);
    Future<void> twice(String button) async {
      final at = t.getCenter(find.byTooltip(button)), wait = (ark.sound as TestSound).slow = Completer();
      await t.tapAt(at);
      await t.tapAt(at);
      wait.complete();
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 300));
    }

    await twice('Start the clock');
    expect((ark.tape.now, find.byTooltip('Stop the clock').evaluate().length), (Taping.on, 1));
    // The clock goes on; what's read isn't made anew under a finger.
    final words = t.element(find.byType(RichView).first).widget;
    var drawn = 0;
    debugOnRebuildDirtyWidget = (e, _) => e.widget is RichView ? drawn++ : null;
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    debugOnRebuildDirtyWidget = null;
    expect((drawn, identical(words, t.element(find.byType(RichView).first).widget)), (0, true));
    await twice('Stop the clock');
    expect((ark.tape.now, find.byTooltip('Start the clock').evaluate().length), (Taping.paused, 1));
    await twice('Start the clock');
    expect((ark.tape.now, find.byTooltip('Stop the clock').evaluate().length), (Taping.on, 1));
    await t.runAsync(ark.tape.drop);
    await t.tap(find.byTooltip('Stop the clock'));
    await settle(t);
  });

  test('a recording that couldn\'t be kept waits, also when another is made', () async {
    final dir = Directory.systemTemp.createTempSync('ark');
    addTearDown(() => clear(dir));
    // A box of the kind a sound file ends with, so it counts as whole.
    final whole = Uint8List.fromList([0, 0, 0, 9, ...'moov'.codeUnits, 1]);
    var room = false;
    final kept = <int>[], sound = TestSound(), tape = Tape(sound, dir.path, (b) async => room ? kept.add(b.bytes.length) : throw const FileSystemException('full'));
    expect(await tape.start(), isNull);
    expect(await tape.start(), isNull);
    expect(await tape.stop(), contains('tries again'));
    final first = File(tape.path)..writeAsBytesSync(whole);
    room = true;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(await tape.start(), isNull);
    expect(tape.path, isNot(first.path));
    expect(await tape.stop(), isNull);
    expect((kept.length, first.existsSync()), (1, true));
    File('${dir.path}/recording.m4a').writeAsBytesSync([1, 2, 3]); // cut off, of an older Ark
    final ark = Ark(folder: dir.path, keys: TestKeys(), native: TestNative(), sound: sound, rooms: TestRooms());
    await ark.start();
    await ark.create();
    for (var i = 0; i < 100 && first.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect((ark.clips.length, first.existsSync(), File('${dir.path}/recording.m4a').existsSync()), (1, false, true));
    await ark.close();
  });

  testWidgets('a study is printed, saved and shared; a photo comes from the camera', (t) async {
    final native = TestNative()..phone = true..picture = madeUpPicture();
    final ark = await open(t, const Size(390, 844), samples: false, native: native);
    await t.runAsync(() => ark.savePage('talk', title: 'A/B: talk', text: talk().text, rich: talk().kept));
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('talk')))).ignore();
    await settle(t);
    Future<void> sheet(String kind, String button) async {
      await t.tap(find.byTooltip('More to do').hitTestable());
      await settle(t);
      await t.tap(find.text('Print or share'));
      await settle(t);
      await t.tap(find.text(kind));
      await settle(t);
      await t.tap(find.text(button).last);
      await settle(t);
      await settle(t);
    }

    await sheet('PDF', 'Print');
    expect(native.printed, 'A B talk');
    await sheet('Word', 'Save');
    expect(native.savedAs, 'A B talk.docx');
    await sheet('Web page', 'Share');
    expect(String.fromCharCodes(native.sent!), contains('<h1>A/B: talk</h1>'));

    // "Saved." lies over the tools for a moment.
    await t.pump(const Duration(seconds: 9));
    await settle(t);
    if (find.byTooltip('Write').hitTestable().evaluate().isNotEmpty) await t.tap(find.byTooltip('Write'));
    await settle(t);
    await t.tap(find.byTooltip('Put something in').hitTestable());
    await settle(t);
    await t.ensureVisible(find.widgetWithText(Pill, 'Picture'));
    await t.tap(find.widgetWithText(Pill, 'Picture'));
    await settle(t);
    await t.tap(find.text('Camera'));
    // The picture is read outside the test's own clock, and only then the page is
    // kept, a moment after the last change: as long as that takes.
    bool there() => ark.study.page('talk')!.rich.lines.any((l) => l.part is Picture);
    for (var i = 0; i < 6 && !there(); i++) {
      await settle(t, until: there);
      await t.pump(const Duration(seconds: 1));
    }
    expect(native.photos, [true]);
    expect(ark.study.page('talk')!.rich.lines.where((l) => l.part is Picture), hasLength(1));
  });
}
