import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:ark/reader/shelf.dart';

const cover = 'iVBORw0KGgoAAAANSUhEUgAAAB4AAAAoCAIAAABmcd1FAAAALElEQVR4nO3MMQ0AAAgDsMlGBDd6UcFB0qR3U9NHolar1Wq1Wq1Wq9Xq//UCJbaCSmTAUNgAAAAASUVORK5CYII=';

/// A made-up publication, laid out like jw.org's own files.
const page = '''<html><body><header><p class="contextTtl" id="p1" data-pid="1"><span class="pageNum" data-no="2"></span><strong>STUDY ARTICLE 1</strong></p>
<h1 id="p2" data-pid="2"><strong>A Made-up Article</strong></h1></header><div class="bodyTxt">
<p id="q1" class="qu"> <strong>1.</strong> What is asked?</p><div class="gen-field" data-pid="39"><label class="dc-screenReaderText">Your answer</label><textarea></textarea></div>
<p id="p7" data-pid="7"><span class="parNum" data-pnum="1"></span>SOME words<a epub:type="noteref" href="#footnote1">*</a> stand here. (<span id="citationsource1"></span><a epub:type="noteref" href="#citation1">Ps. 1:1</a>) And <em>more</em>.</p>
<ul><li><p id="p8" data-pid="8">A point</p></li></ul><div class="boxContent"><p data-pid="9">In a box</p></div>
<figure><img src="images/a.jpg" alt="A picture"/><figcaption><p data-pid="10">Under it</p></figcaption></figure></div>
<div class="groupFootnote"><div id="footnote1"><p>^ A footnote.</p></div></div><div class="groupExt"><aside><div class="extScrpCite" id="citation1"><p><a href="#citationsource1">^ <strong>(Ps. 1:1)</strong></a> Made-up verse.</p></div></aside></div></body></html>''';

Uint8List epub({int padding = 100000}) {
  final z = Archive();
  void add(String n, List<int> b) => z.addFile(ArchiveFile.bytes(n, b));
  add('OEBPS/filler.bin', [for (var i = 0, r = Random(1); i < padding; i++) r.nextInt(256)]);
  add('OEBPS/toc.xhtml', utf8.encode('<body><nav><ol><li><a href="100.xhtml">Table of Contents</a></li><li><a href="101.xhtml">A Made-up Article</a></li></ol></nav><nav hidden="hidden"><a href="101.xhtml">3</a></nav></body>'));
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
