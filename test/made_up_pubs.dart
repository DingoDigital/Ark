import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:ark/reader/article.dart';
import 'package:ark/reader/jwpub.dart';
import 'package:ark/reader/shelf.dart';
import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:sqlite3/sqlite3.dart';

const cover = 'iVBORw0KGgoAAAANSUhEUgAAAB4AAAAoCAIAAABmcd1FAAAALElEQVR4nO3MMQ0AAAgDsMlGBDd6UcFB0qR3U9NHolar1Wq1Wq1Wq9Xq//UCJbaCSmTAUNgAAAAASUVORK5CYII=';

/// A made-up publication, laid out like jw.org's own files.
const page = '''<html><body><header><p class="contextTtl" id="p1" data-pid="1"><span class="pageNum" data-no="2"></span><strong>STUDY ARTICLE 1</strong></p>
<h1 id="p2" data-pid="2"><strong>A Made-up Article</strong></h1></header><div class="bodyTxt">
<p id="q1" class="qu"> <strong>1.</strong> What is asked?</p><div class="gen-field" data-pid="39"><label class="dc-screenReaderText" for="tt40">Your answer</label><textarea id="tt40"></textarea></div>
<p id="p7" data-pid="7"><span class="parNum" data-pnum="1"></span>SOME words<a epub:type="noteref" href="#footnote1">*</a> stand here. (<span id="citationsource1"></span><a epub:type="noteref" href="#citation1">Ps. 1:1</a>) And <em>more</em>.</p>
<ul><li><p id="p8" data-pid="8">A point</p></li></ul><div class="boxContent"><p data-pid="9">In a box</p></div>
<figure><img src="images/a.jpg" alt="A picture"/><figcaption><p data-pid="10">Under it</p></figcaption></figure></div>
<div class="groupFootnote"><div id="footnote1"><p>^ A footnote.</p></div></div><div class="groupExt"><aside><div class="extScrpCite" id="citation1"><p><a href="#citationsource1">^ <strong>(Ps. 1:1)</strong></a> Made-up verse.</p></div></aside></div></body></html>''';

Uint8List epub({int padding = 100000}) {
  final z = Archive();
  void add(String n, List<int> b) => z.addFile(ArchiveFile.bytes(n, b));
  add('OEBPS/filler.bin', [for (var i = 0, r = Random(1); i < padding; i++) r.nextInt(256)]);
  add('OEBPS/toc.xhtml', utf8.encode('<body><nav><ol><li><a href="100.xhtml">Table of Contents</a></li><li><a href="101.xhtml">A Made-up Article</a></li></ol></nav><nav epub:type="page-list" hidden="hidden"><a href="101.xhtml#page2">2</a></nav></body>'));
  add('OEBPS/100.xhtml', utf8.encode('<h3 id="p3">Study Article 1: February 2-8, 2026</h3>\n<p id="p4"> 2 <a href="101.xhtml"><strong>A Made-up Article</strong></a></p>'));
  add('OEBPS/101.xhtml', utf8.encode(page));
  add('OEBPS/images/9_E_cvr.jpg', base64Decode(cover));
  return ZipEncoder().encodeBytes(z);
}

/// jw.org as a test sees it: every publication is the made-up one, and the
/// week in it is this one.
Shelf madeUpShelf(String folder) {
  final file = epub(padding: 10);
  return Shelf('$folder/publications', get: (u, {from, to}) async => u.host == 'b.jw-cdn.org'
      ? utf8.encode(jsonEncode({'pubName': 'A made-up publication', 'files': {'E': {'EPUB': [{'filesize': file.length, 'file': {'url': 'https://cfp2.jw-cdn.org/w.epub'}}]}}}))
      : Uint8List.sublistView(file, from!, to! + 1));
}

