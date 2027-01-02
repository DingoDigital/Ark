import 'dart:convert';
import 'dart:isolate';
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'given.dart';

// Plain text, a web page, and a Word file.

/// Only the words; tables as lines with tabs, which a spreadsheet takes.
String asText(Given g) {
  final out = <String>[if (g.title.isNotEmpty) ...[g.title, ''], ...g.about, if (g.about.isNotEmpty) ''];
  void part(GPart p) => switch (p) {
        GPicture() => p.caption.isEmpty ? null : out.add('[${p.caption}]'),
        GTable() => out.addAll([for (final r in p.rows) r.map((c) => c.replaceAll(RegExp(r'[\n\t]'), ' ')).join('\t')]),
        GWords() => out.add(p.bit.text),
      };
  for (final l in g.lines) {
    for (final b in l.beside) {
      part(b.part);
    }
    if (l.part case final p?) {
      part(p);
    } else {
      out.add('${'    ' * l.indent}${switch (l.list) { 'bullet' => '• ', 'ordered' => '${l.n}. ', 'checked' => '☑ ', 'unchecked' => '☐ ', _ => '' }}${l.words}');
    }
  }
  return '${out.join('\n').trimRight()}\n';
}

String _safe(String s) => const HtmlEscape(HtmlEscapeMode.attribute).convert(s);

/// A page any browser opens. [picture] says where a picture is; without it the
/// pictures are in the page itself. [up] leads back, in a folder of pages.
String asPage(Given g, {String Function(GPicture)? picture, (String, String)? up}) {
  final out = StringBuffer();
  String bits(List<Bit> all) => [
        for (final b in all)
          () {
            final style = [if (b.ink != null) 'color:#${b.ink}', if (b.paint != null) 'background:#${b.paint}', if (b.size != 1) 'font-size:${b.size}em'].join(';');
            var s = _safe(b.text);
            s = s.replaceAll('\t', '<span style="white-space:pre;tab-size:2em">\t</span>');
            if (b.bold && !b.bubble) s = '<b>$s</b>';
            if (b.italic) s = '<i>$s</i>';
            if (b.strike) s = '<s>$s</s>';
            if (b.under && b.link == null) s = '<u>$s</u>';
            if (style.isNotEmpty) s = '<span style="$style">$s</span>';
            if (b.link != null) return '<a${b.bubble ? ' class="bubble"' : ''} href="${_safe(b.link!)}">$s</a>';
            return b.bubble ? '<span class="bubble">$s</span>' : s;
          }(),
      ].join();
  String part(GPart p, [String style = '']) => switch (p) {
        GPicture() => '<figure style="${style.isEmpty ? 'width:${(p.share * 100).round()}%;max-width:${p.w.round()}px' : style}"><img src="${_safe(picture?.call(p) ?? 'data:image/${p.kind};base64,${base64Encode(p.bytes)}')}" width="${p.w.round()}" height="${p.h.round()}" alt="${_safe(p.caption)}">${p.caption.isEmpty ? '' : '<figcaption>${_safe(p.caption)}</figcaption>'}</figure>',
        GTable() => '<div class="wide"${style.isEmpty ? '' : ' style="$style"'}><table>${[for (final (i, r) in p.rows.indexed) '<tr>${[for (final c in r) i == 0 && p.head ? '<th>${_safe(c).replaceAll('\n', '<br>')}</th>' : '<td>${_safe(c).replaceAll('\n', '<br>')}</td>'].join()}</tr>'].join()}</table></div>',
        GWords() => style.isEmpty ? '<p>${bits([p.bit])}</p>' : '<div style="$style">${bits([p.bit])}</div>',
      };
  var open = '';
  void close() {
    if (open.isNotEmpty) out.writeln('</$open>');
    open = '';
  }

  for (final l in g.lines) {
    final to = l.part != null ? '' : l.list.isEmpty ? '' : l.list == 'ordered' ? 'ol' : 'ul';
    if (to != open) {
      close();
      if (to.isNotEmpty) out.writeln('<$to>');
      open = to;
    }
    // A page has no way of flowing on both sides, so it goes to the nearer one.
    final beside = [
      for (final b in l.beside)
        () {
          final w = b.w ?? (b.part is GWords ? 0.0 : .5), right = b.x + w / 2 > .5;
          return part(b.part, 'float:${right ? 'right' : 'left'};${w > 0 ? 'width:${(w * 100).round()}%;' : ''}margin:.3em ${right ? '0 .6em 1em' : '1em .6em 0'}');
        }(),
    ].join();
    if (l.part case final p?) {
      out.writeln(part(p));
      continue;
    }
    final look = [if (l.align != 'left') 'text-align:${l.align}', if (l.indent > 0) 'margin-left:${l.indent * 1.5}em'].join(';'), style = look.isEmpty ? '' : ' style="$look"', words = l.bits.isEmpty ? '&nbsp;' : bits(l.bits);
    if (l.head > 0) {
      out.writeln('$beside<h${l.head + 1}$style>$words</h${l.head + 1}>');
    } else if (l.quote) {
      out.writeln('$beside<blockquote$style>$words</blockquote>');
    } else if (l.list.isEmpty) {
      out.writeln('$beside<p$style>$words</p>');
    } else {
      out.writeln('<li${l.list == 'ordered' ? ' value="${l.n}"' : l.list == 'bullet' ? const ['', ' type="circle"', ' type="square"'][l.indent % 3] : ' class="${l.list}"'}$style>$beside$words</li>');
    }
  }
  close();
  return '''
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${_safe(g.title.isEmpty ? 'Note' : g.title)}</title>
<style>
$pageStyle
</style>
</head>
<body>
${up == null ? '' : '<nav><a href="${_safe(up.$2)}">${_safe(up.$1)}</a></nav>\n'}${g.title.isEmpty ? '' : '<h1>${_safe(g.title)}</h1>\n'}${[for (final a in g.about) '<p class="about">${_safe(a)}</p>\n'].join()}$out</body>
</html>
''';
}

