import 'package:ark/go.dart' hide Tab;
import 'package:ark/home.dart';
import 'package:ark/rich.dart';
import 'package:ark/writing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show QuillEditor;
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface;
import 'try_ark.dart';

Rich made(String first, {bool done = false}) => Rich.ops([
      {'insert': first}, {'insert': '\n', 'attributes': {'list': done ? 'asked' : 'ask'}}, //
      {'insert': 'It was the early rain.\n\nSomething else.\n'},
    ]);

void main() {
  test('a question keeps its sign when its words change elsewhere, and its answer stands under it', () {
    final r = made('What was the rain in James 5:7?');
    expect(r.text.split('\n').first, 'What was the rain in James 5:7?');
    final on = Rich.on(r.text.replaceFirst('rain', 'late rain'), r.kept);
    expect(on.changed, isTrue);
    expect(on.rich.lines.first.block['list'], 'ask');
  });

  for (final size in [phone, surface]) {
    testWidgets('what\'s to look up stands on Home, is answered and opened (${size.width.toInt()})', (t) async {
      final ark = await open(t, size);
      await t.runAsync(() async {
        final a = made('What was the rain in James 5:7?'), b = made('Who was Apollos?', done: true);
        await ark.saveNote('qa', title: 'Waiting', text: a.text, rich: a.kept);
        await ark.savePage('qb', title: 'Corinth', text: b.text, rich: b.kept);
      });
      await settle(t);
      expect([for (final a in ark.study.asks) (a.words, a.done, a.answer?.text.trim())], [('What was the rain in James 5:7?', false, 'It was the early rain.'), ('Who was Apollos?', true, 'It was the early rain.')]);
      await t.ensureVisible(find.text('1 thing to look up'));
      await settle(t);
      await t.tap(find.text('1 thing to look up'));
      await settle(t);
      expect(find.text('Answered'), findsOneWidget);
      await t.tap(find.byTooltip('Answered').first);
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await settle(t);
      expect(ark.study.asks.every((a) => a.done), isTrue);
      await t.tap(find.text('Corinth'));
      await settle(t);
      expect(find.byType(PageEditor), findsOneWidget);
    });

    testWidgets('a line becomes a question in the bar, and Enter leaves room for the answer (${size.width.toInt()})', (t) async {
      final ark = await open(t, size);
      Go.of(t.element(find.byType(Dashboard))).page(null);
      await settle(t);
      final c = t.widget<QuillEditor>(find.byType(QuillEditor)).controller;
      c.replaceText(0, 0, 'Why?', const TextSelection.collapsed(offset: 4));
      await settle(t);
      await t.ensureVisible(find.byTooltip('To look up'));
      await settle(t);
      await t.tap(find.byTooltip('To look up'));
      await settle(t);
      c.replaceText(4, 0, '\n', const TextSelection.collapsed(offset: 5));
      c.replaceText(5, 0, 'Because.', const TextSelection.collapsed(offset: 13));
      await t.pump(const Duration(seconds: 3));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await settle(t);
      final a = ark.study.asks.single;
      expect((a.words, a.answer?.text.trim(), a.done), ('Why?', 'Because.', false));
    });
  }
}