/// Two made-up meetings, laid out as jw.org has them, in every week.
const workbookPage = '''<html><body><h1 data-pid="1">A MADE-UP WEEK</h1><h2 data-pid="2">JAMES 5</h2><h3 data-pid="3">Song 1 and Prayer | Opening (1 min.)</h3>
<h2 data-pid="4">FIRST HEADING</h2><h3 data-pid="5">1. “The Farmer Waits”</h3><p data-pid="6">(10 min.)</p><p data-pid="7">A farmer waits for the rain. (James 5:7)</p>
<h3 data-pid="10">2. Made-up Gems</h3><p data-pid="11">(10 min.)</p><ul><li><p data-pid="12">What rain is meant?</p><div class="gen-field"><textarea id="tt20"></textarea></div></li></ul>
<h2 data-pid="18">SECOND HEADING</h2><h3 data-pid="19">3. A Short Talk</h3><p data-pid="20">(5 min.) Theme: Waiting well.</p><h3 data-pid="48">Concluding (3 min.) | Song 2 and Prayer</h3></body></html>''';
const studyPage = '''<html><body><p class="contextTtl" data-pid="1">ANY WEEK</p><h1 data-pid="3">How to Wait Well</h1><p class="pubRefs" data-pid="5">FOCUS</p>
<p class="qu">1. What does a farmer do?</p><div class="gen-field"><textarea id="tt46"></textarea></div><p data-pid="7"><span class="parNum" data-pnum="1"></span>A FARMER waits. (Rom. 12:2)</p>
<h2 data-pid="10">WHILE WE WAIT</h2><p class="qu">2-3. What do we do?</p><div class="gen-field"><textarea id="tt50"></textarea></div><p data-pid="11"><span class="parNum" data-pnum="2"></span>We keep busy.</p><p data-pid="12"><span class="parNum" data-pnum="3"></span>And we trust.</p>
<aside><h2 data-pid="30">WHAT WOULD YOU ANSWER?</h2><ul><li><p data-pid="31">Who waits?</p><div class="gen-field"><textarea id="tt27"></textarea></div></li></ul></aside><p class="pubRefs" data-pid="37">SONG 3</p></body></html>''';

class MeetingShelf extends Shelf {
  MeetingShelf(String folder) : _usual = madeUpShelf(folder), super('$folder/publications', get: (_, {from, to}) => throw const NoLine());
  final Shelf _usual;
  @override
  Future<Meeting?> meeting(String symbol, DateTime monday) async => Meeting('$symbol|20270100', symbol == 'w' ? 501 : 500, 'How to Wait Well', monday);
  @override
  Future<List<Meeting>> week(DateTime day) async => [for (final s in const ['mwb', 'w']) (await meeting(s, Shelf.mondayOf(day)))!];
  @override
  Future<Volume> open(String publication) => _usual.open(publication);
  @override
  Future<Article> article(Volume v, int id) async => Article.read(id, id == 501 ? studyPage : workbookPage);
}

/// A study with as many questions as a real one.
class LongStudy extends MeetingShelf {
  LongStudy(super.folder);
  @override
  Future<Article> article(Volume v, int id) async => id != 501
      ? super.article(v, id)
      : Article.read(id, '<html><body><p class="contextTtl" data-pid="1">ANY WEEK</p><h1 data-pid="3">How to Wait Long</h1>${[
          for (var n = 1; n <= 20; n++) '${n == 5 ? '<h2 data-pid="200">WHILE WE WAIT</h2>' : ''}<p class="qu">$n. What is made-up question $n?</p><div class="gen-field"><textarea id="q$n"></textarea></div><p data-pid="${n + 10}"><span class="parNum" data-pnum="$n"></span>Paragraph $n says that a farmer waits. ${'He waits some more, and then a little longer. ' * 5}(Rom. 12:2)</p>',
        ].join()}</body></html>');
}

/// A made-up PDF, written by hand: a heading and two paragraphs, one with a
/// word broken over two lines; two columns; a page with only a drawing.
Uint8List pdf() {
  String line(double x, double y, double size, String s) => 'BT /F1 $size Tf $x $y Td (${s.replaceAll('(', r'\(').replaceAll(')', r'\)')}) Tj ET\n';
  final pages = [
    [
      line(60, 720, 26, 'A Made-up Booklet'),
      for (final (i, t) in ['Some made-up words stand here, enough to fill the first line of it,', 'and the second line goes on where the first one stopped, (Rom. 12:2)', 'and the last one is short.'].indexed) line(60, 670 - i * 18, 14, t),
      for (final (i, t) in ['The next paragraph stands a little lower on the page, and it is longer', 'than the line that it began on.'].indexed) line(60, 590 - i * 18, 14, t),
      line(60, 60, 8, 'Page one of the made-up booklet'),
    ].join(),
    [
      for (final (i, t) in ['The left column has a few', 'lines of made-up words, and', 'they go on in the'].indexed) line(60, 700 - i * 18, 14, t),
      for (final (i, t) in ['right column, up to here.', 'KEEP GOING', 'After the heading comes this.'].indexed) line(330, 700 - i * 18, 14, t),
    ].join(),
    '0.4 0.32 0.6 rg 100 300 400 300 re f\n',
  ];
  final out = StringBuffer('%PDF-1.4\n'), at = <int>[];
  void obj(String s) {
    at.add(out.length);
    out.write('${at.length} 0 obj\n$s\nendobj\n');
  }

  obj('<</Type/Catalog/Pages 2 0 R/Outlines 4 0 R>>');
  obj('<</Type/Pages/Kids[${[for (var i = 0; i < 3; i++) '${6 + i * 2} 0 R'].join(' ')}]/Count 3>>');
  obj('<</Type/Font/Subtype/Type1/BaseFont/Helvetica/Encoding/WinAnsiEncoding>>');
  obj('<</Type/Outlines/First 5 0 R/Last 5 0 R/Count 1>>');
  obj('<</Title(Two columns)/Parent 4 0 R/Dest[8 0 R/Fit]>>');
  for (final (i, p) in pages.indexed) {
    obj('<</Type/Page/Parent 2 0 R/MediaBox[0 0 612 792]/Resources<</Font<</F1 3 0 R>>>>/Contents ${7 + i * 2} 0 R>>');
    obj('<</Length ${p.length}>>\nstream\n$p\nendstream');
  }
  final start = out.length;
  out.write('xref\n0 ${at.length + 1}\n0000000000 65535 f \n${[for (final a in at) '${'$a'.padLeft(10, '0')} 00000 n \n'].join()}trailer\n<</Size ${at.length + 1}/Root 1 0 R>>\nstartxref\n$start\n%%EOF\n');
  return latin1.encode(out.toString());
}

