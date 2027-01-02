// ignore_for_file: experimental_member_use
import 'dart:convert';

import 'package:ark/go.dart';
import 'package:ark/home.dart' show Dashboard;
import 'package:ark/page_view.dart' show LivePage;
import 'package:ark/pasted.dart';
import 'package:ark/reader/article.dart' show Article;
import 'package:ark/reader/own.dart' show OwnPages;
import 'package:archive/archive.dart';
import 'package:ark/rich.dart';
import 'package:ark/talk.dart';
import 'package:ark/writing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/internal.dart' show ClipboardService, ClipboardServiceProvider;
import 'package:flutter_test/flutter_test.dart';

import 'made_up_pubs.dart' as pubs;
import 'try_ark.dart';

// Made-up outlines, as each program puts them on the clipboard.
class Clip extends ClipboardService {
  Clip(this.html);
  final String? html;
  @override Future<String?> getHtmlText() async => html;
  @override Future<String?> getHtmlFile() async => null;
  @override Future<String?> getMarkdownFile() async => null;
  @override Future<Uint8List?> getImageFile() async => null;
  @override Future<Uint8List?> getGifFile() async => null;
  @override Future<void> copyImage(Uint8List b) async {}
}

const plain = 'A MADE-UP THEME\nINTRODUCTION (3 min.)\nOpen with a question about rain\nWHY WE WAIT (10 min.)\nFarmers wait for rain [Read Jas. 5:7]\n•\tPatience is learned (Prov. 14:29)\n\u2013\tIt takes time\no\tAnd help\n1. First numbered\n2. Second numbered\nCONCLUSION (2 min.)\nEnd with the theme\n';
const fromPdf = 'A MADE-UP THEME \nINTRODUCTION (3 min.) \nOpen with a question about rain and the many people who wait for it \nevery year, and say what the theme has to do with it, so that all want to \nlisten. \n\uf0b7 Patience is learned, and it takes more than one try to learn it in the way \nthat a farmer does (Prov. 14:29) \nWHY WE WAIT (10 min.) \nFarmers wait for rain. \n';
const word = '''<html xmlns:o="urn:schemas-microsoft-com:office:office"><head><style>p.MsoNormal{margin:0cm;font-size:11.0pt}</style></head><body lang=EN-US style='tab-interval:36.0pt'><!--StartFragment-->
<h1><span style='font-family:"Calibri",sans-serif;color:#2F5496'>Introduction (3 min.)<o:p></o:p></span></h1>
<p class=MsoNormal><span style='font-size:12.0pt;color:black;background:white'>Open with a question
about rain<o:p></o:p></span></p>
<p class=MsoNormal><o:p>&nbsp;</o:p></p>
<p class=MsoNormal><b><span style='font-size:14.0pt'>WHY WE WAIT (10 min.)<o:p></o:p></span></b></p>
<p class=MsoListParagraphCxSpFirst style='margin-left:36.0pt;text-indent:-18.0pt;mso-list:l0 level1 lfo1'><![if !supportLists]><span style='font-family:Symbol'><span style='mso-list:Ignore'>·<span style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; </span></span></span><![endif]>Patience is learned (Prov. 14:29)<o:p></o:p></p>
<p class=MsoListParagraphCxSpLast style='margin-left:72.0pt;text-indent:-18.0pt;mso-list:l0 level2 lfo1'><![if !supportLists]><span style='font-family:"Courier New"'><span style='mso-list:Ignore'>o<span style='font:7.0pt "Times New Roman"'>&nbsp;&nbsp; </span></span></span><![endif]>It takes time<o:p></o:p></p>
<table class=MsoTable border=1><tr><td><p>Year</p></td><td><p>Rain</p></td></tr><tr><td><p>1</p></td><td><p>None</p></td></tr></table>
<!--EndFragment--></body></html>''';
const docs = '''<meta charset='utf-8'><b style="font-weight:normal;" id="docs-internal-guid-1"><h2 dir="ltr" style="line-height:1.38;margin-top:18pt"><span style="font-size:16pt;font-family:Arial;color:#000000;font-weight:400;white-space:pre-wrap;">Introduction (3 min)</span></h2><p dir="ltr"><span style="font-size:11pt;color:#000000;background-color:transparent;font-weight:400;">Open with a </span><span style="font-size:11pt;font-weight:700;">question</span><span style="font-size:11pt;font-weight:400;"> about rain</span></p><br /><ul style="margin-top:0"><li dir="ltr" style="list-style-type:disc" aria-level="1"><p dir="ltr" role="presentation"><span style="font-weight:400">Patience</span></p></li><ul><li dir="ltr" aria-level="2"><p dir="ltr" role="presentation"><span style="font-weight:400">Takes time</span></p></li></ul></ul></b>''';
const web = '''<!--StartFragment--><h2 id="p4" data-pid="4" style="color: rgb(41, 41, 41); font-size: 20px;">WHILE WE WAIT</h2><p style="color: rgb(41,41,41); font-family: NotoSerif; background-color: rgb(255,255,255)">We keep <em>working</em>. (<a href="/en/wol/bc/r1/lp-e/1/0/0" class="b">Rom. 12:2</a>) Look!<br>Another line</p><!--EndFragment-->''';


