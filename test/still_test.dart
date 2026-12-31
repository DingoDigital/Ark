import 'dart:io';
import 'dart:math';

import 'package:ark/ark.dart';
import 'package:ark/go.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/notes.dart' show NotePage;
import 'package:ark/passages.dart';
import 'package:ark/rich.dart';
import 'package:ark/writing.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface, to;
import 'try_ark.dart';

/// Where each word stands on the screen, and how it looks.
Map<String, (Rect, TextStyle)> words(WidgetTester t) {
  final out = <String, (Rect, TextStyle)>{};
  void put(InlineSpan span, List<TextBox> Function(TextSelection) boxes, RenderBox on) {
    void go(InlineSpan s, TextStyle above, List<(String, TextStyle)> to) {
      if (s is! TextSpan) return to.add(('\uFFFC', above));
      final now = above.merge(s.style);
      if (s.text case final x?) to.add((x, now));
      for (final c in s.children ?? const <InlineSpan>[]) {
        go(c, now, to);
      }
    }

    final all = <(String, TextStyle)>[];
    go(span, const TextStyle(), all);
    for (final m in RegExp(r'[A-Za-z0-9:]{3,}').allMatches(all.map((x) => x.$1).join())) {
      final b = boxes(TextSelection(baseOffset: m.start, extentOffset: m.end)).firstOrNull;
      if (b == null) continue;
      var at = 0;
      final style = all.firstWhere((x) => (at += x.$1.length) > m.start).$2;
      out[m[0]!] = (on.localToGlobal(Offset(b.left, b.top)) & Size(b.right - b.left, b.bottom - b.top), style);
    }
  }

  void look(RenderObject o) {
    if (o is RenderParagraph && o.attached && o.hasSize) put(o.text, o.getBoxesForSelection, o);
    if (o is RenderEditable && o.attached && o.hasSize) put(o.text!, o.getBoxesForSelection, o);
    o.visitChildren(look);
  }

  look(t.binding.rootElement!.renderObject!);
  return out;
}

/// What can be seen of a style.
Object seen(TextStyle s) => (s.fontFamily, s.fontSize?.toStringAsFixed(2), s.fontWeight ?? FontWeight.w400, s.fontStyle ?? FontStyle.normal, s.color, s.letterSpacing ?? 0, s.height, s.decoration ?? TextDecoration.none, (s.decoration ?? TextDecoration.none) == TextDecoration.none ? null : s.decorationColor);

