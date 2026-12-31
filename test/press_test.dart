import 'package:ark/ark.dart';
import 'package:ark/go.dart';
import 'package:ark/jw/place.dart';
import 'package:ark/writing.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';

import 'try_ark.dart';

/// Presses that must be heard at once, also when they take as long as a
/// person's do, and what's shown right after.
void main() {
  for (final (size, kind) in const [(Size(1280, 800), PointerDeviceKind.mouse), (Size(390, 844), PointerDeviceKind.touch)]) {
    testWidgets('closing a note hears the first press, and what was written is there at once (${kind.name})', (t) async {
      final ark = await open(t, size, samples: false, bible: true);
      await t.runAsync(() => ark.saveNote('n', title: '', text: 'Before', put: const Put(Place.verse(5, 6), block: [2, 2])));
      Go.of(t.element(find.byType(Scaffold).last)).verse(5, 6);
      await settle(t);
      await t.tap(find.textContaining('Before', findRichText: true).hitTestable().first);
      await settle(t);
      expect(find.byType(NoteForm), findsOneWidget);
      final c = t.widget<QuillEditor>(find.byType(QuillEditor).last).controller;
      c.replaceText(0, c.document.length - 1, 'Afterwards', const TextSelection.collapsed(offset: 10));
      await t.pump(const Duration(milliseconds: 100));
      final g = await t.startGesture(t.getCenter(find.byTooltip('Close').hitTestable().first), kind: kind);
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      // Nothing real has run yet: the save is still to come.
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(find.byType(NoteForm), findsNothing, reason: 'closed by the first press');
      expect(find.textContaining('Before', findRichText: true), findsNothing);
      expect(find.textContaining('Afterwards', findRichText: true), findsWidgets);
      await settle(t);
      expect(ark.study.notes.single.text, 'Afterwards');
    });
  }
}
