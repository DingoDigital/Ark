import 'package:ark/chapter.dart';
import 'package:ark/finder.dart';
import 'package:ark/go.dart';
import 'package:ark/mark_bar.dart';
import 'package:ark/notes.dart';
import 'package:ark/options.dart';
import 'package:ark/scripture.dart' show Cite;
import 'package:ark/verse_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

/// Android's swipe from the edge, all the way.
Future<void> swipe(WidgetTester t) async {
  Future<void> say(String what, [Object? with_]) => t.binding.defaultBinaryMessenger.handlePlatformMessage('flutter/backgesture', const StandardMethodCodec().encodeMethodCall(MethodCall(what, with_)), (_) {});
  Map<String, Object> at(double p) => {'touchOffset': [5.0 + p * 100, 300.0], 'progress': p, 'swipeEdge': 0};
  await say('startBackGesture', at(0));
  await t.pump(const Duration(milliseconds: 16));
  await say('updateBackGestureProgress', at(.5));
  await t.pump(const Duration(milliseconds: 16));
  await say('commitBackGesture');
  await settle(t);
  await t.pump(const Duration(milliseconds: 500));
  await settle(t);
}

Future<void> to(WidgetTester t, String tab) async {
  await t.tap(find.text(tab).hitTestable().last);
  await settle(t);
}

void main() {
  final android = TargetPlatformVariant.only(TargetPlatform.android);
  const phone = Size(390, 844);

  testWidgets('the swipe back closes what is on top, and the page under it stays', (t) async {
    final ark = await open(t, phone, samples: false, bible: true);
    await t.runAsync(() => ark.saveNote('n', title: 'Mine', text: 'About Genesis 1:2 here'));
    await to(t, 'Notes');
    await t.tap(find.text('Mine').hitTestable().first);
    await settle(t);
    expect(find.byType(NotePage), findsOneWidget);

    // A menu.
    await t.tap(find.byTooltip('More to do').hitTestable());
    await settle(t);
    expect(find.byType(MenuCard), findsOneWidget);
    await swipe(t);
    expect((find.byType(MenuCard).evaluate().length, find.byType(NotePage).evaluate().length), (0, 1));

    // A floating box, then one more over it.
    Go.of(t.element(find.byType(NotePage).first)).open(const Cite(1, 1, [(2, 2)], 0, 0));
    await settle(t);
    expect(find.byType(VerseBox), findsOneWidget);
    await swipe(t);
    expect((find.byType(VerseBox).evaluate().length, find.byType(NotePage).evaluate().length), (0, 1));

    // The window to link something: one step up, then closed.
    await t.tap(find.byTooltip('Write').hitTestable());
    await settle(t);
    await t.tap(find.byTooltip('Link a scripture or publication').hitTestable());
    await settle(t);
    await t.enterText(find.descendant(of: find.byType(LinkFinder), matching: find.byType(TextField)).first, 'Genesis 1');
    await settle(t);
    await t.pump(const Duration(milliseconds: 400));
    await settle(t);
    await t.tap(find.descendant(of: find.byType(LinkFinder), matching: find.textContaining('Genesis 1', findRichText: true)).last);
    await settle(t);
    await swipe(t);
    expect((find.byType(LinkFinder).evaluate().length, find.byType(NotePage).evaluate().length), (1, 1));
    await swipe(t);
    expect((find.byType(LinkFinder).evaluate().length, find.byType(NotePage).evaluate().length), (0, 1));

    // With nothing over it, the page itself.
    await swipe(t);
    expect(find.byType(NotePage), findsNothing);
    expect(find.byType(NotesPage).hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  }, variant: android);

  testWidgets('the swipe back leaves the pages of the other tabs alone', (t) async {
    final ark = await open(t, phone, samples: false, bible: true);
    await t.runAsync(() => ark.saveNote('n', title: 'Mine', text: 'Words'));
    Go.of(t.element(find.byType(Scaffold).last)).verse(1, 1, null);
    await settle(t);
    expect(find.byType(ChapterPage), findsOneWidget);
    await to(t, 'Notes');
    await t.tap(find.text('Mine').hitTestable().first);
    await settle(t);
    expect(find.byType(NotePage), findsOneWidget);
    await swipe(t);
    expect(find.byType(NotePage), findsNothing);
    expect(find.byType(ChapterPage, skipOffstage: false), findsOneWidget);
  }, variant: android);

  testWidgets('going back first closes the colours over a verse', (t) async {
    await open(t, phone, samples: false, bible: true);
    Go.of(t.element(find.byType(Scaffold).last)).verse(1, 1, null);
    await settle(t);
    for (final back in [() => swipe(t), () => t.binding.handlePopRoute()]) {
      await t.tapAt(t.getCenter(find.textContaining(RegExp('.{20}'), findRichText: true).hitTestable().at(1)));
      await settle(t);
      expect(find.byType(MarkBar), findsOneWidget);
      await back();
      await settle(t);
      expect((find.byType(MarkBar).evaluate().length, find.byType(ChapterPage).evaluate().length), (0, 1));
    }
  }, variant: android);
}
