import 'dart:io';
import 'dart:ui' as ui;

import 'package:ark/go.dart';
import 'package:ark/look.dart';
import 'package:ark/reading.dart';
import 'package:ark/rich.dart';
import 'package:ark/writing.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_test.dart' show phone;
import 'try_ark.dart';

/// Read or written, a note looks exactly the same: dot for dot.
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

  final ops = <String, List<Object>>{
    'plain': const [{'insert': 'A few plain words that go on for long enough to need a second line, and a third one as well.\nAnd another paragraph.\n\nAfter an empty line.\n'}],
    'references': const [{'insert': 'Read Gen 1:1-5 slowly, then w26.01 2 ¶1 and Isa. 40:26, 28; and once more John 3:16 at the end of a line that is long.\n'}],
    'headings': const [{'insert': 'Large'}, {'insert': '\n', 'attributes': {'header': 1}}, {'insert': 'Words under it\nMiddle, see John 3:16'}, {'insert': '\n', 'attributes': {'header': 2}}, {'insert': 'Small'}, {'insert': '\n', 'attributes': {'header': 3}}, {'insert': 'The end\n'}],
    'formats': const [{'insert': 'Some '}, {'insert': 'bold', 'attributes': {'bold': true}}, {'insert': ' and '}, {'insert': 'slanted', 'attributes': {'italic': true}}, {'insert': ' and '}, {'insert': 'marked', 'attributes': {'background': '#F4D35E'}}, {'insert': ' and '}, {'insert': 'coloured', 'attributes': {'color': '#2F6B9A'}}, {'insert': ' and '}, {'insert': 'struck', 'attributes': {'strike': true}}, {'insert': ' and '}, {'insert': 'large', 'attributes': {'size': 'large'}}, {'insert': ' words, and '}, {'insert': 'underlined', 'attributes': {'underline': true}}, {'insert': '\n'}],
    'bullets': const [{'insert': 'Before\nFirst point that is long enough to go on to a second line here'}, {'insert': '\n', 'attributes': {'list': 'bullet'}}, {'insert': 'Second, John 3:16'}, {'insert': '\n', 'attributes': {'list': 'bullet'}}, {'insert': 'Deeper'}, {'insert': '\n', 'attributes': {'list': 'bullet', 'indent': 1}}, {'insert': 'After\n'}],
    'numbers': const [{'insert': 'One'}, {'insert': '\n', 'attributes': {'list': 'ordered'}}, {'insert': 'Two'}, {'insert': '\n', 'attributes': {'list': 'ordered'}}, {'insert': 'Deeper'}, {'insert': '\n', 'attributes': {'list': 'ordered', 'indent': 1}}, {'insert': 'Deeper again'}, {'insert': '\n', 'attributes': {'list': 'ordered', 'indent': 1}}, {'insert': 'Third'}, {'insert': '\n', 'attributes': {'list': 'ordered', 'indent': 2}}, {'insert': 'Back'}, {'insert': '\n', 'attributes': {'list': 'ordered'}}, {'insert': 'A new one below'}, {'insert': '\n', 'attributes': {'list': 'ordered', 'indent': 1}}, {'insert': 'After\n'}, {'insert': 'Again from one'}, {'insert': '\n', 'attributes': {'list': 'ordered'}}],
    'ticks': const [{'insert': 'Done'}, {'insert': '\n', 'attributes': {'list': 'checked'}}, {'insert': 'Still to do'}, {'insert': '\n', 'attributes': {'list': 'unchecked'}}],
    'quote': const [{'insert': 'Before\nQuoted words that go on for so long that they need a second line'}, {'insert': '\n', 'attributes': {'blockquote': true}}, {'insert': 'In the middle'}, {'insert': '\n', 'attributes': {'align': 'center'}}, {'insert': 'At the right'}, {'insert': '\n', 'attributes': {'align': 'right'}}, {'insert': 'Indented'}, {'insert': '\n', 'attributes': {'indent': 1}}],
  };

  for (final (name, mode, size, bold, scale) in const [('light', Brightness.light, 17.0, false, 1.0), ('dark and large', Brightness.dark, 21.0, false, 1.3), ('with bold letters on the phone', Brightness.light, 17.0, true, 1.0)]) {
    testWidgets('read and written look the same, $name', (t) async {
      final ark = await open(t, phone, mode: mode, samples: false);
      final outside = t.element(find.byType(Scaffold).first);
      final theme = Theme.of(outside), go = Go.maybeOf(t.element(find.text('Good evening').evaluate().isEmpty ? find.byType(Scrollable).first : find.byType(Scrollable).first));
      expect(go, isNotNull);
      final bad = <String>[];
      Future<(ui.Image, Size)> look(Widget child) async {
        final key = GlobalKey();
        await t.pumpWidget(MediaQuery(
          data: MediaQueryData(size: phone, devicePixelRatio: t.view.devicePixelRatio, boldText: bold, textScaler: TextScaler.linear(scale), disableAnimations: true),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Theme(
              data: theme,
              child: Localizations(
                locale: const Locale('en'),
                delegates: const [DefaultMaterialLocalizations.delegate, DefaultWidgetsLocalizations.delegate],
                child: Overlay.wrap(
                  child: Material(
                    child: Go(ark: ark, cite: go!.cite, quote: go.quote, verse: go.verse, document: go.document, publication: go.publication, page: go.page, sticky: go.sticky, note: go.note, newNote: go.newNote, tab: go.tab, tags: go.tags,
                      child: SingleChildScrollView(child: RepaintBoundary(key: key, child: Builder(builder: (context) => ColoredBox(color: Look.of(context).card, child: Padding(padding: const EdgeInsets.all(8), child: child)))))),
                  ),
                ),
              ),
            ),
          ),
        ));
        await settle(t);
        final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        return ((await t.runAsync(() => b.toImage()))!, b.size);
      }

      for (final e in ops.entries) {
        final r = Rich.ops(e.value.cast<Map<String, dynamic>>());
        final (a, sa) = await look(Builder(builder: (context) => RichView(r, style: noteWords(serif, size, Look.of(context)))));
        final sheet = Sheet(r);
        final (b, sb) = await look(Builder(builder: (context) => SheetField(ark: ark, sheet: sheet, style: noteWords(serif, size, Look.of(context)))));
        await t.runAsync(() async {
          final x = (await a.toByteData())!, y = (await b.toByteData())!;
          var off = 0, first = -1;
          if (sa == sb) {
            for (var i = 0; i < x.lengthInBytes; i += 4) {
              if ((x.getUint8(i) - y.getUint8(i)).abs() > 24 || (x.getUint8(i + 1) - y.getUint8(i + 1)).abs() > 24) {
                off++;
                if (first < 0) first = i ~/ 4;
              }
            }
          }
          if (sa != sb || off > 0) bad.add('${e.key}: $sa and $sb, $off dots differ${first < 0 ? '' : ', the first at ${first % a.width}, ${first ~/ a.width}'}');
          if (Platform.environment['SAME'] case final to? when sa != sb || off > 0) {
            for (final (n, i) in [('read', a), ('written', b)]) {
              File('$to/same-$name-${e.key}-$n.png').writeAsBytesSync((await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
            }
          }
        });
        await t.pumpWidget(const SizedBox());
        sheet.dispose();
      }
      expect(bad, isEmpty);
    });
  }
}
