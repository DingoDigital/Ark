import 'package:ark/go.dart';
import 'package:ark/rich.dart';
import 'package:ark/writing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

void main() {
  testWidgets('Tab puts in a tab as wide as one, which stays; with Shift it goes', (t) async {
    final ark = await open(t, const Size(1280, 800), samples: false);
    await t.runAsync(() => ark.savePage('p', title: 'A study', text: 'First words here\nSecond'));
    await settle(t);
    Go.of(t.element(find.byType(Scaffold).last)).page(ark.study.page('p'), folder: '');
    await settle(t);
    await t.tap(find.byTooltip('Write').hitTestable().first);
    await settle(t);
    final sheet = t.widget<SheetField>(find.byType(SheetField).hitTestable().last).sheet, c = sheet.control;
    double x(int at) => sheet.editor.currentState!.renderEditor.getLocalRectForCaret(TextPosition(offset: at)).left;
    String text() => c.document.toPlainText();
    c.updateSelection(const TextSelection.collapsed(offset: 0), .local);
    sheet.focus.requestFocus();
    await settle(t);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await settle(t);
    expect(text(), startsWith('\tFirst words'));
    expect(c.selection.baseOffset, 1);
    expect(x(1) - x(0), greaterThan(20));
    // In place of a chosen word.
    c.updateSelection(const TextSelection(baseOffset: 1, extentOffset: 6), .local);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await settle(t);
    expect(text(), startsWith('\t\t words'));
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await settle(t);
    expect(text(), startsWith('\t words'));
    // Several lines move in.
    c.updateSelection(const TextSelection(baseOffset: 2, extentOffset: 15), .local);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await settle(t);
    expect(sheet.rich.lines.map((l) => l.block['indent']), everyElement(1));
    await t.pump(const Duration(seconds: 3));
    await settle(t);
    expect(ark.study.page('p')!.text, startsWith('\t words'));
    expect(t.takeException(), isNull);
  });

  test('a tab stays a tab, kept and given', () {
    final r = Rich.ops([{'insert': 'One\ttwo\n'}]);
    expect(Rich.on(r.text, r.kept).rich.text, 'One\ttwo');
    expect(Rich.on('One\ttwo', null).rich.text, 'One\ttwo');
  });
}
