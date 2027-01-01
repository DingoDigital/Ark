import 'dart:async';
import 'dart:convert';

import 'package:ark/library.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

/// Ark open and nobody touching it: how often it wakes the device.
void main() {
  testWidgets('left alone it hardly wakes, and less when it cannot be seen', (t) async {
    var woke = 0;
    await runZoned(() async {
      await open(t, const Size(390, 844), bible: true);
      await settle(t);
      Future<int> hour() async {
        woke = 0;
        for (var i = 0; i < 360; i++) {
          await t.pump(const Duration(seconds: 10));
        }
        return woke;
      }

      await hour(); // what's done once after the start
      final seen = await hour();
      for (final s in const [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await hour();
      final away = await hour();
      debugPrint('## woke in an hour: $seen looked at, $away away');
      expect(seen, lessThanOrEqualTo(62));
      expect(away, lessThanOrEqualTo(2));
      for (final s in const [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await settle(t);
      expect(await hour(), lessThanOrEqualTo(62), reason: 'back, and no clock twice');
    }, zoneSpecification: ZoneSpecification(
      createTimer: (self, parent, zone, d, f) => parent.createTimer(zone, d, () {
        if (d > Duration.zero) woke++;
        f();
      }),
      createPeriodicTimer: (self, parent, zone, d, f) => parent.createPeriodicTimer(zone, d, (x) {
        woke++;
        f(x);
      }),
    ));
  });

  testWidgets('many files at once are all added, and no page opens for each', (t) async {
    final ark = await open(t, const Size(1280, 800));
    await settle(t);
    await t.runAsync(() => addMany(t.element(find.byType(Scrollable).last), ark, [
          for (var i = 0; i < 12; i++) () async => ('Made up $i.txt', utf8.encode('Some made-up words, number $i.\n\nAnd some more of them.')),
          () async => ('Broken.jwpub', utf8.encode('nothing')),
        ]));
    await settle(t);
    expect(ark.own, hasLength(12));
    expect(find.textContaining('12 files added to the Library. "Broken.jwpub" wasn\'t'), findsOneWidget);
    expect(find.text('And some more of them.'), findsNothing);
  });
}
