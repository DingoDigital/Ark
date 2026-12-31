import 'dart:convert';

import 'package:ark/ark.dart';
import 'package:ark/main.dart' as app;
import 'package:ark/native.dart';
import 'package:ark/out/given.dart';
import 'package:ark/out/pdf.dart';
import 'package:ark/reader/pdf.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/jw/made_up.dart';

/// What only a real system can tell: whether the parts that aren't Dart are
/// there and answer. Run by the iPhone build, in a simulator.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const native = Native();

  // Each keeps its key, and the iPhone's key store outlives the app: the build deletes Ark after this, puts it in again, and
  // it has to open with that key (docs/IPHONE.md).
  testWidgets('Ark starts, makes its vault and keeps the key', (t) async {
    Future<void> until(Finder f) async {
      for (var i = 0; i < 150 && f.hitTestable().evaluate().isEmpty; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(f.hitTestable(), findsWidgets);
    }

    app.main(const []);
    await until(find.text('Start here'));
    await t.tap(find.text('Start here'));
    await until(find.text('Bring in your JW Library notes'));
    expect(jsonDecode((await const KeyPlace().read())!), allOf(contains('secret'), contains('device')));
  });

  testWidgets('a backup of JW Library is read (SQLite)', (t) async {
    expect((await Ark.look(madeUp())).name, 'Test phone');
  });

  testWidgets('a PDF is written, read and drawn (PDFium)', (t) async {
    final made = await asPdf(const Given('Made up', [GLine([Bit('Some words on a page.')])]));
    final pages = PdfPages(made);
    expect(await pages.titles(), hasLength(1));
    final words = await pages.article(1, 0);
    expect([for (final b in words.blocks) b.text].join(' '), contains('words on a page'));
    final picture = await pages.picture(0, 200);
    expect(picture.width, 200);
    picture.dispose();
    await pages.close();
  });

  testWidgets('the device answers', (t) async {
    expect(await native.zone(), isNotEmpty);
    expect(await native.incoming(), isNull);
    expect((await native.rate())!.best, greaterThanOrEqualTo(60));
    await native.awake(true);
    await native.awake(false);
    await native.private(true);
    await native.private(false);
    final soon = DateTime.now().add(const Duration(days: 1));
    await native.remind([(when: soon, title: 'Made up', text: 'Made up')]);
    await native.remind(const []);
    expect(await native.wasReminded(), isFalse);
  });
}
