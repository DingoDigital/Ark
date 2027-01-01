import 'package:ark/writing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

void main() {
  for (final size in const [Size(390, 844), Size(1280, 800), Size(844, 390)]) {
    testWidgets('the buttons are only there while writing, and the words stay where they are (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, samples: false);
      await t.runAsync(() => ark.savePage('p', title: 'Made up', text: 'Some made-up words\nand more of them'));
      t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('p')))).ignore();
      await settle(t);
      final bold = find.byTooltip('Bold').hitTestable(), words = find.text('Made up');
      double shown() => [for (final o in t.widgetList<Opacity>(find.ancestor(of: find.byType(Tools, skipOffstage: false), matching: find.byType(Opacity, skipOffstage: false)))) o.opacity].fold(1.0, (a, b) => a * b);
      expect(bold, findsNothing);
      expect(find.byType(Tools).evaluate().isEmpty || shown() == 0, isTrue);
      final at = t.getTopLeft(words.first).dy;
      await t.tap(find.byTooltip('Write').hitTestable());
      await t.pump();
      await t.pump(const Duration(milliseconds: 90));
      expect(shown(), inExclusiveRange(.02, .98), reason: 'on its way in');
      await settle(t);
      expect(bold, findsOneWidget);
      expect(shown(), 1);
      expect(t.getTopLeft(words.first).dy, closeTo(at, 3));
      await t.tap(find.byTooltip('Read').hitTestable());
      await t.pump();
      await t.pump(const Duration(milliseconds: 90));
      expect(shown(), inExclusiveRange(.02, .98), reason: 'on its way out');
      await settle(t);
      expect(bold, findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
