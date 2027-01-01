import 'package:ark/options.dart';
import 'package:ark/writing.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show Attribute, ChangeSource, QuillController, Style;
import 'package:flutter_test/flutter_test.dart';

import 'package:ark/go.dart';
import 'package:ark/rich.dart';
import 'try_ark.dart';

/// Writing at a desk: with a mouse and a keyboard.
void main() {
  setUp(() => deskMenus = true);
  tearDown(() => deskMenus = false);
  final desk = TargetPlatformVariant.only(TargetPlatform.windows);

  Sheet sheet(WidgetTester t) => t.widget<SheetField>(find.byType(SheetField).hitTestable().last).sheet;
  Future<QuillController> study(WidgetTester t, {String words = 'First words here'}) async {
    final ark = await open(t, const Size(1280, 800), samples: false);
    await t.runAsync(() async {
      final r = Rich.plain(words);
      await ark.savePage('p', title: 'A study', text: r.text, rich: r.kept);
    });
    await settle(t);
    Go.of(t.element(find.byType(Scaffold).last)).page(ark.study.page('p'), folder: '');
    await settle(t);
    await t.tap(find.byTooltip('Write').hitTestable().first, kind: PointerDeviceKind.mouse);
    await settle(t);
    return sheet(t).control;
  }

  Future<void> ctrl(WidgetTester t, LogicalKeyboardKey k) async {
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(k);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
  }

  Offset at(WidgetTester t, int offset) {
    final e = sheet(t).editor.currentState!.renderEditor, r = e.getLocalRectForCaret(TextPosition(offset: offset));
    return e.localToGlobal(r.center);
  }

  Future<void> drag(WidgetTester t, int from, int to) async {
    final m = await t.startGesture(at(t, from), kind: PointerDeviceKind.mouse);
    await t.pump(const Duration(milliseconds: 20));
    await m.moveTo(at(t, (from + to) ~/ 2));
    await t.pump(const Duration(milliseconds: 20));
    await m.moveTo(at(t, to));
    await t.pump(const Duration(milliseconds: 20));
    await m.up();
    await t.pumpAndSettle();
  }

  bool bold(QuillController c, int from, int len) => c.document.collectStyle(from, len).containsKey('bold');

  for (final kind in const [PointerDeviceKind.mouse, PointerDeviceKind.touch]) {
    testWidgets('two taps take the word, three the whole line (${kind.name})', (t) async {
      final c = await study(t, words: 'The line above\nFirst words of a line that is long enough to run on to a second row in the editor, as most of them do, and a little more so that it surely does on a screen this wide\nThe line below');
      final text = c.document.toPlainText(), from = text.indexOf('First');
      String taken() => c.selection.textInside(text);
      Future<void> tap(int times) async {
        for (var i = 0; i < times; i++) {
          await t.tapAt(at(t, from + 8), kind: kind);
          await t.pump(const Duration(milliseconds: 80));
        }
      }

      await tap(2);
      expect(taken(), 'words');
      await t.pump(const Duration(seconds: 1));
      await tap(3);
      expect(taken(), text.split('\n')[1]);
      await t.pumpAndSettle();
      expect(taken(), text.split('\n')[1]);
      // And one more only puts the cursor there again.
      await t.pump(const Duration(seconds: 1));
      await tap(1);
      expect(c.selection.isCollapsed, isTrue);
      await t.pumpAndSettle();
    }, variant: desk);
  }

  testWidgets('words marked by dragging listen to the keyboard, whatever had it before', (t) async {
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied = (c.arguments as Map)['text'] as String;
      return null;
    });
    final c = await study(t);
    final title = find.byWidgetPredicate((w) => w is TextField && w.controller?.text == 'A study').hitTestable().first;
    for (final before in ['nothing', 'title', 'bar', 'words']) {
      switch (before) {
        case 'nothing':
          FocusManager.instance.primaryFocus?.unfocus();
        case 'title':
          await t.tap(title, kind: PointerDeviceKind.mouse);
        case 'bar':
          await t.tap(find.byTooltip('Italic').hitTestable().first, kind: PointerDeviceKind.mouse);
        case 'words':
          await t.tapAt(at(t, 3), kind: PointerDeviceKind.mouse);
      }
      await t.pumpAndSettle();
      await drag(t, 6, 11);
      expect(c.selection, const TextSelection(baseOffset: 6, extentOffset: 11), reason: before);
      expect(sheet(t).focus.hasFocus, true, reason: 'after: $before');
      copied = null;
      await ctrl(t, LogicalKeyboardKey.keyC);
      expect(copied, 'words', reason: before);
      final was = bold(c, 6, 5);
      await ctrl(t, LogicalKeyboardKey.keyB);
      expect(bold(c, 6, 5), !was, reason: before);
      expect(c.selection, const TextSelection(baseOffset: 6, extentOffset: 11), reason: before);
      // The button, and then the keys again.
      await t.tap(find.byTooltip('Bold').hitTestable().first, kind: PointerDeviceKind.mouse);
      await t.pumpAndSettle();
      expect(bold(c, 6, 5), was, reason: before);
      await ctrl(t, LogicalKeyboardKey.keyU);
      expect(c.document.collectStyle(6, 5).containsKey('underline'), ['nothing', 'bar'].contains(before), reason: before);
    }
    expect(t.takeException(), isNull);
  }, variant: desk);

  testWidgets('the keys go on after the menu of the right button', (t) async {
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied = (c.arguments as Map)['text'] as String;
      return null;
    });
    final c = await study(t);
    await drag(t, 6, 11);
    await t.tapAt(at(t, 8), kind: PointerDeviceKind.mouse, buttons: kSecondaryButton);
    await t.pumpAndSettle();
    await t.tap(find.text('Copy').hitTestable(), kind: PointerDeviceKind.mouse);
    await t.pumpAndSettle();
    expect(copied, 'words');
    expect(c.selection, const TextSelection(baseOffset: 6, extentOffset: 11));
    await ctrl(t, LogicalKeyboardKey.keyB);
    expect(bold(c, 6, 5), true);
    copied = null;
    await ctrl(t, LogicalKeyboardKey.keyC);
    expect(copied, 'words');
  }, variant: desk);

  // As Windows sends it: what the whole text is now.
  Future<void> type(WidgetTester t, String s) async {
    for (final l in s.split('')) {
      final v = sheet(t).control.plainTextEditingValue, to = v.selection;
      t.testTextInput.updateEditingValue(TextEditingValue(text: v.text.replaceRange(to.start, to.end, l), selection: TextSelection.collapsed(offset: to.start + 1)));
      await t.pump();
    }
  }

  Future<void> back(WidgetTester t, [int n = 1]) async {
    for (var i = 0; i < n; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.backspace);
      await t.pump();
    }
  }

  testWidgets('what is turned off on a new line stays off', (t) async {
    final c = await study(t, words: 'A');
    await t.tapAt(at(t, 1), kind: PointerDeviceKind.mouse);
    await t.pumpAndSettle();
    bool on() => c.getSelectionStyle().containsKey('bold');
    String words() => c.document.toPlainText();
    await type(t, ' ');
    await ctrl(t, LogicalKeyboardKey.keyB);
    await type(t, 'bold');
    expect((words(), bold(c, 2, 4), on()), ('A bold\n', true, true));
    // A new line goes on as the one before.
    await type(t, '\n');
    expect(on(), true);
    await ctrl(t, LogicalKeyboardKey.keyB);
    expect(on(), false);
    await type(t, ' ');
    expect((on(), bold(c, 7, 1)), (false, false));
    await back(t);
    expect((words(), on()), ('A bold\n\n', false));
    await type(t, 'x');
    expect((words(), on(), bold(c, 7, 1)), ('A bold\nx\n', false, false));
    await type(t, 'yz');
    await back(t, 3);
    expect(on(), false);
    // Away and back, and on to further lines.
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    expect((c.selection.start, on()), (7, false));
    await type(t, '\n');
    expect(on(), false);
    await type(t, 'q');
    expect(bold(c, 8, 1), false);
    // Turned on there, it stays on in the same way.
    await ctrl(t, LogicalKeyboardKey.keyB);
    await type(t, '\nb');
    expect((words(), bold(c, 10, 1)), ('A bold\n\nq\nb\n', true));
    await back(t);
    expect(on(), true);
    // Turned off at the end of a bold word: the new line has it off too.
    await type(t, 'b');
    await ctrl(t, LogicalKeyboardKey.keyB);
    await type(t, '\n');
    expect(on(), false);
    await type(t, 'n');
    expect(bold(c, 12, 1), false);
    expect(t.takeException(), isNull);
  }, variant: desk);

  testWidgets('Backspace takes the bullet first and then the line, and each depth has its own', (t) async {
    final c = await study(t, words: 'One');
    await t.tapAt(at(t, 3), kind: PointerDeviceKind.mouse);
    await t.pumpAndSettle();
    await type(t, '\n');
    c.formatSelection(Attribute.ul);
    await t.pumpAndSettle();
    Object? list(int i) => c.document.collectStyle(i, 0).attributes['list']?.value;
    expect(list(4), 'bullet');
    await back(t);
    expect((c.document.toPlainText(), list(4), c.selection.baseOffset), ('One\n\n', null, 4));
    await back(t);
    expect((c.document.toPlainText(), c.selection.baseOffset), ('One\n', 3));
    // As a phone's keyboard does it, with words behind the cursor and further in.
    await type(t, '\n');
    await type(t, 'two');
    c.formatSelection(Attribute.ol);
    c.indentSelection(true);
    c.updateSelection(const TextSelection.collapsed(offset: 4), ChangeSource.local);
    c.replaceText(3, 1, '', const TextSelection.collapsed(offset: 3));
    expect((c.document.toPlainText(), list(4), c.document.collectStyle(4, 0).containsKey('indent'), c.selection.baseOffset), ('One\ntwo\n', null, false, 4));
    c.replaceText(3, 1, '', const TextSelection.collapsed(offset: 3));
    expect(c.document.toPlainText(), 'Onetwo\n');
    // The Delete key at the end of the line above takes the line, as ever.
    c.replaceText(3, 0, '\n', const TextSelection.collapsed(offset: 4));
    c.formatText(4, 0, Attribute.ul);
    c.updateSelection(const TextSelection.collapsed(offset: 3), ChangeSource.local);
    c.replaceText(3, 1, '', const TextSelection.collapsed(offset: 3));
    expect(c.document.toPlainText(), 'Onetwo\n');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }, variant: desk);

  testWidgets('every kind of look lets go of the next line, and a heading is a heading from its first letter', (t) async {
    final c = await study(t, words: 'Words');
    for (final a in [Attribute.italic, Attribute.underline, Attribute.strikeThrough, Attribute.fromKeyValue('color', '#FF0000')!, Attribute.fromKeyValue('background', '#FFFF00')!, Attribute.fromKeyValue('size', 'large')!]) {
      c.formatText(0, 5, a);
      c.updateSelection(const TextSelection.collapsed(offset: 5), ChangeSource.local);
      c.replaceText(5, 0, '\n', const TextSelection.collapsed(offset: 6));
      expect(c.getSelectionStyle().attributes[a.key]?.value, a.value);
      c.formatSelection(Attribute.clone(a, null));
      c.replaceText(6, 0, 'x', const TextSelection.collapsed(offset: 7));
      c.replaceText(6, 1, '', const TextSelection.collapsed(offset: 6));
      expect(c.getSelectionStyle(), const Style(), reason: a.key);
      c.replaceText(6, 0, 'y', const TextSelection.collapsed(offset: 7));
      expect(c.document.collectStyle(6, 1), const Style(), reason: a.key);
      c.replaceText(5, 2, '', const TextSelection.collapsed(offset: 5));
      c.formatText(0, 5, Attribute.clone(a, null));
    }
    // At the start of plain words under bold ones: plain.
    c.replaceText(5, 0, '\nplain', const TextSelection.collapsed(offset: 11));
    c.formatText(0, 5, Attribute.bold);
    c.updateSelection(const TextSelection.collapsed(offset: 6), ChangeSource.local);
    expect(c.getSelectionStyle().isEmpty, true);
    c.formatText(6, 0, Attribute.h1);
    c.updateSelection(const TextSelection.collapsed(offset: 6), ChangeSource.local);
    expect(c.getSelectionStyle().attributes['header']?.value, 1);
    await t.pumpAndSettle();
  });
}
