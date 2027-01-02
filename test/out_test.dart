import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:ark/out/given.dart';
import 'package:ark/out/pdf.dart';
import 'package:ark/out/words.dart';
import 'package:ark/rich.dart';
import 'package:ark/scripture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:xml/xml.dart';

import 'inside_test.dart' show madeUpPicture;
import 'try_ark.dart';

const some = 'These words were made up to fill a paragraph, so there is something that goes around whatever lies on the page beside Romans 12:2. ';

/// A study with one of everything.
Rich everything(Picture p) => Rich.ops([
      {'insert': 'The first journey (3 min)'}, {'insert': '\n', 'attributes': {'header': 1}}, //
      {'insert': Placed('a', p.says('A made-up coast'), x: .6, y: 1.5, w: .4).op}, {'insert': '${some * 5}\n'}, //
      {'insert': 'Bold', 'attributes': {'bold': true}}, {'insert': ', '}, {'insert': 'slanted', 'attributes': {'italic': true}}, {'insert': ', '}, {'insert': 'both', 'attributes': {'bold': true, 'italic': true}}, {'insert': ', '},
      {'insert': 'marked words', 'attributes': {'background': '#F4D35E'}}, {'insert': ', '}, {'insert': 'blue', 'attributes': {'color': '#2F6B9A'}}, {'insert': ', '}, {'insert': 'large', 'attributes': {'size': 'large'}}, {'insert': ', '}, {'insert': 'under', 'attributes': {'underline': true}}, {'insert': ' and '}, {'insert': 'struck', 'attributes': {'strike': true}}, {'insert': '. Ελληνικά, “quotes” & <signs> 😀\n'}, //
      {'insert': Placed('b', Bubble(citesIn('Romans 12:2').single), x: .3, y: 1.2).op}, {'insert': '${some * 3}\n'}, //
      for (final (t, l) in const [('First', 'ordered'), ('Second', 'ordered'), ('A point', 'bullet'), ('To do', 'unchecked'), ('Done', 'checked')]) ...[{'insert': '$t. ${l == 'bullet' ? some : ''}'}, {'insert': '\n', 'attributes': {'list': l}}], //
      {'insert': 'Again at one'}, {'insert': '\n', 'attributes': {'list': 'ordered'}}, //
      {'insert': 'The second (2 min)'}, {'insert': '\n', 'attributes': {'header': 2}}, //
      {'insert': 'Said by someone. $some'}, {'insert': '\n', 'attributes': {'blockquote': true}}, {'insert': 'In the middle'}, {'insert': '\n', 'attributes': {'align': 'center'}}, {'insert': some * 2}, {'insert': '\n', 'attributes': {'align': 'justify'}}, //
      {'insert': p.sized('half').op}, {'insert': '\n'}, {'insert': const TablePart([['Place', 'Verse'], ['Cyprus', 'Acts 13:6'], ['Lystra', 'Acts 14:10']]).op}, {'insert': '\n'}, //
      {'insert': const Placed('c', TablePart([['Place', 'Verse'], ['Cyprus', 'Acts 13:6']]), x: 0, y: 1.8, w: .48).op}, {'insert': '${some * 4}\n'}, //
      {'insert': const Pin('mine').op}, {'insert': 'With a sticky note.\n'}, {'insert': 'Averyveryverylongword' * 9}, {'insert': '\n${some * 6}\n'}, //
    ]);

