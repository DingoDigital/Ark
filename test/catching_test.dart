import 'dart:convert';

import 'package:ark/catching.dart';
import 'package:ark/rich.dart';
import 'package:ark/welcome.dart';
import 'package:ark/writing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone;
import 'try_ark.dart';

final dot = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

void main() {
  testWidgets('what is shared lands in the Inbox, and is sorted from Home', (t) async {
    final ark = await open(t, phone, samples: false), phoneOf = ark.native as TestNative;
    Future<void> come(Map<String, Object?> what) async {
      phoneOf.asks = what;
      phoneOf.ready!();
      await settle(t);
    }

    // A link, with its page's name.
    await come({'what': 'share', 'title': 'A page', 'text': 'https://example.org/a'});
    expect(find.byType(CatchBox), findsOneWidget);
    expect(find.text('A page\nhttps://example.org/a'), findsOneWidget);
    // Another one meanwhile is put under it.
    await come({'what': 'share', 'title': null, 'text': 'And this'});
    await t.tap(find.text('Keep'));
    await settle(t, until: () => ark.catching.now == null);
    expect(ark.study.pages.single.section, inbox);
    expect(ark.study.pages.single.plain.trim(), 'A page\nhttps://example.org/a\n\nAnd this');
    expect(phoneOf.aways, 1);

    // A picture, with nothing written.
    phoneOf.inbox.add(('image', dot));
    await come({'what': 'pictures', 'text': null});
    expect(find.byType(CatchBox), findsOneWidget);
    await t.tap(find.text('Keep'));
    await settle(t, until: () => ark.catching.now == null);
    expect(ark.study.pages, hasLength(2));
    expect(ark.study.pages.expand((p) => p.rich.parts).whereType<Picture>(), hasLength(1));

    // Nothing written: nothing kept. Left halfway: kept.
    await come({'what': 'note'});
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(t);
    expect(find.byType(CatchBox), findsNothing);
    expect(ark.study.pages, hasLength(2));
    await come({'what': 'note'});
    await t.enterText(find.descendant(of: find.byType(CatchBox), matching: find.byType(TextField)), 'Half a thou');
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(t, until: () => ark.catching.now == null);
    expect(ark.study.pages, hasLength(3));

    await t.tap(find.text('3 things to sort'));
    await settle(t);
    expect(find.text('Half a thou').hitTestable(), findsOneWidget);

    await come({'what': 'study'});
    expect(find.byType(PageEditor), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('with the lock on it can be written, and nothing in Ark is seen', (t) async {
    final ark = await open(t, phone, samples: false);
    final phoneOf = ark.native as TestNative;
    await t.runAsync(() => ark.savePage('secret', title: 'Already there', text: 'x', section: inbox));
    await t.runAsync(() => ark.setLock(true));
    ark.lockNow();
    await settle(t);
    phoneOf.asks = {'what': 'note'};
    phoneOf.ready!();
    await settle(t);
    await t.enterText(find.descendant(of: find.byType(CatchBox), matching: find.byType(TextField)), 'Seen on the way');
    await t.pump();
    expect(find.text('Already there').hitTestable(), findsNothing);
    await t.tap(find.text('Keep'));
    await settle(t, until: () => ark.catching.now == null);
    expect(ark.study.pages, hasLength(2));
    expect(ark.locked, isTrue);
    expect(find.byType(Locked), findsOneWidget);
    // A new study has to wait until it's unlocked.
    phoneOf.asks = {'what': 'study'};
    phoneOf.ready!();
    await settle(t);
    expect(find.byType(PageEditor), findsNothing);
    ark.unlocked();
    await settle(t);
    expect(find.byType(PageEditor), findsOneWidget);
  });
}
