import 'dart:io';
import 'dart:math';
import 'dart:ui' show ImageByteFormat;

import 'package:ark/ark.dart';
import 'package:ark/inside.dart';
import 'package:ark/loose.dart';
import 'package:ark/rich.dart';
import 'package:ark/writing.dart' show PageEditor;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show ChangeSource, Document, QuillController, QuillEditor, RenderFlowText;
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone, surface;
import 'bubble_test.dart' show of, verse;
import 'inside_test.dart' show madeUpPicture;
import 'try_ark.dart';

const many = 'These words were made up to fill a paragraph, so there is something to go around whatever lies on the page beside them. ';

PageControl control(List<Map<String, Object?>> ops) => PageControl(document: Document.fromJson(ops), selection: const TextSelection.collapsed(offset: 0));

/// The boxes the words themselves take, on the screen.
List<Rect> wordsOf(WidgetTester t, Finder where) => [
      for (final e in find.descendant(of: where, matching: find.byType(FlowText)).evaluate())
        if (e.renderObject case final RenderFlowText r)
          for (final b in r.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: r.text.toPlainText().length))) if (b.right - b.left > 1) b.toRect().shift(r.localToGlobal(Offset.zero)),
    ];

/// Writes what's on the screen, if it's asked for with LOOK.
Future<void> look(WidgetTester t, String name) async {
  final to = Platform.environment['LOOK'];
  if (to == null) return;
  final r = t.firstRenderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary));
  await t.runAsync(() async {
    final i = await r.toImage(pixelRatio: 1.5), b = await i.toByteData(format: ImageByteFormat.png);
    File('$to/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
  });
}

Finder laid = find.byType(LaidView);
Rect picture(WidgetTester t) => t.getRect(laid);

/// Nothing of the text lies under it, and it isn't all under or over it.
void around(WidgetTester t, Finder where, {bool beside = true}) {
  final p = picture(t), words = wordsOf(t, where);
  expect(words, isNotEmpty);
  for (final w in words) {
    expect(w.deflate(2).overlaps(p.deflate(1)), isFalse, reason: '$w lies under $p');
  }
  if (beside) expect(words.any((w) => w.center.dy > p.top && w.center.dy < p.bottom), isTrue, reason: 'nothing beside it');
}