void main() {
  testWidgets('a study goes out as a PDF, a Word file, a web page and plain text, whole', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false, bible: true);
    await t.runAsync(() async {
      final p = await ark.addPicture(madeUpPicture(900, 520)), clear = await ark.addPicture(img.encodePng(img.Image(width: 200, height: 120, numChannels: 4)..clear(img.ColorRgba8(200, 40, 40, 120))));
      final rich = everything(p)..lines.add(RichLine([], const {}, part: clear.sized('small')));
      final g = await give(ark, 'Paul\'s journeys', rich, about: ['Talks']);
      final pdf = await asPdf(g), word = asWord(g), page = asPage(g), text = asText(g);
      final to = Platform.environment['OUT'];
      if (to != null) {
        File('$to/study.pdf').writeAsBytesSync(pdf);
        File('$to/study.docx').writeAsBytesSync(word);
        File('$to/study.html').writeAsStringSync(page);
        File('$to/study.txt').writeAsStringSync(text);
      }
      for (final all in [text, page]) {
        for (final w in ['Paul', 'A made-up coast', 'Cyprus', 'Ελληνικά', 'Said by someone', 'Romans 12:2']) {
          expect(all, contains(w));
        }
      }
      expect(text, contains('☑ Done'));
      expect(page, contains('&lt;signs&gt;'));
      expect(page, contains('bible=45012002'));
      expect(utf8.encode(page).length, greaterThan(p.w));

      // Word is strict: every part must be sound, and every link must lead somewhere.
      final zip = ZipDecoder().decodeBytes(word), doc = XmlDocument.parse(utf8.decode(zip.findFile('word/document.xml')!.content as List<int>));
      for (final f in zip.files.where((f) => f.name.endsWith('.xml') || f.name.endsWith('.rels'))) {
        XmlDocument.parse(utf8.decode(f.content as List<int>));
      }
      final ids = {for (final r in XmlDocument.parse(utf8.decode(zip.findFile('word/_rels/document.xml.rels')!.content as List<int>)).findAllElements('Relationship')) r.getAttribute('Id')};
      for (final e in doc.descendantElements) {
        for (final a in e.attributes.where((a) => a.name.prefix == 'r')) {
          expect(ids, contains(a.value));
        }
      }
      expect(doc.findAllElements('wp:anchor').length, 1);
      expect(doc.findAllElements('w:tblpPr').length, 1);

      // The PDF's own list of where everything is must be right.
      final s = latin1.decode(pdf), at = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(s)![1]!);
      expect(s.startsWith('xref', at), isTrue);
      for (final (i, m) in RegExp(r'(\d{10}) 00000 n').allMatches(s, at).indexed) {
        expect(s.startsWith('${i + 1} 0 obj', int.parse(m[1]!)), isTrue);
      }
      expect(pdf.length, lessThan(900000));
    });
  });

  test('a file can always be called that', () {
    expect(fileName('What? A/B: "this"...'), 'What A B this');
    expect(fileName('con'), 'con_');
    expect(fileName(' .. '), 'No title');
    expect(fileName('x' * 300).length, 80);
  });

  testWidgets('on paper a row that is taller than a page goes on over the next ones, and a caption is whole', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false);
    await t.runAsync(() async {
      final p = await ark.addPicture(madeUpPicture(900, 520));
      final rich = Rich.ops([{'insert': p.says('A caption of many made-up words ' * 9).sized('small').op}, {'insert': '\n'}, {'insert': TablePart([['Short', 'made-up words that go on ' * 260]]).op}, {'insert': '\n'}]);
      final pdf = await asPdf(await give(ark, 'A table', rich)), s = latin1.decode(pdf);
      expect(RegExp(r'/Type ?/Page\b').allMatches(s).length, greaterThan(2));
      for (final m in RegExp(r'stream\r?\n').allMatches(s)) {
        final end = s.indexOf('endstream', m.end);
        final List<int> raw;
        try {
          raw = zlib.decode(pdf.sublist(m.end, end));
        } catch (_) {
          continue;
        }
        final page = latin1.decode(raw);
        if (!page.contains(' re S') && !page.contains('BT')) continue;
        for (final r in RegExp(r'^([\d.-]+) ([\d.-]+) ([\d.-]+) ([\d.-]+) re S', multiLine: true).allMatches(page)) {
          expect(double.parse(r[2]!), greaterThan(40), reason: 'on the paper');
        }
      }
    });
  });

  testWidgets('a tall picture fits on a page of Word', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false);
    await t.runAsync(() async {
      final p = await ark.addPicture(madeUpPicture(810, 1800));
      final word = asWord(await give(ark, 'A', Rich.ops([{'insert': p.op}, {'insert': '\n'}])));
      final m = RegExp(r'<wp:extent cx="(\d+)" cy="(\d+)"').firstMatch(utf8.decode(ZipDecoder().decodeBytes(word).findFile('word/document.xml')!.content as List<int>))!;
      expect(int.parse(m[2]!), lessThan(13958 * 635), reason: 'the room between the margins');
      expect(int.parse(m[2]!) / int.parse(m[1]!), closeTo(1800 / 810, .01));
    });
  });
}