/// A made-up `.jwpub`, scrambled with a made-up number (set [JwPub.mix] to it).
final mix = '0123456789abcdef' * 4;
var _disks = 0;
Future<Uint8List> jwpub({String manifest = '{}', bool quotes = true}) async {
  final from = const DartSha256().hashSync(utf8.encode('0_xy26_2026_20260900')).bytes, key = [for (var i = 0; i < 32; i++) from[i] ^ int.parse(mix.substring(i * 2, i * 2 + 2), radix: 16)];
  Future<Uint8List> hide(String s) async => Uint8List.fromList((await DartAesCbc.with128bits(macAlgorithm: MacAlgorithm.empty).encrypt(const ZLibEncoder().encodeBytes(utf8.encode(s)), secretKey: SecretKeyData(key.sublist(0, 16)), nonce: key.sublist(16))).cipherText);
  final disk = InMemoryFileSystem(name: 'made-up-pub-${_disks++}');
  sqlite3.registerVirtualFileSystem(disk);
  final db = sqlite3.open('/p.db', vfs: disk.name)
    ..execute('create table Publication (Title, ShortTitle, Symbol, UndatedSymbol, Year, IssueTagNumber, MepsLanguageIndex);'
        'create table Document (DocumentId integer, MepsDocumentId integer, Title, TocTitle, Content blob);'
        'create table Footnote (DocumentId, FootnoteIndex, Content blob); create table Extract (ExtractId, Link, Content blob); create table DocumentExtract (DocumentId, ExtractId);'
        'create table Multimedia (MultimediaId, MimeType, CategoryType, FilePath)')
    ..execute("insert into Publication values ('A <i>Made-up</i> Magazine', 'Made up', 'xy26', 'xy', 2026, '20260900', 0)")
    ..execute("insert into Multimedia values (1, 'image/png', 15, 'front.png')")
    ..execute('insert into Document values (0, 1010, ?, null, ?)', ['Front', await hide('<h1 data-pid="1">Front</h1>')])
    ..execute('insert into Document values (1, 1011, ?, ?, ?)', [
      'A Made-up Article', 'Made-up Article', //
      await hide('<header><h1 id="p2" data-pid="2">A Made-up Article</h1></header><p id="p7" data-pid="7"><span class="parNum" data-pnum="1"></span>SOME words<span data-fnid="1" class="fn">a</span> stand here. (<a href="jwpub://b/NWTR/45:12:2-45:12:3" class="b">Rom. 12:2, 3</a>) <a href="jwpub://p/E:99/3">Another</a></p><img src="jwpub-media://a.png"/>'),
    ])
    ..execute('insert into Footnote values (1, 1, ?)', [await hide('<p>A footnote.</p>')])
    ..execute("insert into Extract values (1, 'p/E:99/3', ?)", [await hide('<p>Quoted words.</p>')])
    ..execute('insert into DocumentExtract values (1, 1)');
  // As jw.org's own: the printed pages, and no tables for what isn't there.
  if (!quotes) db.execute('drop table DocumentExtract; alter table Document add ChapterNumber; alter table Document add FirstPageNumber; alter table Document add LastPageNumber; update Document set FirstPageNumber = DocumentId * 5 + 1, LastPageNumber = DocumentId * 5 + 5');
  db.close();
  final data = Uint8List.fromList(disk.fileData['/p.db']!);
  sqlite3.unregisterVirtualFileSystem(disk);
  final inner = Archive()
    ..addFile(ArchiveFile.bytes('xy26.db', data))
    ..addFile(ArchiveFile.bytes('front.png', base64Decode(cover)))
    ..addFile(ArchiveFile.bytes('a.png', base64Decode(cover)));
  return ZipEncoder().encodeBytes(Archive()
    ..addFile(ArchiveFile.bytes('manifest.json', utf8.encode(manifest)))
    ..addFile(ArchiveFile.bytes('contents', ZipEncoder().encodeBytes(inner))..compression = CompressionType.none));
}