const pageStyle = '''
:root { color-scheme: light dark; }
body { max-width: 42rem; margin: 2.5rem auto; padding: 0 1.2rem; overflow-wrap: break-word; font: 1.12rem/1.6 "Gentium Book Plus", Charter, Georgia, serif; }
h1, h2, h3, h4 { line-height: 1.25; margin: 1.3em 0 .4em; }
h1 { font-size: 1.8em; margin-top: .4em; }
p { margin: 0 0 .35em; }
.about, nav, figcaption, .small { font-size: .85em; opacity: .7; }
blockquote { margin: .4em 0; padding-left: .9em; border-left: 3px solid #b9a9dc; }
figure { margin: 1em 0; }
img { width: 100%; height: auto; border-radius: 10px; display: block; }
table { border-collapse: collapse; width: 100%; }
td, th { border: 1px solid #8886; padding: .35em .6em; text-align: left; vertical-align: top; }
.wide { overflow-x: auto; margin: 1em 0; }
.bubble { display: inline-block; padding: .05em .7em; border-radius: 1em; border: 1px solid #b9a9dc; font-weight: bold; text-decoration: none; }
li.checked, li.unchecked { list-style: none; }
li.unchecked::before { content: "\\2610\\00a0"; margin-left: -1.3em; }
li.checked::before { content: "\\2611\\00a0"; margin-left: -1.3em; }
@media (prefers-color-scheme: dark) { span[style*="background"] { color: #222; } }
@media print { body { margin: 0; max-width: none; } nav { display: none; } }''';

