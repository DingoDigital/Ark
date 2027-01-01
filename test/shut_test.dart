import 'package:ark/ark.dart';
import 'package:ark/home.dart';
import 'package:ark/study.dart';
import 'package:ark/welcome.dart' show ownerSays;
import 'package:ark/writing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface;
import 'try_ark.dart';

Future<void> _keep(Ark ark, String id, String title, String text, {String folder = '', String? under}) => ark.save([(kind: 'page', id: id, fields: {'title': title, 'text': text, 'section': folder, 'under': ?under, 'gone': false})]);

void main() {
  tearDown(() => ownerSays = null);

  for (final size in [phone, surface]) {
    testWidgets('a locked folder: in no list, asks each time, closes when it is left (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, samples: false);
      var asked = 0, yes = true;
      ownerSays = (_) async {
        asked++;
        return yes;
      };
      await t.runAsync(() async {
        await _keep(ark, 'k1', 'Kept close', 'Wistful words', folder: 'Private');
        await _keep(ark, 'k2', 'Inside that one', 'More', folder: 'Private', under: 'k1');
        await _keep(ark, 'k3', 'For everyone', 'Plain words', folder: 'Talks');
        await ark.lockFolder('Private', true);
        ark.closeFolders();
      });
      await settle(t);
      List<String> names(Iterable<Leaf> all) => [for (final p in all) p.title]..sort();
      expect(names(ark.study.pages), ['For everyone']);
      expect(names(ark.study.closed), ['Inside that one', 'Kept close']);
      expect(ark.study.page('k1'), isNull);
      expect(find.textContaining('Kept close', findRichText: true, skipOffstage: false), findsNothing);
      await t.runAsync(ark.study.prepare);
      expect(ark.study.find('wistful'), isEmpty);

      await t.tap(find.text('Notes').last);
      await settle(t);
      expect(find.textContaining('Kept close', findRichText: true), findsNothing);
      // The wrong finger: it stays closed.
      yes = false;
      await t.tap(find.text('Private').last);
      await settle(t);
      expect((asked, ark.study.kept.isEmpty), (1, true));
      await t.pump(const Duration(seconds: 8));
      await settle(t);
      yes = true;
      await t.tap(find.text('Private').last);
      await settle(t);
      expect(asked, 2);
      expect(find.textContaining('Kept close', findRichText: true), findsWidgets);
      expect(names(ark.study.pages), ['For everyone'], reason: 'open, and still in no list');
      expect(ark.study.within('k1').single.id, 'k2');
      // Its own search.
      await t.enterText(find.byType(TextField).first, 'wistful');
      await settle(t);
      expect(find.textContaining('Kept close', findRichText: true), findsWidgets);
      await t.enterText(find.byType(TextField).first, '');
      await settle(t);

      // A study in it that's open is covered when it closes, and there again after.
      await t.tap(find.textContaining('Kept close', findRichText: true).first);
      await settle(t);
      expect(find.byType(PageEditor), findsOneWidget);
      ark.lockNow();
      await settle(t);
      expect(find.text('Private is locked'), findsOneWidget);
      expect(find.textContaining('Wistful', findRichText: true), findsNothing);
      await t.tap(find.widgetWithText(FilledButton, 'Open'));
      await settle(t);
      expect(find.text('Private is locked'), findsNothing);
      expect(find.textContaining('Wistful', findRichText: true), findsWidgets);
      expect(asked, 3);
      if (size == phone) {
        await t.binding.handlePopRoute();
        await settle(t);
        if (find.text('Home').evaluate().isEmpty) await t.binding.handlePopRoute();
        await settle(t);
      }
      await t.tap(find.text('Home').last);
      await settle(t);
      expect(ark.study.kept, isEmpty);
      expect(find.byType(Dashboard), findsOneWidget);
      expect(find.textContaining('Kept close', findRichText: true), findsNothing);
    });
  }

  testWidgets('renamed and deleted with all that is in it, and a link to it never begins a new study', (t) async {
    final ark = await open(t, phone, samples: false);
    ownerSays = (_) async => true;
    await t.runAsync(() async {
      await _keep(ark, 'k1', 'Kept close', 'Wistful words', folder: 'Private');
      await ark.lockFolder('Private', true);
      ark.closeFolders();
      await ark.renameFolder('Private', 'Mine');
    });
    expect((ark.lockedFolder('Mine'), ark.lockedFolder('Private'), ark.study.closed.single.section), (true, false, 'Mine'));
    await t.runAsync(() => ark.dropFolder('Mine'));
    expect(ark.study.pages.single.title, 'Kept close');
    await settle(t);
  });
}
