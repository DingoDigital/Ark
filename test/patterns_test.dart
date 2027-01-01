import 'package:ark/parts.dart';
import 'package:ark/patterns.dart';
import 'package:ark/rich.dart';
import 'package:ark/talk.dart' show pointsOf;
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface, to;
import 'try_ark.dart';

void main() {
  for (final size in [phone, surface]) {
    testWidgets('a new study starts from a pattern, and one of his own is a pattern (${size.width})', (t) async {
      final ark = await open(t, size, samples: false);
      QuillController writer() => t.widget<QuillEditor>(find.byType(QuillEditor)).controller;
      Finder chip(String n) => find.widgetWithText(Pill, n);
      Future<void> begin() async {
        await to(t, 'Notes');
        await t.tap((find.text('New study').hitTestable().evaluate().isEmpty ? find.byTooltip('New study') : find.text('New study')).hitTestable().first);
        await settle(t);
      }

      await begin();
      // Looked at one after the other: each in the place of the last, and nothing is kept.
      await t.ensureVisible(chip('Personal study'));
      await settle(t);
      await t.tap(chip('Personal study'));
      await settle(t);
      await t.ensureVisible(chip('Talk'));
      await settle(t);
      await t.tap(chip('Talk'));
      await settle(t);
      expect(writer().document.toPlainText(), startsWith('Introduction (1 min)\n\nFirst point (4 min)'));
      expect(writer().document.toPlainText(), isNot(contains('What I found')));
      expect(t.widget<Pill>(chip('Talk')).on, isTrue);
      await t.pump(const Duration(seconds: 2));
      await settle(t);
      expect(ark.study.pages, isEmpty);

      // Writing goes on right under the first heading, and the patterns are gone.
      final c = writer();
      c.replaceText(c.selection.baseOffset, 0, 'A question', null);
      await t.pump(const Duration(seconds: 2));
      await settle(t, until: () => ark.study.pages.isNotEmpty);
      expect(chip('Blank'), findsNothing);
      final page = ark.study.pages.single, points = pointsOf(page.rich);
      expect((points.first.name, points.first.minutes), ('Introduction', 1));
      expect(points.first.rich.text, contains('A question'));
      expect(points.fold(0.0, (n, p) => n + p.minutes!), 10);

      // Any study is a pattern: its headings, without what's written under them.
      await t.tap(find.byIcon(Icons.more_horiz_rounded).hitTestable().last);
      await settle(t);
      await t.tap(find.text('Make a pattern of this'));
      await settle(t);
      await t.enterText(find.byType(TextField).hitTestable().last, 'My talk');
      await t.tap(find.text('Make it'));
      await settle(t, until: () => patternsOf(ark).any((p) => p.own));
      expect(patternsOf(ark).last.rich.text, isNot(contains('A question')));
      await t.binding.handlePopRoute();
      await settle(t);
      await begin();
      await t.ensureVisible(chip('My talk'));
      await settle(t);
      await t.tap(chip('My talk'));
      await settle(t);
      expect(writer().document.toPlainText(), startsWith('Introduction (1 min)\n\nFirst point'));
      await t.longPress(chip('My talk'));
      await settle(t);
      await t.tap(find.text('Delete this pattern'));
      await settle(t, until: () => !patternsOf(ark).any((p) => p.own));
      expect(chip('My talk'), findsNothing);
      await t.ensureVisible(chip('Blank'));
      await settle(t);
      await t.tap(chip('Blank'));
      await settle(t);
      expect(writer().document.toPlainText(), '\n');
      expect(t.takeException(), isNull);
    });
  }

  test('only the headings, and the times in them', () {
    final r = Rich.ops([{'insert': 'Opening'}, {'insert': '\n', 'attributes': {'header': 1}}, {'insert': 'Words.\nFirst point (3 min)\nMore words\n'}]);
    expect(bones(r).lines.map((l) => l.words), ['Opening', '', 'First point (3 min)', '']);
  });
}
