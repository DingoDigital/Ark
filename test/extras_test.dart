import 'package:ark/ark.dart';
import 'package:ark/go.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/parts.dart' show Pill;
import 'package:ark/reader/quote.dart';
import 'package:ark/reading.dart' show Echo, Quoted;
import 'package:ark/scripture.dart';
import 'package:ark/under.dart';
import 'package:ark/update.dart';
import 'package:ark/verse_box.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface;
import 'try_ark.dart';

Finder words(String w) => find.textContaining(w, findRichText: true);

void main() {
  Future<Ark> note(WidgetTester t, String text) async {
    final ark = await open(t, surface, samples: false, bible: true);
    await t.runAsync(() => ark.saveNote('n', title: 'T', text: text, put: const Put(Place.verse(5, 6), block: [2, 1])));
    Go.of(t.element(find.byType(Scaffold).last)).verse(5, 6);
    await settle(t);
    return ark;
  }

  testWidgets('a long list of references folds, and can be left out', (t) async {
    final ark = await note(t, [for (var i = 1; i <= 21; i++) 'Gen 1:$i'].join('\n'));
    await t.tap(find.text('T').hitTestable().first);
    await settle(t);
    await t.pump(const Duration(milliseconds: 350));
    expect(find.text('21 references'), findsWidgets);
    expect(find.text('Genesis 1:21'), findsNothing);
    final b = find.text('21 references').last;
    await t.ensureVisible(b);
    await settle(t);
    await t.tap(b);
    await settle(t);
    expect(find.text('Genesis 1:21'), findsOneWidget, reason: 'all of them, however many');
    await t.tap(find.text('21 references').last);
    await settle(t);
    expect(find.text('Genesis 1:21'), findsNothing);
    await t.runAsync(() => ark.setBubbles(false));
    await settle(t);
    expect(find.text('21 references'), findsNothing);
  });

  testWidgets('a scripture offers to open while a note is written, and nothing stands on it', (t) async {
    await note(t, 'Gen 1:5');
    await t.tap(words('Gen 1:5').hitTestable().first);
    await settle(t);
    await t.tapAt(t.getRect(find.byType(Underlined)).topLeft + const Offset(40, 10));
    await t.pumpAndSettle();
    expect(find.byType(VerseBox), findsNothing);
    await t.tap(find.textContaining('Open Genesis 1:5').hitTestable());
    await t.pumpAndSettle();
    expect(find.byType(VerseBox), findsOneWidget);
  });

  testWidgets('the references stay folded or open in every note, as they were left', (t) async {
    final ark = await open(t, surface, samples: false, bible: true);
    await t.runAsync(() async {
      for (final v in [2, 5]) {
        await ark.saveNote('n$v', title: 'On $v', text: 'Gen 1:1, Gen 1:2, Gen 1:3, Gen 1:4 and Gen 1:$v', put: Put(const Place.verse(45, 12), block: [2, v]));
      }
    });
    final go = Go.of(t.element(find.byType(Scaffold).last));
    go.verse(45, 12);
    await settle(t);
    int chips() => find.widgetWithText(Pill, 'Genesis 1:1').evaluate().length;
    expect(chips(), 2);
    final fold = find.bySemanticsLabel('Hide the references').last;
    await t.ensureVisible(fold);
    await settle(t);
    final at = t.getRect(fold);
    await t.tap(fold);
    await settle(t, until: () => ark.citesOpen != null);
    expect((chips(), ark.citesOpen), (0, false));
    expect((t.getRect(find.bySemanticsLabel('Show the references').last).top - at.top).abs(), lessThan(120));
    // Also in one that's written, and in one that's opened later.
    await t.ensureVisible(find.text('On 2'));
    await settle(t);
    await t.tap(find.text('On 2').hitTestable());
    await settle(t);
    expect(chips(), 0);
    await t.tap(find.byTooltip('Close').hitTestable());
    await settle(t);
    await t.ensureVisible(find.bySemanticsLabel('Show the references').first);
    await settle(t);
    await t.tap(find.bySemanticsLabel('Show the references').first);
    await settle(t, until: () => ark.citesOpen == true);
    expect((chips(), ark.citesOpen), (2, true));
  });

  testWidgets('the boxes show what is around, keep the place in colour, and let words be copied', (t) async {
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied = (c.arguments as Map)['text'] as String;
      return null;
    });
    Future<void> copy(Offset from, Offset to) async {
      copied = null;
      final m = await t.startGesture(from, kind: PointerDeviceKind.mouse);
      await t.pump(const Duration(milliseconds: 20));
      await m.moveTo(to);
      await t.pump();
      await m.up();
      await t.pumpAndSettle();
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.keyC);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pumpAndSettle();
    }

    await note(t, 'x');
    final go = Go.of(t.element(find.byType(Scaffold).last));
    go.open(pubsIn('w26.01 2 ¶1').single);
    await settle(t, until: () => words('SOME words').evaluate().isNotEmpty);
    final box = find.byType(PubBox), cited = find.descendant(of: box, matching: words('SOME words'));
    // The article's name is above it, one line shows, and it can be scrolled to.
    final s = t.state<ScrollableState>(find.descendant(of: box, matching: find.byType(Scrollable)).first).position;
    expect((s.minScrollExtent < 0, s.pixels < 0), (true, true));
    expect(find.descendant(of: box, matching: words('In a box')), findsOneWidget);
    final coloured = find.ancestor(of: cited, matching: find.byWidgetPredicate((w) => '${w.runtimeType}' == '_Marked'));
    expect(coloured, findsOneWidget);
    s.jumpTo(s.minScrollExtent);
    await t.pumpAndSettle();
    expect(find.descendant(of: box, matching: words('A Made-up Article')).hitTestable(), findsWidgets);
    expect(coloured, findsOneWidget, reason: 'still told apart');
    // A see-through layer for each paragraph is what a phone can't keep up with.
    var clear = 0;
    void layers(Layer? l) {
      for (; l != null; l = l.nextSibling) {
        if (l is OpacityLayer && l.alpha! > 0 && l.alpha! < 255) clear++;
        if (l is ContainerLayer) layers(l.firstChild);
      }
    }

    layers(t.binding.renderViews.first.debugLayer);
    expect(clear, 0);
    final r = t.getRect(cited.first);
    await copy(r.topLeft + const Offset(1, 5), r.topLeft + const Offset(90, 5));
    expect(copied, startsWith('SOME'));
    await t.tap(find.byTooltip('Close'));
    await settle(t);
    go.open(citesIn('Gen 1:5').single);
    await settle(t);
    final verse = find.descendant(of: find.byType(VerseBox), matching: find.byType(RichText)).last, v = t.getRect(find.descendant(of: find.byType(VerseBox), matching: find.byType(Scrollable)).first);
    expect(verse, findsWidgets);
    await copy(v.topLeft + const Offset(20, 40), v.topLeft + const Offset(200, 40));
    expect(copied, isNotEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('a scripture in a box opens a box of its own on top, and the first stays', (t) async {
    for (final size in [surface, phone]) {
      final ark = await open(t, size, samples: false, bible: true);
      final go = Go.of(t.element(find.byType(Scaffold).last)), pub = pubsIn('w26.01 2 ¶1').single;
      go.open(pub);
      await settle(t, until: () => words('SOME words').evaluate().isNotEmpty);
      final box = find.byType(PubBox), verse = find.byType(VerseBox), first = t.getRect(box);
      await t.tapOnText(find.textRange.ofSubstring('Ps. 1:1'));
      await settle(t);
      expect((box.evaluate().length, verse.evaluate().length), (1, 1));
      expect(t.getRect(box), first, reason: 'the first stays where it was');
      final second = t.getRect(verse);
      expect((second.top - first.top).abs(), greaterThan(40), reason: 'its name can still be read and dragged');
      expect(second.overlaps(first), isTrue);
      // A third, on the second.
      Go.of(t.element(find.descendant(of: verse, matching: find.byType(Scrollable)).first)).open(citesIn('Gen 1:5').single);
      await settle(t);
      expect(verse, findsNWidgets(2));
      expect(t.getRect(verse.last).topLeft, isNot(second.topLeft));
      // Asked for again it's the same one, and comes to the front.
      Go.of(t.element(find.descendant(of: box, matching: find.byType(Scrollable)).first)).open(citesIn('Ps. 1:1').single);
      await settle(t);
      expect(verse, findsNWidgets(2));
      expect(t.widget<VerseBox>(verse.last).cite, citesIn('Ps. 1:1').single);
      // Touched, the first comes to the front.
      await t.tapAt(first.topLeft + const Offset(24, 24));
      await settle(t);
      expect(t.widgetList(find.byWidgetPredicate((w) => w is PubBox || w is VerseBox)).last, isA<PubBox>());
      // Closed one at a time; from the page one takes the place of them all.
      await t.tap(find.descendant(of: box, matching: find.byTooltip('Close')));
      await settle(t);
      expect((box.evaluate().length, verse.evaluate().length), (0, 2));
      go.open(pub);
      await settle(t, until: () => find.descendant(of: box, matching: words('SOME words')).evaluate().isNotEmpty);
      expect((box.evaluate().length, verse.evaluate().length), (1, 0));
      expect(t.takeException(), isNull);
      expect(ark.locked, isFalse);
    }
  });

  testWidgets('a note on a whole chapter keeps its colour, also back from JW Library', (t) async {
    final ark = await note(t, 'x');
    int colour() => ark.study.notes.singleWhere((n) => n.id == 'c').colour;
    Future<void> put(int c) async {
      await t.runAsync(() => ark.saveNote('c', title: 'On the chapter', colour: c, mark: ark.study.notes.where((n) => n.id == 'c').firstOrNull?.mark, put: ark.study.notes.any((n) => n.id == 'c') ? null : const Put(Place.verse(5, 6))));
      await settle(t);
    }

    await put(3);
    expect(colour(), 3);
    await put(5);
    expect(colour(), 5);
    // As it comes back from JW Library: on a highlight without words.
    await t.runAsync(() => ark.save([(kind: 'mark', id: 'bare', fields: {'colour': 5, 'place': const Place.verse(5, 6).key, 'words': <Object>[], 'style': 0, 'version': 1}), (kind: 'note', id: 'c', fields: {'mark': 'bare'})]));
    await settle(t);
    expect(colour(), 5);
    expect(ark.hasWords('bare'), isFalse);
    await put(2);
    expect(colour(), 2);
    // Moved, it takes the colour along.
    await t.runAsync(() => ark.saveNote('c', put: const Put(Place.verse(5, 7))));
    await settle(t);
    expect(colour(), 2);
    expect(ark.records['mark/bare']!.gone, isTrue, reason: 'it held nothing else');
    await t.runAsync(() => ark.save([(kind: 'mark', id: 'bare', fields: {'gone': false, 'colour': 2}), (kind: 'note', id: 'c', fields: {'mark': 'bare'})]));
    await settle(t);
    await put(0);
    expect(colour(), 0);
    expect(ark.records['mark/bare']!.gone, isTrue, reason: 'it held nothing else');
    await t.runAsync(() => ark.saveNote('c', colour: 4, mark: 'bare'));
    await settle(t);
    expect(colour(), 4, reason: 'a form that was open all along');
  });

  test('a title that only repeats the highlighted words is told from one of its own', () {
    const q = 'be transformed by making your mind over, so that you may prove to yourselves';
    for (final (title, how) in [
      (q, Echo.same), ('“Be transformed by making your mind over, so that you may prove to yourselves.”', Echo.same), //
      ('be transformed by making your mi…', Echo.same), ('making your mind over', Echo.same), //
      ('Mind', Echo.own), ('Your mind', Echo.own), ('How to change', Echo.own), ('', Echo.own), ('Be transformed how?', Echo.own), //
      ('Ro 12:2: $q!', Echo.more), ('$q – but how?', Echo.more),
    ]) {
      expect(Echo.of(title, q), how, reason: title);
    }
    expect([Echo.of('Joy', 'joy'), Echo.of('Joy that lasts for ever', 'joy'), Echo.of('x', '')], [Echo.same, Echo.own, Echo.own]);
    expect(Echo.of('愛は決して絶えません', '愛は決して絶えません。'), Echo.same);
  });

  testWidgets('highlighted words are shown once, and the note can still get its own title', (t) async {
    final ark = await note(t, 'x');
    await t.runAsync(() => ark.save([
          (kind: 'mark', id: 'm', fields: {'colour': 2, 'place': const Place.verse(5, 6).key, 'words': [[2, 3, 0, 5], [2, 4, 0, 3]], 'style': 0, 'version': 1}),
          (kind: 'note', id: 'n', fields: {'mark': 'm', 'block': [2, 3], 'title': 'Made-up words stand here for verse 3 Made-up words', 'text': 'My thought'}),
        ]));
    await settle(t);
    final quoted = find.byType(Quoted);
    expect(quoted, findsOneWidget);
    expect(t.widget<Quoted>(quoted).words, contains('\n'), reason: 'both verses');
    // As JW Library fills it in.
    final title = t.widget<Quoted>(quoted).words.replaceAll('\n', ' ');
    await t.runAsync(() => ark.saveNote('n', title: title));
    await settle(t);
    expect(find.text(title), findsOneWidget, reason: 'once, as the quotation');
    final at = t.getRect(quoted);
    await t.tap(words('My thought').hitTestable().first);
    await settle(t);
    expect(quoted, findsOneWidget);
    expect(t.getRect(quoted).top, closeTo(at.top, 1), reason: 'nothing moves');
    expect(find.widgetWithText(TextField, title), findsNothing);
    // Its own title: the old one is selected, and typing replaces it.
    await t.ensureVisible(find.byTooltip('More to do'));
    await settle(t);
    await t.tap(find.byTooltip('More to do'));
    await settle(t);
    await t.tap(find.text('Add a title'));
    await settle(t);
    final field = find.widgetWithText(TextField, title);
    expect(t.widget<TextField>(field).controller!.selection.textInside(title), title);
    await t.enterText(field, 'About joy');
    await settle(t);
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(quoted, findsOneWidget);
    expect(ark.study.notes.single.title, 'About joy');
    await t.ensureVisible(find.byTooltip('Close'));
    await settle(t);
    await t.tap(find.byTooltip('Close'));
    await settle(t);
    expect((quoted.evaluate().length, find.text('About joy').evaluate().length), (1, 1));
    // Untouched, a title stays exactly as it was.
    await t.runAsync(() => ark.saveNote('n', title: title));
    await settle(t);
    await t.tap(words('My thought').hitTestable().first);
    await settle(t);
    await t.ensureVisible(find.byTooltip('Close'));
    await settle(t);
    await t.tap(find.byTooltip('Close'));
    await settle(t);
    expect(ark.study.notes.single.title, title);
  });

  testWidgets('a newer Ark shows on the way to Settings', (t) async {
    for (final size in [surface, phone]) {
      final ark = await open(t, size, samples: false);
      expect(find.byIcon(Icons.arrow_upward_rounded), findsNothing);
      ark.updates.newer = Newer(99, 'Ark 9', '', Uri.parse(Newer.page), 1, '0' * 64);
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      ark.updates.notifyListeners();
      await settle(t);
      expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
      if (size == phone) {
        await t.tap(find.text('More'));
        await settle(t);
        expect(find.text('Ark 9 is out'), findsWidgets);
      }
    }
  });
}
