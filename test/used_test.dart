import 'package:ark/ark.dart';
import 'package:ark/browse.dart';
import 'package:ark/jw/place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface, to;
import 'try_ark.dart';

/// The Library with only what's used, publications without a name, and boxes
/// that were only ticked.
void main() {
  Future<Ark> with3(WidgetTester t, Size size) async {
    laterNames.clear();
    final ark = await open(t, size, samples: false);
    await t.runAsync(() async {
      await ark.saveNote('n', title: 'Mine', text: 'x', put: const Put(Place(symbol: 'w', issue: 20261200, document: 101), title: 'A Made-up Article', block: [1, 3]));
      await ark.saveNote('o', title: 'Odd', text: 'x', put: const Put(Place(symbol: 'zzodd', document: 202), title: 'An Article Without a Home', block: [1, 3]));
      await ark.saveAnswer(const Place(symbol: 'lff', document: 303), 'tt1', '0');
      await ark.saveAnswer(const Place(symbol: 'lff', document: 303), 'tt2', '1');
      await ark.saveAnswer(const Place(symbol: 'bhs', document: 404), 'tt1', 'Typed words');
    });
    return ark;
  }

  testWidgets('the Library can show only what is used, sorted as ever', (t) async {
    final ark = await with3(t, surface);
    await to(t, 'Library');
    await settle(t);
    expect(find.text('zzodd'), findsNothing);
    await t.tap(find.text('Ones I use').hitTestable());
    await settle(t);
    expect(find.text('With my notes'), findsNothing);
    expect(find.text('December 2026'), findsWidgets);
    expect(find.textContaining('What Can the Bible Teach Us'), findsWidgets, reason: 'something typed counts');
    expect(find.textContaining('Enjoy Life Forever'), findsNothing, reason: 'a tick is nothing to read');
    expect(find.textContaining('zzodd'), findsNothing);
    expect(ark.choice('library used', false), true);
    // A name that isn't there is offered from the rest.
    await t.enterText(find.byType(TextField).hitTestable(), 'enjoy life');
    await settle(t);
    expect(find.text('Nothing matches.'), findsOneWidget);
    await t.tap(find.text('Also look in all the others'));
    await settle(t);
    expect(find.textContaining('Enjoy Life Forever'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('Browse holds the nameless ones, and leaves ticks out but keeps them', (t) async {
    final ark = await with3(t, phone);
    await to(t, 'Browse');
    final down = find.descendant(of: find.byType(BrowsePage), matching: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down)).first;
    await settle(t);
    expect(find.text('Typed answers 1'), findsOneWidget);
    await t.tap(find.text('Publications 3'));
    await settle(t, until: () => find.textContaining('Watchtower').evaluate().isNotEmpty);
    await t.scrollUntilVisible(find.textContaining('An Article Without a Home'), 150, scrollable: down);
    expect(find.textContaining('zzodd'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Typed answers 1'), -150, scrollable: down);
    // The counts at the top, such as 0 playlists.
    final noughts = find.text('0').evaluate().length;
    await t.tap(find.text('Typed answers 1'));
    await settle(t);
    expect((find.text('Typed words').evaluate().length, find.text('0').evaluate().length), (1, noughts));
    expect([for (final a in ark.study.answers[303]!) a.text], ['0', '1']);
    expect(t.takeException(), isNull);
  });
}