String _x(String s) => s.replaceAll(RegExp('[\u0000-\u0008\u000b\u000c\u000e-\u001f\ufffe\uffff]'), '').replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// A Word file (.docx). Free pictures and tables stay where they lie, with the
/// words around them.
Uint8List asWord(Given g) {
  const width = 9026; // twentieths of a point between the margins of A4
  final body = StringBuffer(), links = <String>[], pictures = <GPicture>[], starts = <int>[], within = <int, int>{};
  var id = 0;
  String run(String text, String how) => '<w:r>${how.isEmpty ? '' : '<w:rPr>$how</w:rPr>'}${text.split('\n').map((t) => '<w:t xml:space="preserve">${_x(t).replaceAll('\t', '</w:t><w:tab/><w:t xml:space="preserve">')}</w:t>').join('<w:br/>')}</w:r>';
  String bits(List<Bit> all, {double size = 12}) => [
        for (final b in all)
          () {
            // In the order Word wants them.
            final s = run(b.bubble ? '\u00a0${b.text}\u00a0' : b.text, [if (b.bold) '<w:b/>', if (b.italic) '<w:i/>', if (b.strike) '<w:strike/>', if (b.link != null || b.ink != null) '<w:color w:val="${b.ink ?? '68519A'}"/>', if (b.size != 1) '<w:sz w:val="${(size * b.size * 2).round()}"/>', if (b.under || b.link != null && !b.bubble) '<w:u w:val="single"/>', if (b.bubble) '<w:bdr w:val="single" w:sz="4" w:space="0" w:color="B9A9DC"/>', if (b.paint != null) '<w:shd w:val="clear" w:color="auto" w:fill="${b.paint}"/>'].join());
            if (b.link == null || !b.link!.startsWith('http')) return s;
            links.add(b.link!);
            return '<w:hyperlink r:id="link${links.length}">$s</w:hyperlink>';
          }(),
      ].join();
  String drawing(GPicture p, double share, [Beside? free]) {
    pictures.add(p);
    id++;
    // No taller than a page: a picture of a phone's screen would run off it.
    final cx = (width * 635 * min(share, 13000 * p.w / (p.h * width))).round(), cy = (cx * p.h / p.w).round();
    final about = '<wp:docPr id="$id" name="Picture $id" descr="${_x(p.caption)}"/>', picture = '<a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:nvPicPr><pic:cNvPr id="$id" name="Picture $id"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip r:embed="picture${pictures.length}"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic>';
    if (free == null) return '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent cx="$cx" cy="$cy"/>$about$picture</wp:inline></w:drawing></w:r>';
    final x = (width * 635 * free.x).round(), y = (free.y * 17 * 12700).round();
    return '<w:r><w:drawing><wp:anchor distT="60000" distB="60000" distL="140000" distR="140000" simplePos="0" relativeHeight="$id" behindDoc="0" locked="0" layoutInCell="1" allowOverlap="0"><wp:simplePos x="0" y="0"/><wp:positionH relativeFrom="column"><wp:posOffset>$x</wp:posOffset></wp:positionH><wp:positionV relativeFrom="paragraph"><wp:posOffset>$y</wp:posOffset></wp:positionV><wp:extent cx="$cx" cy="$cy"/><wp:effectExtent l="0" t="0" r="0" b="0"/><wp:wrapSquare wrapText="bothSides"/>$about$picture</wp:anchor></w:drawing></w:r>';
  }

  String table(GTable t, double share, [Beside? free]) {
    final cols = t.rows.first.length, all = (width * share).round(), each = all ~/ cols;
    return '<w:tbl><w:tblPr>${free == null ? '' : '<w:tblpPr w:leftFromText="180" w:rightFromText="180" w:topFromText="80" w:bottomFromText="80" w:vertAnchor="text" w:horzAnchor="margin" w:tblpX="${(width * free.x).round() + 1}" w:tblpY="${(free.y * 340).round() + 1}"/>'}<w:tblW w:w="$all" w:type="dxa"/><w:tblBorders>${[for (final s in const ['top', 'left', 'bottom', 'right', 'insideH', 'insideV']) '<w:$s w:val="single" w:sz="4" w:space="0" w:color="BBB5C9"/>'].join()}</w:tblBorders><w:tblLayout w:type="fixed"/><w:tblCellMar><w:left w:w="100" w:type="dxa"/><w:right w:w="100" w:type="dxa"/></w:tblCellMar></w:tblPr><w:tblGrid>${'<w:gridCol w:w="$each"/>' * cols}</w:tblGrid>${[
      for (final (i, r) in t.rows.indexed)
        '<w:tr>${[for (final c in r) '<w:tc><w:tcPr><w:tcW w:w="$each" w:type="dxa"/>${i == 0 && t.head ? '<w:shd w:val="clear" w:color="auto" w:fill="EFEAF8"/>' : ''}</w:tcPr><w:p><w:pPr><w:spacing w:before="40" w:after="40"/></w:pPr>${run(c, i == 0 && t.head ? '<w:b/>' : '')}</w:p></w:tc>'].join()}</w:tr>'
    ].join()}</w:tbl>';
  }

  void line(String how, String words) => body.write('<w:p>${how.isEmpty ? '' : '<w:pPr>$how</w:pPr>'}$words</w:p>');
  if (g.title.isNotEmpty) line('<w:pStyle w:val="Title"/>', run(g.title, ''));
  for (final a in g.about) {
    line('<w:pStyle w:val="About"/>', run(a, ''));
  }
  for (final l in g.lines) {
    if (l.part case final p?) {
      switch (p) {
        case GPicture():
          line('', drawing(p, (p.share < p.w * 15 / width || p.share < .5 ? p.share : p.w * 15 / width).clamp(.05, 1)));
          if (p.caption.isNotEmpty) line('<w:pStyle w:val="About"/>', run(p.caption, ''));
        case GTable():
          body.write(table(p, 1));
          line('', ''); // Word wants something after a table, and two don't join
        case GWords():
          line('', bits([p.bit]));
      }
      continue;
    }
    if (l.list == 'ordered' && (l.n == 1 || !within.containsKey(l.indent))) {
      starts.add(l.n);
      within[l.indent] = starts.length;
    }
    final free = StringBuffer();
    for (final b in l.beside) {
      switch (b.part) {
        case final GPicture p:
          free.write(drawing(p, (b.w ?? p.share).clamp(.05, 1), b));
        case final GTable t:
          body.write(table(t, (b.w ?? .5).clamp(.1, 1), b));
        case GWords(:final bit):
          free.write('${bits([bit])}${run(' ', '')}');
      }
    }
    final box = switch (l.list) { 'checked' => '☑ ', 'unchecked' => '☐ ', _ => '' }, step = l.indent * 360;
    line(
      [
        if (l.head > 0) '<w:pStyle w:val="Heading${l.head}"/>' else if (l.quote) '<w:pStyle w:val="Quote"/>',
        if (l.list == 'bullet') '<w:numPr><w:ilvl w:val="${l.indent % 3}"/><w:numId w:val="1"/></w:numPr>' else if (l.list == 'ordered') '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="${within[l.indent]! + 1}"/></w:numPr>',
        if (l.list.isNotEmpty) '<w:ind w:left="${360 + step}" w:hanging="360"/>' else if (step > 0) '<w:ind w:left="$step"/>',
        if (l.align != 'left') '<w:jc w:val="${l.align == 'justify' ? 'both' : l.align}"/>',
      ].join(),
      '$free${box.isEmpty ? '' : run(box, '')}${bits(l.bits, size: switch (l.head) { 1 => 18, 2 => 15, 3 => 13, _ => 12 })}',
    );
    for (final b in l.beside) {
      if (b.part case GPicture(:final caption) when caption.isNotEmpty) line('<w:pStyle w:val="About"/>${b.x + (b.w ?? .5) / 2 > .5 ? '<w:jc w:val="right"/>' : ''}', run(caption, ''));
    }
  }

  String style(String id, String name, String line, String how, {String type = 'paragraph', bool usual = false}) => '<w:style w:type="$type"${usual ? ' w:default="1"' : ''} w:styleId="$id"><w:name w:val="$name"/>${usual ? '' : '<w:basedOn w:val="Normal"/>'}<w:qFormat/><w:pPr>$line</w:pPr><w:rPr>$how</w:rPr></w:style>';
  const head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>', w = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"', types = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  String level(String kind, String text, [int deep = 0]) => '<w:lvl w:ilvl="$deep"><w:start w:val="1"/><w:numFmt w:val="$kind"/><w:lvlText w:val="$text"/><w:lvlJc w:val="left"/><w:pPr><w:ind w:left="360" w:hanging="360"/></w:pPr></w:lvl>';
  final zip = Archive();
  // Pictures don't get any smaller.
  void put(String name, List<int> bytes) => zip.addFile(ArchiveFile(name, bytes.length, bytes)..compression = name.contains('/media/') ? CompressionType.none : null);
  void xml(String name, String s) => put(name, utf8.encode('$head$s'));
  xml('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Default Extension="png" ContentType="image/png"/><Default Extension="jpeg" ContentType="image/jpeg"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/><Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/></Types>');
  xml('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="doc" Type="$types/officeDocument" Target="word/document.xml"/></Relationships>');
  xml('word/_rels/document.xml.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="styles" Type="$types/styles" Target="styles.xml"/><Relationship Id="numbers" Type="$types/numbering" Target="numbering.xml"/>${[for (final (i, l) in links.indexed) '<Relationship Id="link${i + 1}" Type="$types/hyperlink" Target="${_x(l)}" TargetMode="External"/>'].join()}${[for (final (i, p) in pictures.indexed) '<Relationship Id="picture${i + 1}" Type="$types/image" Target="media/picture${i + 1}.${p.kind}"/>'].join()}</Relationships>');
  xml('word/styles.xml', '<w:styles $w><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Georgia" w:hAnsi="Georgia" w:cs="Georgia" w:eastAsia="Georgia"/><w:sz w:val="24"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="80" w:line="300" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>${style('Normal', 'Normal', '', '', usual: true)}${style('Title', 'Title', '<w:spacing w:after="160"/>', '<w:b/><w:sz w:val="44"/>')}${style('Heading1', 'heading 1', '<w:keepNext/><w:spacing w:before="280"/><w:outlineLvl w:val="0"/>', '<w:b/><w:sz w:val="36"/>')}${style('Heading2', 'heading 2', '<w:keepNext/><w:spacing w:before="220"/><w:outlineLvl w:val="1"/>', '<w:b/><w:sz w:val="30"/>')}${style('Heading3', 'heading 3', '<w:keepNext/><w:spacing w:before="160"/><w:outlineLvl w:val="2"/>', '<w:b/><w:sz w:val="26"/>')}${style('Quote', 'Quote', '<w:pBdr><w:left w:val="single" w:sz="18" w:space="10" w:color="B9A9DC"/></w:pBdr><w:ind w:left="240"/>', '')}${style('About', 'About', '', '<w:color w:val="6E6880"/><w:sz w:val="20"/>')}</w:styles>');
  xml('word/numbering.xml', '<w:numbering $w><w:abstractNum w:abstractNumId="0"><w:multiLevelType w:val="hybridMultilevel"/>${level('bullet', '•')}${level('bullet', '◦', 1)}${level('bullet', '▪', 2)}</w:abstractNum><w:abstractNum w:abstractNumId="1"><w:multiLevelType w:val="hybridMultilevel"/>${level('decimal', '%1.')}</w:abstractNum><w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>${[for (final (i, n) in starts.indexed) '<w:num w:numId="${i + 2}"><w:abstractNumId w:val="1"/><w:lvlOverride w:ilvl="0"><w:startOverride w:val="$n"/></w:lvlOverride></w:num>'].join()}</w:numbering>');
  xml('word/document.xml', '<w:document $w xmlns:r="$types" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"><w:body>$body<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="700" w:footer="700" w:gutter="0"/></w:sectPr></w:body></w:document>');
  for (final (i, p) in pictures.indexed) {
    put('word/media/picture${i + 1}.${p.kind}', p.bytes);
  }
  return ZipEncoder().encodeBytes(zip);
}

/// Both beside the screen: with many pictures it takes a while.
Future<Uint8List> wordFile(Given g) => Isolate.run(() => asWord(g));
Future<Uint8List> pageFile(Given g) => Isolate.run(() => utf8.encode(asPage(g)));
