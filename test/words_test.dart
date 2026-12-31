import 'dart:async';
import 'dart:io';

import 'package:ark/ark.dart';
import 'package:ark/go.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/notes.dart';
import 'package:ark/rich.dart';
import 'package:ark/vault/change.dart';
import 'package:ark/vault/keys.dart';
import 'package:ark/vault/vault.dart';
import 'package:ark/writing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show ChangeSource, QuillController;
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

/// What's written is never lost or put back, whatever happens around it.
void main() {
  QuillController control(WidgetTester t) => t.widget<SheetField>(find.byType(SheetField).hitTestable().last).sheet.control;
  String words(WidgetTester t) => control(t).document.toPlainText().trim();
  void type(WidgetTester t, String s) {
    final c = control(t), end = c.document.length - 1;
    c.replaceText(end, 0, s, TextSelection.collapsed(offset: end + s.length));
  }

  // As sync brings it: another device's own change, with what it had seen.
  Future<void> other(WidgetTester t, Ark ark, String kind, String id, Map<String, Object?> fields, {Map<String, int>? seen, int seq = 1}) async {
    await t.runAsync(() async {
      await ark.vault.receive([Change(device: 'other', seq: seq, at: DateTime.now().millisecondsSinceEpoch + 5000, kind: kind, id: id, fields: fields, seen: seen ?? {...ark.records.seen}..remove('other'), primary: false)]);
      await ark.save([(kind: 'setting', id: 'x $seq', fields: {'on': true})]);
    });
    await settle(t);
  }

  Future<Ark> study(WidgetTester t) async {
    final ark = await open(t, const Size(1280, 800), samples: false);
    await t.runAsync(() async {
      final r = Rich.plain('First words');
      await ark.savePage('p', title: 'A study', text: r.text, rich: r.kept);
    });
    await settle(t);
    Go.of(t.element(find.byType(Scaffold).last)).page(ark.study.page('p'), folder: '');
    await settle(t);
    await t.tap(find.byTooltip('Write').hitTestable().first);
    await settle(t);
    return ark;
  }

  testWidgets('an open study shows what another device wrote, and writing goes on from there', (t) async {
    final ark = await study(t);
    final r = Rich.plain('First words, and more from the phone');
    await other(t, ark, 'page', 'p', {'text': r.text, 'rich': r.kept, 'title': 'A better name'});
    expect(words(t), 'First words, and more from the phone');
    expect(find.text('A better name'), findsWidgets);
    type(t, ', and mine');
    // What came in above ran on real time, so this pause does too.
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1700)));
    await settle(t);
    expect([for (final p in ark.study.pages) p.plain.trim()], ['First words, and more from the phone, and mine']);
    expect(ark.study.pages.single.title, 'A better name');
  });

  testWidgets('written on both at once: both are kept, and none a third time', (t) async {
    final ark = await study(t), seen = ark.records.seen;
    type(t, ' mine');
    await t.pump();
    final r = Rich.plain('First words theirs');
    await other(t, ark, 'page', 'p', {'text': r.text, 'rich': r.kept}, seen: seen);
    expect(words(t), 'First words mine', reason: 'nothing is changed under his fingers');
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect({for (final p in ark.study.pages) p.plain.trim()}, {'First words mine', 'First words theirs'});
    // The open one is the one that kept its place, so writing on makes no more.
    type(t, ' on');
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(ark.study.pages, hasLength(2));
    expect(ark.study.pages.where((p) => p.plain.trim().endsWith(' on')), hasLength(1));
  });

  testWidgets('a note open beside the list is still open, and whole, when the tablet is turned', (t) async {
    final ark = await open(t, const Size(1280, 800), samples: false);
    await t.runAsync(() async {
      await ark.saveNote('n', title: 'A note', text: 'Begun', put: const Put(Place.verse(45, 12), block: [2, 1]));
    });
    await t.tap(find.byKey(const ValueKey('tab Notes')));
    await settle(t);
    await t.tap(find.text('A note').hitTestable().first);
    await settle(t);
    if (find.byType(SheetField).hitTestable().evaluate().isEmpty) {
      await t.tap(find.byTooltip('Write').hitTestable().first);
      await settle(t);
    }
    type(t, ', and a whole paragraph');
    await t.pump();
    t.view.physicalSize = const Size(800, 1280) * t.view.devicePixelRatio;
    await settle(t);
    expect(words(t), 'Begun, and a whole paragraph');
    t.view.physicalSize = const Size(1280, 800) * t.view.devicePixelRatio;
    await settle(t);
    expect(words(t), 'Begun, and a whole paragraph');
    type(t, '. Done');
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(ark.study.notes.single.text, 'Begun, and a whole paragraph. Done');
    // Upright again: back closes it, and the list is there.
    t.view.physicalSize = const Size(800, 1280) * t.view.devicePixelRatio;
    await settle(t);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(NotePage), findsNothing);
    expect(find.text('A note').hitTestable(), findsWidgets);
  });

  testWidgets('a save that fails is tried again by itself, with everything in it', (t) async {
    final ark = await study(t), stop = Directory('${ark.folder}/ark.vault.now.part')..createSync();
    await t.enterText(find.widgetWithText(TextField, 'A study').hitTestable().first, 'Another name');
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(find.textContaining('couldn\'t be saved'), findsOneWidget);
    stop.deleteSync();
    type(t, ' and on');
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    await t.pump(const Duration(seconds: 11));
    await settle(t);
    expect((ark.records['page/p']!['title'], ark.study.page('p')!.plain.trim()), ('Another name', 'First words and on'));
    // Later words aren't covered by the ones that failed.
    type(t, ' further');
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(ark.study.page('p')!.plain.trim(), 'First words and on further');
  });

  testWidgets('closing the window right after the last letter keeps it', (t) async {
    final ark = await study(t);
    type(t, ' at the very last');
    await t.pump();
    unawaited(t.binding.handleRequestAppExit());
    await settle(t);
    expect('${ark.records['page/p']!['text']}'.trim(), 'First words at the very last');
  });

  test('a full disk: the save is refused, Ark goes on after, and opens again', () async {
    final dir = Directory.systemTemp.createTempSync('ark'), secret = Secret(List.generate(20, (i) => i)), path = '${dir.path}/v';
    addTearDown(() => dir.deleteSync(recursive: true));
    Future<Vault> open() => IOOverrides.runZoned(() => Vault.open(path, secret, device: 'a'), createFile: (p) => Zone.root.run(() => p == path ? _Disk(File(p)) : File(p)));
    Edit note(String s) => (kind: 'note', id: 'n', fields: {'text': s});
    var v = await open();
    await v.write([note('one')]);
    _Disk.full = true;
    await expectLater(v.write([note('two')]), throwsA(isA<FileSystemException>()));
    final theirs = Change(device: 'b', seq: 1, at: 5, kind: 'note', id: 'm', fields: const {'text': 'theirs'}, seen: const {}, primary: false);
    await expectLater(v.receive([theirs], local: () => {'far': 1}), throwsA(isA<FileSystemException>()));
    expect((v.records['note/n']!['text'], v.local('far')), ('one', null));
    _Disk.full = false;
    // Asked for again, as sync does.
    await v.receive([theirs], local: () => {'far': 1});
    await v.write([note('three')]);
    await v.close();
    v = await open();
    expect((v.records['note/n']!['text'], v.records['note/m']!['text'], v.local('far'), v.cutShort), ('three', 'theirs', 1, 0));
    await v.close();
  });

  test('whatever replaces everything is there, with the last line break or without', () {
    for (final was in [Rich.plain('Old words'), Rich.plain('One\nTwo\nThree'), Rich([RichLine([const Piece('A point', {})], const {'list': 'bullet'})])]) {
      for (final (now, then) in [('x', 'x'), ('x\n', 'x'), ('', ''), ('a\nb', 'a\nb')]) {
        final sheet = Sheet(was), c = sheet.control, all = c.document.length;
        c.updateSelection(TextSelection(baseOffset: 0, extentOffset: all), ChangeSource.local);
        c.replaceText(0, all, now, TextSelection.collapsed(offset: now.length));
        expect(c.document.toPlainText(), '$then\n');
        c.undo();
        expect(c.document.toPlainText().trim(), was.lines.map((l) => l.words).join('\n'));
        sheet.dispose();
      }
    }
  });

  testWidgets('Select all, and then typing: the new words are there and kept', (t) async {
    final ark = await study(t);
    await t.tapAt(t.getTopLeft(find.byType(SheetField).last) + const Offset(20, 14));
    await t.pump();
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyA);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
    // As a keyboard says it: everything that was marked is gone, the end too.
    t.testTextInput.updateEditingValue(const TextEditingValue(text: 'N', selection: TextSelection.collapsed(offset: 1)));
    await t.pump();
    t.testTextInput.updateEditingValue(const TextEditingValue(text: 'New\n', selection: TextSelection.collapsed(offset: 3)));
    await t.pump(const Duration(seconds: 2));
    await settle(t);
    expect(words(t), 'New');
    expect(ark.study.pages.single.plain, 'New');
    expect(t.takeException(), isNull);
  });
}

/// A disk that can be full: half of what's written still gets there.
class _Disk implements File {
  _Disk(this._it);
  static bool full = false;
  final File _it;
  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async => _Open(await _it.open(mode: mode));
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Open implements RandomAccessFile {
  _Open(this._it);
  final RandomAccessFile _it;
  @override
  Future<RandomAccessFile> writeFrom(List<int> b, [int start = 0, int? end]) async {
    if (!_Disk.full) return _it.writeFrom(b, start, end);
    await _it.writeFrom(b, 0, b.length ~/ 2);
    throw const FileSystemException('No space left on device');
  }

  @override
  Future<RandomAccessFile> lock([FileLock mode = FileLock.exclusive, int start = 0, int end = -1]) => _it.lock(mode, start, end);
  @override
  Future<RandomAccessFile> truncate(int n) => _it.truncate(n);
  @override
  Future<RandomAccessFile> flush() => _it.flush();
  @override
  Future<RandomAccessFile> setPosition(int n) => _it.setPosition(n);
  @override
  Future<int> position() => _it.position();
  @override
  Future<int> length() => _it.length();
  @override
  Future<Uint8List> read(int n) => _it.read(n);
  @override
  Future<void> close() => _it.close();
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
