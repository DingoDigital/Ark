import 'package:ark/ark.dart';
import 'package:ark/chapter.dart';
import 'package:ark/go.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/notes.dart';
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

/// There and back again: no way that leads nowhere, and nothing is lost by
/// turning the device.
void main() {
  Finder title(String s) => find.descendant(of: find.byType(AppBar), matching: find.text(s)).hitTestable();
  Go go(WidgetTester t) => Go.of(t.element(find.byType(Scaffold).last));

  testWidgets('beside the books, the chapter that is asked for opens, also after leafing', (t) async {
    final ark = await open(t, const Size(1280, 800), samples: false, bible: true);
    await t.tap(find.byKey(const ValueKey('tab Bible')));
    await settle(t);
    go(t).verse(45, 12);
    await settle(t);
    expect(title('Romans 12'), findsOneWidget);
    await t.tap(find.byTooltip('Next chapter').hitTestable());
    await settle(t);
    expect(title('Romans 13'), findsOneWidget);
    go(t).verse(45, 12);
    await settle(t);
    expect(title('Romans 12'), findsOneWidget);
    // Turned upright, what's read is still there; back leads to the books.
    await t.tap(find.byTooltip('Next chapter').hitTestable());
    await settle(t);
    t.view.physicalSize = const Size(800, 1280) * t.view.devicePixelRatio;
    await settle(t);
    expect(title('Romans 13'), findsOneWidget);
    t.view.physicalSize = const Size(1280, 800) * t.view.devicePixelRatio;
    await settle(t);
    expect(title('Romans 13'), findsOneWidget);
    t.view.physicalSize = const Size(800, 1280) * t.view.devicePixelRatio;
    await settle(t);
    await t.binding.handlePopRoute();
    await settle(t);
    expect((find.byType(ChapterPage).evaluate().length, title('Bible').evaluate().length), (0, 1));
    expect(ark.stage, Stage.open);
    expect(t.takeException(), isNull);
  });

  testWidgets('Ark\'s bar is always back, in whatever order pages go', (t) async {
    final ark = await open(t, const Size(1280, 800), samples: false, bible: true);
    await t.runAsync(() async {
      await ark.choose('moves', false);
      await ark.saveNote('n', title: 'A note', text: 'Words', put: const Put(Place.verse(45, 12), block: [2, 1]));
    });
    await settle(t);
    final bar = find.byKey(const ValueKey('tab Home')).hitTestable();
    go(t).whole!(NotePage(ark: ark, id: 'n', note: ark.study.notes.single));
    await settle(t);
    expect(bar, findsNothing);
    go(t).verse(45, 12);
    await settle(t);
    expect(bar, findsOneWidget);
    // Home again from the top of it: both go at once.
    await t.tap(bar);
    await settle(t);
    expect(bar, findsOneWidget);
    expect(find.byType(NotePage), findsNothing);
    // And a page alone on two tabs, closed one after the other.
    go(t).whole!(NotePage(ark: ark, id: 'n', note: ark.study.notes.single));
    await settle(t);
    go(t).tab(Tab.notes);
    await settle(t);
    expect(bar, findsOneWidget);
    // Back from there leads home, where the page is still open.
    await t.binding.handlePopRoute();
    await settle(t);
    expect(bar, findsNothing);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(bar, findsOneWidget);
  });
}
