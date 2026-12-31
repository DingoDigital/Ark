import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:ark/reader/article.dart';
import 'package:ark/reader/jwpub.dart';
import 'package:ark/reader/own.dart';
import 'package:ark/reader/shelf.dart';
import 'package:flutter_test/flutter_test.dart';

import '../made_up_pubs.dart' as pubs;

Uint8List zip(Map<String, String> files) {
  final z = Archive();
  files.forEach((n, t) => z.addFile(ArchiveFile.bytes(n, utf8.encode(t))));
  return ZipEncoder().encodeBytes(z);
}

const container = '<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OPS/book.opf"/></rootfiles></container>';

void main() {
  test('any EPUB: its parts in order, every piece of text numbered, pictures from inside only', () async {
    final b = zip({
      'META-INF/container.xml': container,
      'OPS/book.opf': '<package xmlns="http://www.idpf.org/2007/opf" xmlns:dc="http://purl.org/dc/elements/1.1/"><metadata><dc:title>A made-up book</dc:title></metadata><manifest><item id="n" href="nav.xhtml" properties="nav"/><item id="a" href="text/a%20b.xhtml"/><item id="c" href="text/c.xhtml"/><item id="i" href="img/front.png" properties="cover-image"/></manifest><spine><itemref idref="n"/><itemref idref="a"/><itemref idref="c"/></spine></package>',
      'OPS/nav.xhtml': '<body><nav><a href="text/a%20b.xhtml#x">Part <b>one</b></a></nav></body>',
      'OPS/text/a b.xhtml': '<body><h1>One</h1><div>Loose words <i>here</i><p>In a paragraph</p>and after it</div><img src="../img/p.png"/><img src="https://example.com/x.png"/></body>',
      'OPS/text/c.xhtml': '<body><p>Only words</p></body>',
      'OPS/img/front.png': 'x', 'OPS/img/p.png': 'y',
    });
    final f = await OwnFile.read('some.epub', b), again = await OwnFile.read('other name.epub', b);
    expect((f.name, f.cover, f.jw), ('A made-up book', 'OPS/img/front.png', false));
    expect(f.parts.map((p) => p.title), ['Part one', 'Only words']);
    // The same file has the same numbers on every device, whatever it's called.
    expect((again.key, again.parts.first.document), (f.key, f.parts.first.document));
    final a = await OwnPages('epub', b).article(f.parts.first.document, f.parts.first.path);
    expect(a.blocks.map((b) => (b.pid, b.text, b.picture)), [(1, 'One', null), (2, 'Loose words here', null), (3, 'In a paragraph', null), (4, 'and after it', null), (null, '', 'OPS/img/p.png')]);
    expect(OwnFile.fromJson(jsonDecode(jsonEncode(f.toJson())) as Map<String, Object?>).parts, f.parts);
  });

  test('an EPUB laid out like jw.org\'s keeps JW Library\'s numbers and its name', () async {
    final z = ZipDecoder().decodeBytes(pubs.epub(padding: 10));
    z.addFile(ArchiveFile.bytes('META-INF/container.xml', utf8.encode(container.replaceAll('OPS/book', 'OEBPS/content'))));
    z.addFile(ArchiveFile.bytes('OEBPS/content.opf', utf8.encode('<package><metadata><title>Made up</title></metadata></package>')));
    final b = ZipEncoder().encodeBytes(ZipDecoder().decodeBytes(ZipEncoder().encodeBytes(z)));
    // Its page numbers are only three digits here; real ones are longer.
    final f = await OwnFile.read('xy-1_E.epub', _renumbered(b));
    expect((f.key, f.jw, f.parts.last.document), ('xy-1|0', true, 1011));
    final a = await OwnPages('epub', _renumbered(b)).article(1011, f.parts.last.path);
    expect(a.blocks.firstWhere((b) => b.number == '1').pid, 7);
  });

  test('Word: headings, bold, lists and tables', () async {
    const w = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"';
    final b = zip({
      'word/document.xml': '<w:document $w><w:body><w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>A letter</w:t></w:r></w:p>'
          '<w:p><w:r><w:rPr><w:b/></w:rPr><w:t xml:space="preserve">Bold </w:t></w:r><w:r><w:t>&amp; plain &lt;x&gt;</w:t></w:r></w:p><w:p><w:pPr><w:numPr/></w:pPr><w:r><w:t>A point</w:t></w:r></w:p>'
          '<w:tbl><w:tr><w:tc><w:p><w:r><w:t>In a table</w:t></w:r></w:p></w:tc></w:tr></w:tbl><w:p/></w:body></w:document>',
    });
    final f = await OwnFile.read('Letter.docx', b), a = await OwnPages('docx', b).article(1, '');
    expect((f.parts.single.title, a.blocks.length), ('A letter', 4));
    expect(a.blocks.map((b) => (b.kind, b.pid, b.text)), [(BlockKind.heading, 1, 'A letter'), (BlockKind.text, 2, 'Bold & plain <x>'), (BlockKind.item, 3, 'A point'), (BlockKind.text, 4, 'In a table')]);
    expect(a.blocks[1].runs.first.bold, isTrue);
  });

  test('a .jwpub: JW Library\'s own numbers, scriptures, footnotes and pictures', () async {
    JwPub.mix = pubs.mix;
    final b = await pubs.jwpub(), f = await OwnFile.read('whatever.jwpub', b), p = OwnPages('jwpub', b);
    expect((f.key, f.name, f.jw, f.cover), ('xy|20260900', 'A Made-up Magazine', true, 'front.png'));
    expect(f.parts.map((p) => (p.document, p.title)), [(1010, 'Front'), (1011, 'Made-up Article')]);
    final a = await p.article(1011, ''), words = a.blocks.firstWhere((b) => b.pid == 7);
    expect((words.number, words.text), ('1', 'SOME words* stand here. (Rom. 12:2, 3) Another'));
    expect([for (final r in words.runs) if (r.link != null) a.asides[r.link]], ['A footnote.', 'Romans 12:2-3', 'Quoted words.']);
    expect(p.part(a.blocks.last.picture!), isNotNull);
    // A large one is unpacked on another thread, and is the same.
    final q = await OwnPages.open('jwpub', b, large: 0), c = await q.article(1011, '');
    expect([for (final b in c.blocks) (b.pid, b.text, b.picture)], [for (final b in a.blocks) (b.pid, b.text, b.picture)]);
    expect(q.part(a.blocks.last.picture!), p.part(a.blocks.last.picture!));
    expect(q.places.length, p.places.length);
    await expectLater(OwnPages.open('jwpub', Uint8List(9), large: 0), throwsA(isA<ShelfError>()));
    JwPub.mix = '';
    await expectLater(p.article(1011, ''), throwsA(isA<ShelfError>()));
  });

  test('what can\'t be opened says why', () async {
    Future<void> no(String name, String why, [List<int> bytes = const [1, 2, 3]]) => expectLater(OwnFile.read(name, Uint8List.fromList(bytes)), throwsA(isA<ShelfError>().having((e) => e.message, 'message', contains(why))), reason: name);
    await no('a.pdf', 'damaged');
    await no('a.jwpub', 'damaged');
    await no('a.zip', '.jwpub');
    await no('a.txt', 'no words', []);
    await no('a.docx', 'damaged');
    await no('a.epub', 'damaged');
  });
}

Uint8List _renumbered(Uint8List b) {
  final out = Archive();
  for (final f in ZipDecoder().decodeBytes(b)) {
    final name = f.name.replaceAll('100.', '1010.').replaceAll('101.x', '1011.x'), text = f.name.endsWith('html') ? utf8.encode(utf8.decode(f.readBytes()!).replaceAll('100.xhtml', '1010.xhtml').replaceAll('101.xhtml', '1011.xhtml')) : f.readBytes()!;
    out.addFile(ArchiveFile.bytes(name, text));
  }
  return ZipEncoder().encodeBytes(out);
}