void main() {
  setUpAll(() async {
    final sdk = File(Platform.resolvedExecutable).parent.path.split('/bin/cache').first;
    for (final (family, files) in [
      ('Gentium Book Plus', Directory('fonts').listSync().where((f) => f.path.contains('Gentium') && f.path.endsWith('.ttf')).map((f) => f.path)),
      ('Noto Sans', Directory('fonts').listSync().where((f) => f.path.contains('NotoSans') && f.path.endsWith('.ttf')).map((f) => f.path)),
      ('Nunito', Directory('fonts').listSync().where((f) => f.path.contains('Nunito') && f.path.endsWith('.ttf')).map((f) => f.path)),
      ('MaterialIcons', ['$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']),
    ]) {
      final l = FontLoader(family);
      for (final f in files) {
        l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
      }
      await l.load();
    }
  });

  for (final size in [phone, surface]) {
    testWidgets('a note between the verses stays exactly where it is when it is written in (${size.width.toInt()})', (t) async {
      final ark = await open(t, size, samples: false, bible: true);
      final r = Rich.ops(const [
        {'insert': 'Alpha beta gamma delta epsilon zeta theta iota kappa lambda omicron sigma upsilon, Rom 12:2 and omega\n'},
        {'insert': 'Firstly'}, {'insert': '\n', 'attributes': {'list': 'bullet'}},
        {'insert': 'Ticked'}, {'insert': '\n', 'attributes': {'list': 'unchecked'}},
        {'insert': 'Finished'}, {'insert': '\n', 'attributes': {'list': 'checked'}},
        {'insert': 'Countme'}, {'insert': '\n', 'attributes': {'list': 'ordered'}},
        {'insert': 'Headline'}, {'insert': '\n', 'attributes': {'header': 2}},
        {'insert': 'Cited line'}, {'insert': '\n', 'attributes': {'blockquote': true}},
        {'insert': 'Boldly', 'attributes': {'bold': true}}, {'insert': ' closing\n'},
      ]);
      await t.runAsync(() => ark.saveNote('n', title: 'Heading of this particular note which goes over two lines', text: r.text, rich: r.kept, colour: 3, put: const Put(Place.verse(45, 12), block: [2, 2])));
      await to(t, 'Bible');
      Go.of(t.element(find.text('Ro').first)).verse(45, 12, 2);
      await settle(t);
      await Scrollable.ensureVisible(t.element(find.textContaining('Alpha beta', findRichText: true).first), alignment: .4);
      await t.pumpAndSettle();
      if (find.bySemanticsLabel('Show the whole note').evaluate().isNotEmpty) {
        await t.tap(find.bySemanticsLabel('Show the whole note'));
        await settle(t);
      }
      const all = ['Heading', 'particular', 'lines', 'Alpha', 'epsilon', 'sigma', 'Rom', 'omega', 'Firstly', 'Ticked', 'Finished', 'Countme', 'Headline', 'Cited', 'Boldly', 'closing'];
      final was = words(t), spot = was['sigma']!.$1;
      await t.tapAt(spot.centerLeft + const Offset(2, 0));
      await settle(t);
      final now = words(t);
      for (final w in all) {
        final (a, s) = was[w]!;
        final (b, u) = now[w]!;
        // The box of a letter in a title field ends at the field, so its height says nothing.
        expect((b.topLeft - a.topLeft).distance, lessThan(w == 'lines' ? 1 : .3), reason: w);
        expect((b.width - a.width).abs(), lessThan(.1), reason: w);
        expect(seen(u), seen(s), reason: w);
      }
      // And the cursor is right where it was tapped.
      final c = t.widget<SheetField>(find.byType(SheetField)).sheet.control;
      expect(c.selection.baseOffset, c.document.toPlainText().indexOf('sigma'));
    });
  }

  // From reading to writing on a page of its own: a long text with all sorts in it,
  // empty lines too, scrolled down, on a real phone's screen, with other letters.
  for (final (name, wide, dpr, text, face, letters) in const [('pixel', 412.0, 2.625, 1.0, '', 1.0), ('pixelbig', 412.0, 2.625, 1.15, '', 1.0), ('pixel130', 412.0, 2.625, 1.3, '', 1.0), ('nunito', 412.0, 2.625, 1.0, 'Nunito', 1.0), ('noto', 412.0, 2.625, 1.0, 'Noto Sans', 1.0), ('letters', 412.0, 2.625, 1.0, '', 1.1), ('pro', 448.0, 3.0, 1.0, '', 1.0)]) {
    final size = Size(wide, 915);
    for (final quoted in [name == 'pixel']) {
      testWidgets('a word tapped while reading a note gets the cursor, and nothing jumps ($name)', (t) async {
        final ark = await open(t, size, text: text, samples: false, bible: true);
        t.view.devicePixelRatio = dpr; t.view.physicalSize = size * dpr; t.view.padding = FakeViewPadding(top: 40 * dpr, bottom: 48 * dpr); t.view.viewPadding = t.view.padding;
        await t.runAsync(() async { if (face.isNotEmpty) await ark.choose('note face', face); await ark.choose('note size', letters); });
        final r = Rich.ops([
          for (var i = 0; i < 7; i++) ...[
            {'insert': 'Alpha$i beta$i gamma$i delta$i epsilon$i zeta$i theta$i iota$i, Rom 12:2 and omega$i\n'},
            {'insert': 'Firstly$i'}, const {'insert': '\n', 'attributes': {'list': 'bullet'}},
            {'insert': 'Headline$i'}, const {'insert': '\n', 'attributes': {'header': 2}},
            {'insert': 'Cited$i line'}, const {'insert': '\n', 'attributes': {'blockquote': true}},
            const {'insert': '\n'},
          ],
        ]);
        const put = Put(Place.verse(45, 12), block: [2, 2]);
        await t.runAsync(() async {
          final m = quoted ? await ark.highlight(put, [[2, 2, 0, 4]], 1) : null;
          await ark.saveNote('n', title: 'Heading of this particular note', text: r.text, rich: r.kept, mark: m, colour: 1, put: m == null ? put : put.on(m, 1));
        });
        await to(t, 'Notes');
        await t.tap(find.textContaining('Heading of').hitTestable().first);
        await settle(t);
        expect(find.byType(SheetField), findsNothing);
        await t.drag(find.byType(CustomScrollView).hitTestable().last, const Offset(0, -260));
        await t.pumpAndSettle();
        double view() => t.view.physicalSize.height / t.view.devicePixelRatio;
        final seen = words(t), low = seen.entries.where((e) => e.key.startsWith('theta') && e.value.$1.bottom < view() - 110 && e.value.$1.top > 120).last, was = low.value.$1;
        await t.tapAt(was.center);
        await t.pump();
        for (var i = 0; i < 4; i++) {
          await t.pump(const Duration(milliseconds: 16));
          expect((words(t)[low.key]!.$1.top - was.top).abs(), lessThan(1), reason: 'frame $i');
        }
        final s = t.widget<SheetField>(find.byType(SheetField)).sheet, at = s.control.document.toPlainText().indexOf(low.key);
        expect(s.control.selection.baseOffset, inInclusiveRange(at, at + low.key.length));
        var last = was.top;
        var going = 0;
        {
          for (var k = 0; k <= 320; k += 16) {
            // Said in two goes, as a phone can.
            t.view.viewInsets = FakeViewPadding(bottom: k * dpr); t.view.padding = FakeViewPadding(top: 40 * dpr, bottom: max(0.0, 48.0 - k) * dpr);
            await t.pump(const Duration(milliseconds: 8));
            final now = words(t)[low.key]!.$1.top;
            expect(now, lessThanOrEqualTo(last + .6), reason: 'only up, at $k');
            expect(last - now, lessThan(17), reason: 'no faster than the keyboard, at $k');
            if (last - now > .6) going++;
            if (going > 1) expect(last - now, closeTo(16, .6), reason: 'evenly, at $k');
            last = now;
          }
        }
        await t.pumpAndSettle();
        expect(words(t)[low.key]!.$1.top, closeTo(last, 1));
        expect(s.control.selection.baseOffset, inInclusiveRange(at, at + low.key.length));
        expect(t.takeException(), isNull);
      });
    }
  }


  testWidgets('the keyboard comes up without a jump, and the page goes up while lines are typed', (t) async {
    final ark = await open(t, phone, samples: false, bible: true);
    await t.runAsync(() => ark.saveNote('n', title: 'Mine', text: 'Alpha beta\ngamma', put: Put(const Place.verse(45, 12), block: [2, 9])));
    await to(t, 'Bible');
    Go.of(t.element(find.text('Ro').first)).verse(45, 12, 9);
    await settle(t);
    Finder words(String s) => find.textContaining(s, findRichText: true);
    // Far down the screen, where the keyboard will be.
    await Scrollable.ensureVisible(t.element(words('gamma').first), alignment: .85);
    await t.pumpAndSettle();
    final at = t.getRect(words('gamma').first), head = t.getRect(find.byType(AppBar));
    expect(at.top, greaterThan(500));
    await t.tapAt(at.centerLeft + const Offset(3, 0));
    await t.pump();
    await t.pump();
    double caret() {
      final s = t.widget<SheetField>(find.byType(SheetField)).sheet, e = s.editor.currentState!.renderEditor;
      return e.localToGlobal(e.getLocalRectForCaret(TextPosition(offset: s.control.selection.extentOffset)).bottomLeft).dy;
    }

    final start = caret();
    var last = start;
    for (var k = 0; k <= 320; k += 16) {
      t.view.viewInsets = FakeViewPadding(bottom: k.toDouble() * t.view.devicePixelRatio);
      await t.pump(const Duration(milliseconds: 8));
      final now = caret(), edge = phone.height - k;
      expect(now, lessThan(edge - 30), reason: 'covered at $k');
      expect(now, lessThanOrEqualTo(last + .6), reason: 'only up, at $k');
      expect(last - now, lessThan(17), reason: 'no faster than the keyboard, at $k');
      last = now;
    }
    await t.pumpAndSettle();
    expect(caret(), closeTo(last, 1));
    expect(last, lessThan(start - 100));
    // The bar on top made room, and the words stayed.
    expect(find.byType(AppBar).hitTestable(), findsNothing);
    expect(t.getRect(find.byType(Passages)).top, lessThan(head.bottom - 40));

    final q = t.widget<SheetField>(find.byType(SheetField)).sheet.control;
    for (var i = 0; i < 30; i++) {
      final end = q.document.length - 1;
      q.replaceText(end, 0, '\nmore', TextSelection.collapsed(offset: end + 5));
      await t.pumpAndSettle();
      expect(caret(), inInclusiveRange(60, phone.height - 320 - Tools.height - 40), reason: 'line $i');
    }
    // Closed, the bar is back and nothing's lost.
    t.view.viewInsets = FakeViewPadding.zero;
    await t.tap(find.byTooltip('Close').hitTestable());
    await settle(t);
    expect(find.byType(AppBar).hitTestable(), findsOneWidget);
    expect(ark.study.notes.single.text, endsWith('more\nmore'));
    expect(t.takeException(), isNull);
  });

  testWidgets('a note opens on the whole screen from Notes and comes back, and Back closes only a menu', (t) async {
    final ark = await open(t, surface, samples: false);
    await t.runAsync(() => ark.saveNote('n', title: 'Mine', text: 'Alpha beta', put: Put(const Place.verse(45, 12))));
    await to(t, 'Notes');
    await t.tap(find.text('Mine').hitTestable().first);
    await settle(t);
    final beside = t.getSize(find.byType(NotePage)).width;
    await t.tap(find.byTooltip('More to do').hitTestable());
    await t.pumpAndSettle();
    expect(find.text('Earlier versions').hitTestable(), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Earlier versions'), findsNothing);
    expect(find.byType(NotePage), findsOneWidget);
    await t.tap(find.byTooltip('The whole screen').hitTestable());
    await settle(t);
    expect(t.getSize(find.byType(NotePage).hitTestable().last).width, 1280);
    expect(beside, lessThan(700));
    await t.tap(find.byTooltip('Write').hitTestable().last);
    await settle(t);
    t.widget<SheetField>(find.byType(SheetField).hitTestable().last).sheet.control.replaceText(0, 0, 'New ', const TextSelection.collapsed(offset: 4));
    await t.pump();
    await t.binding.handlePopRoute();
    await settle(t, until: () => ark.study.notes.single.text.startsWith('New'));
    expect(t.getSize(find.byType(NotePage)).width, beside);
    expect(find.textContaining('New Alpha', findRichText: true).hitTestable(), findsWidgets);
    expect(t.takeException(), isNull);
  });
}
