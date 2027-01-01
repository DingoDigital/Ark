import 'package:ark/along.dart';
import 'package:ark/chapter.dart';
import 'package:ark/notes.dart';
import 'package:ark/rich.dart';
import 'package:ark/writing.dart';
import 'package:ark/ark.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface;
import 'try_ark.dart';

void main() {
  for (final size in [phone, surface]) {
    testWidgets('a study goes along to the Bible, and back to its full size (${size.width})', (t) async {
      final ark = await open(t, size, samples: false, bible: true);
      await t.runAsync(() => ark.savePage('s', title: 'Taken along', text: 'The first line'));
      await settle(t);
      await t.tap(find.text('Notes').hitTestable().last);
      await settle(t);
      await t.tap(find.text('Taken along').hitTestable().first);
      await settle(t);
      await t.tap(find.byTooltip('Write').hitTestable());
      await settle(t);
      final c = t.widget<QuillEditor>(find.byType(QuillEditor)).controller;
      c.replaceText(14, 0, ' and more', const TextSelection.collapsed(offset: 23));
      await t.pump();
      await t.tap(find.byTooltip('Take it along').hitTestable());
      await settle(t);
      final box = find.byType(AlongBox), editor = find.byType(PageEditor);
      expect(find.descendant(of: box, matching: editor), findsOneWidget);
      expect(editor, findsOneWidget, reason: 'the page it was on is gone');
      // Written on where it was, with the Bible under it.
      expect(t.widget<QuillEditor>(find.byType(QuillEditor)).controller.selection.baseOffset, 23);
      await t.tap(find.text('Bible').hitTestable().last);
      await settle(t);
      await t.tap(find.text('Ge').hitTestable().first);
      await settle(t);
      if (find.byType(ChapterPage).evaluate().isEmpty) await t.tap(find.text('3').hitTestable().first);
      await settle(t);
      expect(find.byType(ChapterPage), findsOneWidget);
      expect(editor, findsOneWidget);
      t.widget<QuillEditor>(find.byType(QuillEditor)).controller.replaceText(23, 0, ', on the way', const TextSelection.collapsed(offset: 35));
      await t.pump(const Duration(seconds: 2));
      await settle(t);
      expect(ark.study.page('s')!.plain.trim(), 'The first line and more, on the way');
      // No second one of it, and nothing in it for what a page has beside it.
      expect(find.descendant(of: box, matching: find.byTooltip('Take it along')), findsNothing);

      // Small, moved, and large again with everything in it as it was.
      final was = t.getRect(find.descendant(of: box, matching: find.byType(Material)).first);
      await t.tap(find.byTooltip('Make it small'));
      await settle(t);
      expect(editor.hitTestable(), findsNothing);
      await t.drag(find.descendant(of: box, matching: find.text('Taken along')).hitTestable(), const Offset(-60, -90));
      await settle(t);
      await t.tap(find.descendant(of: box, matching: find.text('Taken along')).hitTestable());
      await settle(t);
      expect(t.getRect(find.descendant(of: box, matching: find.byType(Material)).first), was);
      expect(t.widget<QuillEditor>(find.byType(QuillEditor)).controller.selection.baseOffset, 35);

      // Chosen in the list, it's this one that comes.
      await t.tap(find.byTooltip('Make it small'));
      await settle(t);
      await t.tap(find.text('Notes').hitTestable().last);
      await settle(t);
      await t.tap(find.text('Taken along').hitTestable().first);
      await settle(t);
      expect(editor, findsOneWidget);
      expect(editor.hitTestable(), findsOneWidget);

      await t.tap(find.byTooltip('The whole screen').hitTestable());
      await settle(t);
      expect(box, findsNothing);
      expect(editor, findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a verse goes into the study that is along, and a note can go along too', (t) async {
    final ark = await open(t, surface, samples: false, bible: true);
    await t.runAsync(() => ark.savePage('s', title: 'Taken along', text: 'Words'));
    await settle(t);
    await t.tap(find.text('Taken along').hitTestable().first);
    await settle(t);
    await t.tap(find.byTooltip('Take it along').hitTestable());
    await settle(t);
    await t.tap(find.text('Bible').hitTestable().last);
    await settle(t);
    final verse = find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('verse 2')), at = t.getRect(verse.first);
    final g = await t.startGesture(at.topLeft + const Offset(40, 14), kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 20));
    await g.moveTo(at.topLeft + const Offset(160, 14));
    await t.pump();
    await g.up();
    await settle(t);
    await t.tap(find.byTooltip('Put it in a study as a bubble').hitTestable());
    await settle(t, until: () => ark.study.page('s')!.rich.parts.whereType<Bubble>().isNotEmpty);
    expect(ark.study.page('s')!.rich.parts.whereType<Bubble>(), hasLength(1));
    await t.tap(find.descendant(of: find.byType(AlongBox), matching: find.byTooltip('Close')).hitTestable());
    await settle(t);
    expect(find.byType(AlongBox), findsNothing);

    await t.runAsync(() => ark.saveNote('n', title: 'A note', text: 'On its own', put: const Put(null)));
    await settle(t);
    await t.tap(find.text('Home').hitTestable().last);
    await settle(t);
    await t.tap(find.text('A note').hitTestable().first);
    await settle(t);
    await t.tap(find.byTooltip('Take it along').hitTestable());
    await settle(t);
    expect(find.descendant(of: find.byType(AlongBox), matching: find.byType(NotePage)), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