List<String> shown(Rich r) => [
      for (final l in r.lines)
        '${switch (l.block) { {'header': final int n} => '${'#' * n} ', {'list': 'bullet'} => '${'  ' * ((l.block['indent'] as int?) ?? 0)}* ', {'list': 'ordered'} => '1. ', _ => '' }}'
            '${l.part != null ? 'TABLE ${(l.part! as TablePart).rows}' : l.pieces.map((p) => p.style.isEmpty ? p.text : '<${p.text}|${p.style.keys.join(',')}>').join()}',
    ];

void main() {
  Future<Sheet> put(WidgetTester t, String had, TextSelection at, String words, [String? html, String home = 'talk']) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async => c.method == 'Clipboard.getData' ? {'text': words} : null);
    ClipboardServiceProvider.setInstance(Clip(html));
    final s = Sheet(Rich.plain(had), home: home);
    s.control.updateSelection(at, ChangeSource.local);
    await s.control.clipboardPaste();
    await t.pump(const Duration(seconds: 1));
    return s;
  }

  const middle = TextSelection.collapsed(offset: 7);

  testWidgets('An outline from Word keeps its headings, points, list and table, not its letters', (t) async {
    final s = await put(t, 'Before\n\nAfter', middle, 'x', word);
    expect(shown(s.rich), [
      'Before', '# Introduction (3 min.)', 'Open with a question about rain', '', '<WHY WE WAIT (10 min.)|bold>', //
      '* Patience is learned (Prov. 14:29)', '  * It takes time', 'TABLE [[Year, Rain], [1, None]]', '', 'After',
    ]);
    expect([for (final p in pointsOf(s.rich)) (p.name, p.minutes)], [('', null), ('Introduction', 3.0), ('WHY WE WAIT', 10.0)]);
    s.control.undo();
    expect(s.rich.text, 'Before\n\nAfter', reason: 'one step back takes all of it out');
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('In a note, which has no tables, they become lines', (t) async {
    final s = await put(t, 'Before\n\nAfter', middle, 'x', word, '');
    expect(shown(s.rich), containsAllInOrder(['Year, Rain', '1, None', 'After']));
  });

  testWidgets('From Google Docs: not everything bold, each line its own', (t) async {
    expect(shown((await put(t, 'Before\n\nAfter', middle, 'x', docs)).rich), ['Before', '## Introduction (3 min)', 'Open with a< question|bold> about rain', '', '* Patience', '  * Takes time', 'After']);
  });

  testWidgets('From a page on the web: without its grey letters and its links to itself', (t) async {
    expect(shown((await put(t, 'Before\n\nAfter', middle, 'x', web)).rich), ['Before', '## WHILE WE WAIT', 'We keep< working|italic>. (Rom. 12:2) Look!', 'Another line', 'After']);
  });

  testWidgets('Plain words: their signs become lists', (t) async {
    final s = await put(t, 'Before\n\nAfter', middle, plain);
    expect(shown(s.rich).sublist(5, 12), ['Farmers wait for rain [Read Jas. 5:7]', '* Patience is learned (Prov. 14:29)', '  * It takes time', '    * And help', '1. First numbered', '1. Second numbered', 'CONCLUSION (2 min.)']);
    expect(s.control.selection.extentOffset, s.control.document.toPlainText().indexOf('After') - 1, reason: 'the cursor is behind what came in');
  });

  testWidgets('From a PDF: lines broken on the paper are whole again', (t) async {
    expect(shown((await put(t, '', const TextSelection.collapsed(offset: 0), fromPdf)).rich), [
      'A MADE-UP THEME', 'INTRODUCTION (3 min.)', //
      'Open with a question about rain and the many people who wait for it every year, and say what the theme has to do with it, so that all want to listen.',
      '* Patience is learned, and it takes more than one try to learn it in the way that a farmer does (Prov. 14:29)', 'WHY WE WAIT (10 min.)', 'Farmers wait for rain.', '',
    ]);
  });

  testWidgets('A few words go in where the cursor is, as ever', (t) async {
    expect(shown((await put(t, 'Before\n\nAfter', const TextSelection.collapsed(offset: 3), ' XX ')).rich), ['Bef XX ore', '', 'After']);
    expect(shown((await put(t, 'Before', const TextSelection(baseOffset: 1, extentOffset: 3), 'x', '<p>a <b>b</b></p>')).rich), ['Ba< b|bold>ore']);
    // Lines that say nothing about a shape stay as they are.
    expect(shown((await put(t, '', const TextSelection.collapsed(offset: 0), 'One\nTwo\n1. Not a list')).rich), ['One', 'Two', '1. Not a list']);
    expect(shown((await put(t, 'Before', const TextSelection.collapsed(offset: 3), 'x', '<ul><li>one</li><li>two</li></ul>')).rich), ['Bef', '* one', '* two', 'ore']);
  });

  test('What was marked stays marked, in a colour of Ark\'s; white and grey are nothing', () {
    String? of(String css) => pastedHtml('<p><span style="background:$css">x</span></p>')!.lines.single.pieces.single.style['background'] as String?;
    expect([of('yellow'), of('#ffff00'), of('rgb(0, 255, 0)'), of('white'), of('#f2f2f2'), of('rgba(255,255,0,0)')], ['#F4D35E', '#F4D35E', '#9BCF86', null, null, null]);
  });

  testWidgets('an outline that is a file of his own becomes a study, which is copied a year later', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false, native: TestNative()..phone = true);
    await t.runAsync(() => ark.addOwn('Made-up outline.html', Uint8List.fromList(utf8.encode('<html><body><h1>Keep Waiting</h1><h2>INTRODUCTION (3 min.)</h2><p>Open with <b>rain</b>. (Jas. 5:7)</p><p>• It takes time</p><p>– And help</p><p>– And more</p><h2>CONCLUSION (2 min.)</h2><p>End.</p></body></html>'))));
    Go.of(t.element(find.byType(Dashboard))).publication(ark.own.single.key);
    await settle(t, until: () => find.byTooltip('Make a study of it').evaluate().isNotEmpty || find.textContaining('INTRODUCTION', findRichText: true).evaluate().isNotEmpty || find.text('Keep Waiting').evaluate().isNotEmpty);
    if (find.byTooltip('Make a study of it').evaluate().isEmpty) {
      await t.tap(find.text('Keep Waiting').first);
      await settle(t, until: () => find.byTooltip('Make a study of it').evaluate().isNotEmpty);
    }
    await t.tap(find.byTooltip('Make a study of it'));
    await settle(t);
    await t.tap(find.text(find.text('All of it').evaluate().isEmpty ? 'Make it' : 'All of it'));
    await settle(t, until: () => find.byType(PageEditor).evaluate().isNotEmpty);
    final p = ark.study.pages.single;
    expect(p.title, 'Keep Waiting');
    expect(jsonEncode([for (final r in ark.records.everyone('page')) for (final f in const ['title', 'text', 'rich', 'section', 'under']) r[f]]), isNot(contains('Made-up outline')), reason: 'the file\'s name stays on the device');
    expect(shown(p.rich), ['## INTRODUCTION (3 min.)', 'Open with <rain|bold>. (Jas. 5:7)', '* It takes time', '  * And help', '  * And more', '## CONCLUSION (2 min.)', 'End.']);
    await t.runAsync(() => ark.choose('talk points ${p.id}', '{"CONCLUSION":90}'));
    await t.tap(find.byTooltip('More to do').hitTestable());
    await settle(t);
    await t.tap(find.text('Make a copy'));
    await settle(t, until: () => ark.study.pages.length == 2);
    await settle(t);
    final copy = ark.study.pages.firstWhere((x) => x.id != p.id);
    expect((copy.title, copy.rich.kept), ('${p.title} (copy)', p.rich.kept));
    expect(ark.choice('talk points ${copy.id}', ''), '{"CONCLUSION":90}');
  });

  testWidgets('a PDF of his own becomes a study too', (t) async {
    final ark = await open(t, const Size(390, 844), samples: false, native: TestNative()..phone = true);
    await t.runAsync(() => ark.addOwn('Booklet.pdf', pubs.pdf()));
    Go.of(t.element(find.byType(Dashboard))).publication(ark.own.single.key);
    await settle(t, until: () => find.text('Page 1').evaluate().isNotEmpty);
    await t.tap(find.text('Page 1'));
    await settle(t, until: () => !t.binding.hasScheduledFrame && find.byType(LivePage).evaluate().isNotEmpty && find.byTooltip('Make a study of it').evaluate().isNotEmpty);
    await t.tap(find.byTooltip('Make a study of it'));
    await settle(t);
    await t.tap(find.text(find.text('All of it').evaluate().isEmpty ? 'Make it' : 'All of it'));
    await settle(t, until: () => find.byType(PageEditor).evaluate().isNotEmpty);
    final p = ark.study.pages.single;
    expect(p.title, 'A Made-up Booklet');
    expect(shown(p.rich).first, endsWith('(Rom. 12:2) and the last one is short.'), reason: 'lines of the paper are whole again');
    expect(shown(p.rich).last, 'After the heading comes this.');
  });

  test('numbers stay what they were, also where a list doesn\'t count on from one', () {
    List<String> of(String s) => shown(pastedHtml(s)!);
    expect(of('<ol start="4"><li>Four</li><li>Five</li></ol>'), ['4. Four', '5. Five']);
    expect(pastedHtml('<ol><li>Main one<p>Some words</p></li><li>Main two</li></ol>')!.text, '1. Main one\nSome words\n2. Main two');
    expect(of('<ol><li>One</li></ol><p>Words</p><ol start="2"><li>Two</li></ol>').last, '2. Two');
    expect([for (final l in pastedHtml('<ol><li>One</li><li>Two</li></ol>')!.lines) l.block['list']], ['ordered', 'ordered'], reason: 'a list that counts right stays one');
    const at = 'class="MsoListParagraph" style="mso-list:l0 level1 lfo1"';
    String word(String n, String t) => '<p $at><span style="mso-list:Ignore">$n<span>&nbsp;&nbsp;</span></span>$t</p>';
    expect(of('${word('1.', 'One')}<p>Words</p>${word('2.', 'Two')}'), ['1. One', 'Words', '2. Two']);
    expect(of('<h1 style="mso-list:l0 level1 lfo1"><span style="mso-list:Ignore">2.<span>&nbsp;</span></span>Why it matters</h1><p>x</p>').first, '# 2. Why it matters');
    final a = Article.read(1, '<div class="bodyTxt"><h1>Top</h1><ol><li><p>One</p></li><li><p>Two</p></li></ol><ol start="3"><li><p>Three</p></li></ol></div>', from: '');
    expect([for (final l in studyOf(a.blocks).lines.skip(1)) l.block['list']], ['ordered', 'ordered', 'ordered'], reason: 'one, two, three as in the file');
  });

  test('points with letters stay lines of their own', () {
    final all = wholeLines(const ['1. Farmers wait for the rain in every made-up year', 'a. They know that it will come, as it did before them', 'b) They have seen it come, and go on with the work of', 'year. Then it rains.', 'ii. And we wait']);
    expect(all, ['1. Farmers wait for the rain in every made-up year', 'a. They know that it will come, as it did before them', 'b) They have seen it come, and go on with the work of year. Then it rains.', 'ii. And we wait']);
  });

  test('an outline from Word, or a page, keeps its numbers and steps as a study', () async {
    const w = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"';
    String p(String t, [int? list, int deep = 0]) => '<w:p>${list == null ? '' : '<w:pPr><w:numPr><w:ilvl w:val="$deep"/><w:numId w:val="$list"/></w:numPr></w:pPr>'}<w:r><w:t>$t</w:t></w:r></w:p>';
    String level(int n, String kind) => '<w:lvl w:ilvl="$n"><w:start w:val="1"/><w:numFmt w:val="$kind"/></w:lvl>';
    final z = Archive();
    void put(String name, String s) => z.addFile(ArchiveFile.bytes(name, utf8.encode(s)));
    put('word/document.xml', '<w:document $w><w:body>${p('One', 1)}${p('Under one', 1, 1)}${p('And one more', 1, 1)}${p('Two', 1)}${p('Under two', 1, 1)}${p('A dot', 2)}${p('A dot under it', 2, 1)}${p('In none', 0)}<w:p><w:pPr><w:pStyle w:val="Dots"/></w:pPr><w:r><w:t>By its style</w:t></w:r></w:p></w:body></w:document>');
    put('word/numbering.xml', '<w:numbering $w><w:abstractNum w:abstractNumId="5">${level(0, 'decimal')}${level(1, 'lowerLetter')}</w:abstractNum><w:abstractNum w:abstractNumId="6">${level(0, 'bullet')}${level(1, 'bullet')}</w:abstractNum><w:num w:numId="1"><w:abstractNumId w:val="5"/></w:num><w:num w:numId="2"><w:abstractNumId w:val="6"/></w:num></w:numbering>');
    put('word/styles.xml', '<w:styles $w><w:style w:styleId="Dots"><w:pPr><w:numPr><w:numId w:val="2"/></w:numPr></w:pPr></w:style></w:styles>');
    final a = await OwnPages('docx', ZipEncoder().encodeBytes(z)).article(1, '');
    List<Object?> of(Article a) => [for (final l in studyOf(a.blocks).lines) (l.words, l.block['list'], l.block['indent'] ?? 0)];
    expect(a.blocks.map((b) => b.pid), [1, 2, 3, 4, 5, 6, 7, 8, 9], reason: 'highlights in it stay where they are');
    expect(of(a), [('One', 'ordered', 0), ('Under one', 'ordered', 1), ('And one more', 'ordered', 1), ('Two', 'ordered', 0), ('Under two', 'ordered', 1), ('A dot', 'bullet', 0), ('A dot under it', 'bullet', 1), ('In none', null, 0), ('By its style', 'bullet', 0)]);
    expect(of(Article.read(1, '<body><ol><li>One<ol><li>Under it</li></ol></li><li>Two</li></ol></body>', from: '')), [('One', 'ordered', 0), ('Under it', 'ordered', 1), ('Two', 'ordered', 0)]);
    expect(of(Article.read(1, '<body><ol><li>One<ul><li>Under it</li></ul></li><li>Two</li></ol></body>', from: '')), [('One', 'ordered', 0), ('Under it', 'bullet', 1), ('Two', 'ordered', 0)]);
  });
}
