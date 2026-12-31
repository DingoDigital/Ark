import 'package:ark/study.dart';
import 'package:ark/ark.dart';
import 'package:ark/go.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

void main() {
  testWidgets('a verse knows every note and study that mentions it', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false, bible: true);
    await t.runAsync(() async {
      await ark.saveNote('here', title: 'On the verse', text: 'As Romans 12:2 says', put: Put(Place.verse(45, 12), block: [2, 2]));
      await ark.saveNote('other', title: 'Made-up thought', text: 'Like Rom. 12:1-3, this is a change', put: Put(Place.verse(40, 6), block: [2, 33]));
      await ark.savePage('long', title: 'A whole chapter', text: 'Read Romans 12:1-21.\n');
    });
    String all(int v) => ark.study.elsewhereOn(45, 12, v).map((o) => switch (o) { final Note n => n.title, final Leaf p => p.title, _ => '' }).join(', ');
    final at = ark.mentions(45, 12);
    expect(at.keys.toSet(), {1, 2, 3}, reason: 'a whole chapter only shows at its first verse, or where something else does');
    expect(all(1), 'Made-up thought, A whole chapter');
    expect(all(2), 'Made-up thought, A whole chapter', reason: 'what hangs on the verse isn\'t elsewhere');
    expect(all(9), 'A whole chapter');

    Go.of(t.element(find.byType(Scaffold).last)).verse(45, 12);
    await settle(t);
    expect(find.widgetWithText(Pill, 'Mentioned in 2 places'), findsWidgets);
    await t.ensureVisible(find.widgetWithText(Pill, 'Mentioned in 2 places').at(1));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(Pill, 'Mentioned in 2 places').at(1));
    await settle(t);
    expect(find.text('Romans 12:2'), findsWidgets);
    expect(find.textContaining('On this verse'), findsOneWidget);
    await t.tap(find.text('Made-up thought').last);
    await settle(t);
    expect(t.takeException(), isNull);

    // It goes along with what's changed.
    await t.runAsync(() => ark.saveNote('other', text: 'Now nothing'));
    ark.mentions(45, 12);
    expect(all(2), 'A whole chapter');
  });

  testWidgets('a long shelf of notes is read beside the screen', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false);
    await t.runAsync(() async {
      for (var i = 0; i < 60; i++) {
        await ark.saveNote('n$i', title: 'Note $i', text: 'See Romans 12:2', put: const Put(null));
      }
      expect(ark.mentions(45, 12), isEmpty);
      for (var i = 0; i < 100 && ark.mentions(45, 12).isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
    });
    expect(ark.mentions(45, 12)[2], hasLength(60));
  });
}