void main() {
  final bubble = verse('Romans 12:2');
  Placed put(String id, {double x = .5, double y = 0, double? w, Part? part}) => Placed(id, part ?? bubble, x: x, y: y, w: w);

  test('what lies free is kept, and an Ark that does not know it keeps the words the same', () {
    final r = Rich.ops([{'insert': 'One\n'}, {'insert': put('a', w: .4, y: 1.25).op}, {'insert': 'two\n'}]);
    expect(r.text, 'One\ntwo');
    expect(r.laid, 'Romans 12:2');
    expect(r.parts.single, isA<Bubble>());
    final again = Rich.parse(r.kept)!.lines[1].pieces.first.part! as Placed;
    expect((again.id, again.x, again.y, again.w), ('a', .5, 1.25, .4));
    expect(Rich.on('One\ntwo more', r.kept).rich.kept, contains('placed'));
    expect(Part.from({'placed': '{"id":"a","part":{"placed":"{}"}}'}), isNull);
    expect(Part.from({'placed': 'spoiled'}), isNull);
  });

  group('typing beside it', () {
    late PageControl c;
    setUp(() => c = control([{'insert': 'One\n'}, {'insert': put('a').op}, {'insert': 'two\nthree\n'}]));
    tearDown(() => c.dispose());
    List<String> lines() => [for (final l in of(c).lines) '${l.pieces.where((p) => p.part is Placed).map((p) => '*').join()}${l.words}'];

    test('the cursor steps over it', () {
      c.updateSelection(const TextSelection.collapsed(offset: 4), ChangeSource.local);
      expect(c.selection.extentOffset, 5);
      c.updateSelection(const TextSelection.collapsed(offset: 4), ChangeSource.local); // one to the left
      expect(c.selection.extentOffset, 3);
    });
    test('letters and words go, it stays', () {
      c.replaceText(4, 4, 'new', const TextSelection.collapsed(offset: 7));
      expect(lines(), ['One', '*new', 'three']);
      c.undo();
      expect(lines(), ['One', '*two', 'three']);
    });
    test('Backspace before the first letter joins the lines', () {
      c.updateSelection(const TextSelection.collapsed(offset: 5), ChangeSource.local);
      c.replaceText(4, 1, '', const TextSelection.collapsed(offset: 4));
      expect(lines(), ['*Onetwo', 'three']);
      expect(c.selection.extentOffset, 4);
    });
    test('several lines at once', () {
      c.replaceText(1, 9, '', const TextSelection.collapsed(offset: 1));
      expect(lines(), ['*Ohree']);
    });
    test('the whole page takes it along', () {
      c.replaceText(0, c.document.length - 1, '', const TextSelection.collapsed(offset: 0));
      expect(lines(), ['']);
    });
    test('at the very top nothing happens', () {
      final c = control([{'insert': put('a').op}, {'insert': 'two\n'}]);
      c.replaceText(0, 1, '', const TextSelection.collapsed(offset: 0));
      expect(of(c).lines.single.pieces.length, 2);
      c.dispose();
    });
    test('whatever is deleted, it is never lost nor doubled', () {
      final random = Random(7);
      for (var n = 0; n < 400; n++) {
        final c = control([{'insert': 'One\n'}, {'insert': put('a').op}, {'insert': 'two\n'}, {'insert': put('b').op}, {'insert': put('c').op}, {'insert': 'three\nfour\n'}]);
        for (var k = 0; k < 6; k++) {
          final max = c.document.length - 1, at = random.nextInt(max + 1), len = random.nextInt(max - at + 1);
          if (at == 0 && len >= max || max < 2) continue;
          final data = random.nextBool() ? '' : 'x', had = [for (final o in c.document.toDelta().toList()) o.data is String ? o.data : '*'].join('|');
          c.replaceText(at, len, data, TextSelection.collapsed(offset: at + data.length));
          final ids = [for (final l in of(c).lines) for (final p in l.pieces) if (p.part case Placed(:final id)) id]..sort();
          expect(ids, ['a', 'b', 'c'], reason: '$n: $at $len "$data" in $had gave ${of(c).kept}');
          expect(c.selection.extentOffset, lessThan(c.document.length));
        }
        c.dispose();
      }
    });
  });

  test('something new goes on a line above, not between it and its words', () {
    final c = control([{'insert': put('a').op}, {'insert': 'two\n'}])..updateSelection(const TextSelection.collapsed(offset: 1), ChangeSource.local);
    insertPart(c, const ClipPart('x'));
    expect([for (final l in of(c).lines) (l.part.runtimeType, l.words, l.pieces.length)], [(ClipPart, '', 0), (Null, 'two', 2)]);
    c.dispose();
  });

  Future<(Ark, QuillController)> page(WidgetTester t, Size size, List<Map<String, Object?>> Function(Picture p) ops, {bool write = true}) async {
    final ark = await open(t, size, samples: false, bible: true);
    await t.runAsync(() async {
      final p = await ark.addPicture(madeUpPicture(900, 520)), r = Rich.ops(ops(p));
      await ark.savePage('s', title: 'Order', text: r.text, rich: r.kept, section: '');
    });
    t.state<NavigatorState>(find.byType(Navigator).last).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: ark.study.page('s'))));
    await settle(t);
    if (!write) return (ark, QuillController.basic());
    await t.tap(find.byTooltip('Write').hitTestable());
    await settle(t);
    await t.ensureVisible(find.byType(PageEditor));
    Scrollable.of(t.element(find.byType(QuillEditor))).position.jumpTo(0);
    await settle(t);
    return (ark, t.widget<QuillEditor>(find.byType(QuillEditor)).controller);
  }

  for (final size in [phone, surface]) {
    final wide = size.width.toInt(), mouse = size == surface;
    testWidgets('a picture is dragged into the text and resized, and the words go around it ($wide)', (t) async {
      final (ark, c) = await page(t, size, (p) => [{'insert': p.sized('small').op}, {'insert': '\n${many * 4}\n${many * 3}\n'}]);
      final editor = find.byType(QuillEditor), shown = find.descendant(of: editor, matching: find.byType(ClipRRect)).first;
      final at = t.getCenter(shown), g = await t.startGesture(at, kind: mouse ? PointerDeviceKind.mouse : PointerDeviceKind.touch);
      if (!mouse) await t.pump(const Duration(milliseconds: 400));
      await g.moveBy(const Offset(0, 40));
      await t.pump();
      final dx = mouse ? 30.0 : -12.0;
      await g.moveBy(Offset(dx, 60));
      await t.pump();
      expect(laid, findsOneWidget);
      expect((picture(t).center - at - Offset(dx, 100)).distance, lessThan(14));
      around(t, editor, beside: false);
      final before = wordsOf(t, editor), up = picture(t);
      await g.up();
      await settle(t);
      // Letting go moves nothing.
      expect((picture(t).topLeft - up.topLeft).distance, lessThan(1));
      final after = wordsOf(t, editor);
      expect([for (final w in after) w.top.round()], [for (final w in before) w.top.round()]);
      expect(of(c).lines.where((l) => l.part != null), isEmpty);
      around(t, editor);

      // Steps right after each other would be one to Undo.
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      // Its corner makes it larger.
      final corner = t.getCenter(find.byKey(const ValueKey('point 1 1'))), was = picture(t), h = await t.startGesture(corner);
      final more = mouse ? 40.0 : 24.0; // the square letters of a test need room on a phone
      await h.moveBy(const Offset(20, 5));
      await t.pump();
      await h.moveBy(Offset(more - 20, more / 4));
      await t.pump();
      around(t, editor, beside: false);
      await h.up();
      await settle(t);
      expect(picture(t).width, closeTo(was.width + more, 2));
      expect(picture(t).topLeft.dx, closeTo(was.left, 1));
      await look(t, 'loose-$wide');
      expect(picture(t).width / picture(t).height, closeTo(900 / 520, .03));
      around(t, editor);

      // One step back at a time.
      c.undo();
      await settle(t);
      expect(picture(t).width, closeTo(was.width, 2));
      c.redo();
      await settle(t);

      // Reading, it all stands where it did.
      final p = picture(t), words = wordsOf(t, editor);
      await t.tap(find.byTooltip('Read').hitTestable());
      await settle(t);
      expect((picture(t).topLeft - p.topLeft).distance, lessThan(1.5));
      expect(picture(t).width, closeTo(p.width, 1));
      final read = wordsOf(t, find.byType(PageEditor));
      expect(read.where((w) => !words.any((o) => (o.top - w.top).abs() < 2)), isEmpty);
      around(t, find.byType(PageEditor));
      await t.pump(const Duration(seconds: 2));
      await settle(t);
      expect(ark.study.page('s')!.rich.parts.single, isA<Picture>());
      expect(t.takeException(), isNull);
    });

    testWidgets('it is chosen, edited, put back and taken out ($wide)', (t) async {
      final (_, c) = await page(t, size, (p) => [{'insert': put('t', x: .1, y: 2, w: .5, part: const TablePart([['Name', 'Place'], ['One', 'Two']])).op}, {'insert': '${many * 4}\n'}]);
      final editor = find.byType(QuillEditor);
      around(t, editor, beside: false);
      expect(find.byType(PieceBar), findsNothing);
      await t.tap(laid, warnIfMissed: false);
      await settle(t);
      expect(find.byType(PieceBar), findsOneWidget);
      await t.tapAt(wordsOf(t, editor).first.centerLeft + const Offset(6, 0));
      await settle(t);
      expect(find.byType(PieceBar), findsNothing);
      await t.tap(laid, warnIfMissed: false);
      await settle(t);
      await t.tap(find.text('Edit').hitTestable());
      await settle(t);
      await t.enterText(find.byType(TextField).last, 'Three');
      await t.tap(find.text('Done').hitTestable());
      await settle(t);
      expect(of(c).laid, contains('Three'));
      if (find.byType(PieceBar).evaluate().isEmpty) {
        await t.tap(laid, warnIfMissed: false);
        await settle(t);
      }
      await t.tap(find.byTooltip('Back on a line of its own'));
      await settle(t);
      expect(laid, findsNothing);
      expect(of(c).lines.first.part, isA<TablePart>());
      c.undo();
      await settle(t);
      await t.tap(laid, warnIfMissed: false);
      await settle(t);
      await t.sendKeyEvent(LogicalKeyboardKey.delete);
      await settle(t);
      expect(of(c).parts, isEmpty);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('leaving the study right after moving something keeps it, and the next thing is kept too', (t) async {
    final (ark, _) = await page(t, phone, (p) => [{'insert': put('p', x: .5, y: 1, w: .3, part: p).op}, {'insert': '${many * 3}\n'}]);
    final g = await t.startGesture(picture(t).center);
    await t.pump(const Duration(milliseconds: 400));
    await g.moveBy(const Offset(-20, 20));
    await t.pump();
    await g.moveBy(const Offset(-40, 40));
    await t.pump();
    await g.up();
    await settle(t);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(PageEditor), findsNothing);
    // It's kept while the page goes; that takes the disk a moment.
    await settle(t);
    expect(ark.vault.busy, isFalse);
    expect((ark.study.page('s')!.rich.lines.first.pieces.first.part! as Placed).x, lessThan(.45));
    await t.runAsync(() => ark.savePage('next', title: 'Next', text: 'a').timeout(const Duration(seconds: 5)));
    expect(ark.study.page('next'), isNotNull);
    expect(t.takeException(), isNull);
  });

  testWidgets('the cursor finds its way around it, up and down and by tapping', (t) async {
    final (_, c) = await page(t, surface, (p) => [{'insert': put('p', x: .3, y: 2, w: .3, part: p).op}, {'insert': '${many * 9}\n'}]);
    final editor = find.byType(QuillEditor);
    around(t, editor);
    await t.tapAt(wordsOf(t, editor).first.centerLeft + const Offset(4, 0));
    await settle(t);
    var last = c.selection.extentOffset;
    expect(last, lessThan(4));
    var steps = 0;
    for (; steps < 60; steps++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
      if (c.selection.extentOffset <= last) break;
      last = c.selection.extentOffset;
    }
    expect(last, greaterThan((many * 9).length - 120));
    for (var i = 0; i < 60; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await t.pump();
      if (c.selection.extentOffset >= last && i > 0) break;
      last = c.selection.extentOffset;
    }
    expect(last, lessThan(120));
    // Every word that's tapped is the word that's found.
    final r = t.renderObject<RenderFlowText>(find.descendant(of: editor, matching: find.byType(FlowText)).first), text = r.text.toPlainText();
    for (var i = 1; i < text.length - 1; i += 7) {
      final b = r.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1)).first.toRect();
      final p = r.getPositionForOffset(b.centerLeft + const Offset(.5, 0)).offset;
      expect((p - i).abs(), lessThan(2), reason: '$i "${text[i]}"');
    }
    expect(t.takeException(), isNull);
  });
}
