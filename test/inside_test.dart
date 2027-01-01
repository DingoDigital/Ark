import 'dart:io';
import 'dart:typed_data';

import 'package:ark/find_page.dart';
import 'package:ark/inside.dart';
import 'package:ark/rich.dart';
import 'package:ark/vault/keys.dart';
import 'package:ark/vault/sync.dart';
import 'package:ark/vault/vault.dart';
import 'package:ark/writing.dart' show PageEditor, Tools;
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show ChangeSource, QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'app_test.dart' show phone, press, surface, to, write;
import 'try_ark.dart';
import 'vault/sync_test.dart' show TestBox;

Uint8List madeUpPicture([int w = 320, int h = 200]) {
  final p = img.Image(width: w, height: h);
  for (final x in p) {
    x.setRgb(200 - x.y * 120 ~/ h, 120 + x.x * 100 ~/ w, 190);
  }
  return img.encodeJpg(p);
}

void main() {
  test('pictures, tables and studies keep a line of their own, there and back', () {
    const table = TablePart([['Who', 'Where'], ['Paul', 'Rom 1:7']]);
    final r = Rich.ops([
      {'insert': 'Before'}, {'insert': const Picture('abc', 40, 20, caption: 'A made-up map').op}, {'insert': '\nAfter\n'}, //
      {'insert': table.op}, {'insert': '\n'}, {'insert': const ScrollPart('x').op}, {'insert': '\nEnd\n'},
    ]);
    expect(r.lines.map((l) => l.part?.op.keys.first ?? l.words), ['Before', 'picture', 'After', 'table', 'scroll', 'End']);
    expect(r.text, 'Before\nA made-up map\nAfter\nWho, Where; Paul, Rom 1:7\n\nEnd');
    expect(Rich.parse(r.kept)!.kept, r.kept);
    expect(r.isPlain, isFalse);
    // What's spoiled, or pasted from elsewhere, is left out.
    expect(Rich.ops([{'insert': {'image': 'x'}}, {'insert': {'table': '{"rows":[]}'}}, {'insert': 'Words\n'}]).text, 'Words');
    // What a newer Ark made stays as it came, on a line of its own or among the words.
    const newer = [{'insert': 'One '}, {'insert': {'map': '{"x":1}'}}, {'insert': ' two\n'}, {'insert': {'chart': 'y'}}, {'insert': '\n'}, {'insert': 'End'}, {'insert': '\n'}];
    expect(Rich.ops(newer).text, 'One  two\n\nEnd');
    expect(Rich.ops([for (final o in Rich.ops(newer).ops) o]).ops, Rich.ops(newer).ops);
    expect([for (final o in Rich.ops(newer).ops) if (o['insert'] is Map) o['insert']], [{'map': '{"x":1}'}, {'chart': 'y'}]);
    // Also when the words around it were changed in JW Library.
    expect(Rich.on('One more  two\n\nEnd', Rich.ops(newer).kept).rich.ops.take(3), [{'insert': 'One more '}, {'insert': {'map': '{"x":1}'}}, {'insert': ' two'}]);
    expect(Rich.on('All other words here\n\nEnd', Rich.ops(newer).kept).rich.kept, contains('map'));
    expect(Rich.on('Two', Rich.ops([{'insert': 'Two words '}, {'insert': const Pin('s').op}, {'insert': '\n'}]).kept).rich.kept, contains('pin'));
    expect(Rich.on('One  two\n\nEnd, and more', Rich.ops(newer).kept).rich.kept, allOf(contains('chart'), contains('map')));
  });

  for (final size in [phone, surface]) {
    testWidgets('a study with a picture, a table and a study in it (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, samples: false, native: TestNative()..picture = madeUpPicture());
      Future<void> add(String what) async {
        await t.tap(find.byTooltip('Put something in'));
        await settle(t);
        await t.ensureVisible(find.text(what).last);
        await settle(t);
        await t.tap(find.text(what).last);
        await settle(t);
      }

      await press(t, find.text('New study'));
      await t.enterText(find.widgetWithText(TextField, 'Title'), 'Journeys');
      await write(t, 'First words');
      final c = t.widget<QuillEditor>(find.byType(QuillEditor).last).controller;
      c.updateSelection(const TextSelection.collapsed(offset: 11), ChangeSource.local);
      await add('Picture');
      await settle(t, until: () => find.byType(PartView).evaluate().isNotEmpty);
      await add('Table');
      await t.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)).first, 'Who');
      await t.tap(find.text('Add a row'));
      await settle(t);
      // Back asks first, once there's something in it.
      await t.binding.handlePopRoute();
      await settle(t);
      await t.tap(find.text('Go on typing'));
      await settle(t);
      expect(find.descendant(of: find.byType(Dialog), matching: find.text('Who')), findsOneWidget);
      await t.tap(find.text('Done'));
      await settle(t);
      // A study in a study isn't offered any more; those from before still work.
      await t.tap(find.byTooltip('Put something in'));
      await settle(t);
      expect((find.text('Study').evaluate().length, find.text('Note').evaluate().length), (0, 1));
      await t.pump(const Duration(seconds: 2));
      await settle(t);
      await t.runAsync(() => ark.savePage('sub', title: 'The second journey', text: 'More words', section: '', under: ark.study.pages.single.id));
      await settle(t);
      insertPart(c, const ScrollPart('sub'));
      await settle(t);
      expect(find.widgetWithText(ScrollLink, 'The second journey'), findsOneWidget);
      await t.binding.handlePopRoute();
      await settle(t);

      final top = ark.study.pages.firstWhere((p) => p.title == 'Journeys'), sub = ark.study.within(top.id).single;
      expect(sub.title, 'The second journey');
      final parts = [for (final l in top.rich.lines) ?l.part];
      expect(parts.map((p) => p.op.keys.first), ['picture', 'table', 'scroll']);
      expect((parts[1] as TablePart).rows, [['Who', '', ''], for (var i = 0; i < 3; i++) ['', '', '']]);
      expect((parts[0] as Picture).w, 320);

      // In the list it's in its scroll, and found when looked for.
      await to(t, 'Notes');
      expect(find.text('1 study in it'), findsOneWidget);
      expect(find.text('The second journey'), findsNothing);
      await t.enterText(find.byType(TextField).first, 'second');
      await settle(t);
      expect(find.text('In Journeys'), findsOneWidget);

      // Deleted, it leaves a line that brings it back; the other way round it stays.
      await t.runAsync(() => ark.delete('page', top.id));
      expect(ark.study.above(ark.study.page(sub.id)!), isNull);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a big picture is made small, and goes to the other devices once', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.runAsync(() async {
      final p = await ark.addPicture(madeUpPicture(4000, 1000));
      expect((p.w, p.h), (1800, 450));
      await expectLater(ark.addPicture(Uint8List.fromList([1, 2, 3])), throwsA(anything));
      await ark.savePage('s', title: 'With a picture', rich: Rich([RichLine([], const {}, part: p)]).kept, text: '');

      final box = TestBox(), secret = Secret.parse(ark.recoveryKey)!;
      await Sync(ark.vault, box, secret).round();
      final posted = box.box.length;
      await Sync(ark.vault, box, secret).round();
      expect(box.box.length, posted);
      final dir = Directory.systemTemp.createTempSync('ark'), other = await Vault.open('${dir.path}/other', secret, device: 'other');
      final r = await Sync(other, box, secret).round();
      expect((r.files, r.unreadable, r.disagree), (1, 0, false));
      expect(await other.file(p.file), await ark.picture(p.file));
      await other.close();
      dir.deleteSync(recursive: true);
    });
  });

  testWidgets('search finds verses too, and opens a scripture that is typed', (t) async {
    final ark = await open(t, phone, bible: true);
    await to(t, 'Notes');
    await t.enterText(find.byType(TextField).first, 'made-up words');
    await settle(t, until: () => find.text('In the Bible').evaluate().isNotEmpty);
    await t.tap(find.text('Show all'));
    await settle(t, until: () => find.byType(FindPage).evaluate().isNotEmpty);
    expect(find.text('In the Bible').hitTestable(), findsNothing);
    expect(find.text('Genesis 1:1'), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    // The Bible has a search of its own.
    await to(t, 'Bible');
    await t.tap(find.byTooltip('Search').hitTestable());
    await settle(t);
    await t.enterText(find.byType(TextField).hitTestable(), 'rom 12:2');
    await settle(t);
    await t.tap(find.text('Open Romans 12:2'));
    await settle(t);
    expect(find.text('Romans 12'), findsOneWidget);
    expect(ark.bible, isNotNull);
  });

  testWidgets('the buttons go up with the page, then come down and stay', (t) async {
    final ark = await open(t, phone, samples: false);
    await t.runAsync(() => ark.choose('tools below', false));
    await t.runAsync(() => ark.savePage('long', title: 'Long', text: List.generate(80, (i) => 'Line $i').join('\n')));
    final sheet = GlobalKey();
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(key: sheet, ark: ark, page: ark.study.page('long'))));
    await settle(t);
    final page = find.descendant(of: find.byKey(sheet), matching: find.byType(CustomScrollView)), bar = find.descendant(of: find.byKey(sheet), matching: find.byType(Tools));
    final top = t.getTopLeft(page).dy;
    double seen() => t.widget<Opacity>(find.ancestor(of: bar, matching: find.byType(Opacity)).first).opacity;
    // Only reading: it isn't there, and stays away.
    final away = find.ancestor(of: bar, matching: find.byWidgetPredicate((w) => w is Opacity && w.opacity == 0));
    expect(away, findsWidgets);
    await t.drag(page, const Offset(0, -400));
    await settle(t);
    expect(away, findsWidgets);
    // Writing: it fades down, and is there to use.
    await t.tap(find.byTooltip('Write').hitTestable());
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(seen(), inExclusiveRange(0, 1));
    await settle(t);
    await t.drag(page, const Offset(0, -300));
    await settle(t);
    expect((seen(), t.getTopLeft(bar).dy), (1, top));
    expect(find.byTooltip('Bold').hitTestable(), findsOneWidget);
    // All the way up it's at home again, without a jump on the way.
    final c = t.state<ScrollableState>(find.descendant(of: page, matching: find.byType(Scrollable)).first).position;
    for (var o = 60.0; o >= 0; o -= 10) {
      c.jumpTo(o);
      await t.pump(const Duration(milliseconds: 16));
      expect((seen(), t.getTopLeft(bar).dy), (1, top), reason: '$o');
    }
    await settle(t);
    c.jumpTo(20);
    await t.pump();
    expect(t.getTopLeft(bar).dy, top - 20);
    expect(t.takeException(), isNull);
  });
}
