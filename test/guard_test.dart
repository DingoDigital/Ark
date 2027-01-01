import 'package:ark/jw/place.dart';
import 'package:ark/out/share.dart' show sharedPlace;
import 'package:ark/study.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, press, to;
import 'jw/made_up.dart';
import 'try_ark.dart';

Note _note(Place at, String article) => Note(id: 'a', at: at, article: article, title: '', text: 'x', changed: DateTime(2027), device: '', colour: 0);

void main() {
  test('a shared note does not name a file of his own', () {
    ownNames = const {'own-0123456789ab|0': 'Made-up letter'};
    addTearDown(() => ownNames = const {});
    expect(sharedPlace(_note(const Place(symbol: 'own-0123456789ab', issue: 0, document: 7), 'Made-up letter')), 'From a file of mine');
    expect(sharedPlace(_note(const Place(symbol: 'w', issue: 20260100, document: 8), 'An article')), startsWith('An article, '));
  });

  testWidgets('a backup from days ago: a new one is asked for before a restore', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    final ark = await open(t, phone, samples: false, native: TestNative()..inbox.add(('Made up.jwlibrary', madeUp(made: DateTime.now().subtract(const Duration(days: 2))))));
    await settle(t, until: () => find.text('Whose backup is this?').evaluate().isNotEmpty);
    await t.tap(find.textContaining('This P'));
    await settle(t, until: () => ark.study.notes.length == 4);
    await to(t, 'Settings');
    await press(t, find.text('JW Library'));
    await press(t, find.text('Make a file to restore'));
    expect(find.widgetWithText(FilledButton, 'Bring in a new one'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Nothing new since'), findsOneWidget);
  });
}
