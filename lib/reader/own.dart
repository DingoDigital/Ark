import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/dart.dart';
import 'package:xml/xml.dart';

import '../jw/place.dart' show catalogued;
import 'article.dart';
import 'jwpub.dart';
import 'pdf.dart';
import 'shelf.dart' show ShelfError;

/// A file someone added themselves. It's encrypted on this device and goes
/// nowhere: neither the file nor its name is ever sent to another device
/// (docs/READER.md).
class OwnFile {
  const OwnFile({required this.key, required this.name, required this.type, required this.size, required this.parts, this.file = '', this.cover, this.language = 0});
  OwnFile.fromJson(Map<String, Object?> j)
      : key = catalogued(j['key']! as String),
        name = j['name']! as String,
        type = j['type']! as String,
        file = j['file']! as String,
        size = j['size']! as int,
        cover = j['cover'] as String?,
        language = j['language'] as int? ?? 0,
        parts = [for (final p in j['parts']! as List) (document: (p as List)[0] as int, title: p[1] as String, path: p[2] as String)];

  /// As `Place.publication` writes it. JW Library's own name for it where that
  /// is known, so its highlights join; otherwise `own-` and a print of the
  /// file, which comes out the same on every device it's added to.
  final String key;
  final String name, type;

  /// Its name in the vault.
  final String file;
  final int size;

  /// JW Library's number for its language; English is 0.
  final int language;
  final String? cover;
  final List<({int document, String title, String path})> parts;

  /// Whether its parts carry JW Library's numbers.
  bool get jw => parts.isNotEmpty && parts.first.document < _first;
  static const _first = 10000000000;

  Map<String, Object?> toJson() => {'key': key, 'name': name, 'type': type, 'file': file, 'size': size, 'cover': cover, if (language != 0) 'language': language, 'parts': [for (final p in parts) [p.document, p.title, p.path]]};
  OwnFile filed(String key, String file) => OwnFile(key: key, name: name, type: type, size: size, parts: parts, file: file, cover: cover, language: language);

  /// Looks through a file that's being added. Says in plain words what's wrong
  /// if Ark can't show it.
  static Future<OwnFile> read(String called, Uint8List bytes, {String? print}) async {
    final dot = called.lastIndexOf('.'), type = dot < 0 ? '' : called.substring(dot + 1).toLowerCase(), stem = dot < 1 ? called : called.substring(0, dot);
    print ??= printOf(bytes);
    final key = 'own-${print.substring(0, 12)}|0', base = _first + int.parse(print.substring(0, 9), radix: 16) * 10000;
    Future<OwnFile> whole() async {
      final a = await OwnPages(type, bytes).article(base + 1, '');
      if (a.blocks.every((b) => b.text.trim().isEmpty)) throw const ShelfError('There are no words in this file that Ark can show.');
      return OwnFile(key: key, name: stem, type: type, size: bytes.length, parts: [(document: base + 1, title: a.title.isEmpty ? stem : a.title, path: '')]);
    }

    switch (type) {
      case 'docx' || 'txt' || 'html' || 'htm':
        return whole();
      case 'epub':
        return _epub(stem, bytes, key, base);
      case 'pdf':
        final pdf = PdfPages(bytes);
        try {
          final titles = await pdf.titles();
          return OwnFile(key: key, name: stem, type: type, size: bytes.length, parts: [for (final (i, t) in titles.indexed) (document: base + i + 1, title: t, path: '$i')], cover: 'front');
        } finally {
          await pdf.close();
        }
      case 'jwpub':
        final a = JwPub(bytes).about();
        return OwnFile(key: catalogued('${a.symbol}|${a.issue}'), name: a.name, type: type, size: bytes.length, parts: [for (final p in a.parts) (document: p.document, title: p.title, path: '')], cover: a.cover, language: a.language);
      default:
        throw const ShelfError('Ark opens PDF, .jwpub, EPUB, Word (.docx), text and web page (.html) files.');
    }
  }

  /// The same on every device, whatever the file is called.
  static String printOf(Uint8List bytes) => [for (final b in const DartSha256().hashSync(bytes).bytes) b.toRadixString(16).padLeft(2, '0')].join();

  static Future<OwnFile> _epub(String stem, Uint8List bytes, String key, int base) async {
    final zip = OwnPages('epub', bytes);
    if ((zip.text('META-INF/encryption.xml') ?? '').contains(RegExp(r'\.x?html?["#]'))) throw const ShelfError('This file is locked by its maker, so Ark can\'t open it.');
    final all = zip.names;
    // Laid out like jw.org's own: the pages carry JW Library's numbers.
    final toc = zip.text('OEBPS/toc.xhtml') ?? '', first = toc.contains('</nav>') ? toc.substring(0, toc.indexOf('</nav>')) : toc;
    final jw = [
      for (final m in RegExp(r'<a [^>]*href="(\d{4,10})\.xhtml"[^>]*>(.*?)</a>', dotAll: true).allMatches(first))
        if (all.contains('OEBPS/${m[1]}.xhtml') && int.parse(m[1]!) < _first) (document: int.parse(m[1]!), title: _plain(m[2]!), path: 'OEBPS/${m[1]}.xhtml'),
    ];
    try {
      final root = XmlDocument.parse(zip.text('META-INF/container.xml')!).findAllElements('rootfile', namespaceUri: '*').first.getAttribute('full-path')!;
      final opf = XmlDocument.parse(zip.text(root)!), at = Uri(path: root);
      String to(String href) => Uri.decodeComponent(at.resolve(href).path);
      final items = {for (final i in opf.findAllElements('item', namespaceUri: '*')) i.getAttribute('id') ?? '': i};
      final named = opf.findAllElements('title', namespaceUri: '*').firstOrNull?.innerText.trim() ?? '';
      final pointed = items[opf.findAllElements('meta', namespaceUri: '*').where((m) => m.getAttribute('name') == 'cover').firstOrNull?.getAttribute('content')];
      final front = items.values.where((i) => (i.getAttribute('properties') ?? '').split(' ').contains('cover-image')).firstOrNull ?? pointed;
      final cover = front?.getAttribute('href') == null ? all.where((n) => n.contains('_cvr')).firstOrNull : to(front!.getAttribute('href')!);
      var parts = jw;
      if (parts.isEmpty) {
        final titles = <String, String>{};
        for (final i in items.values) {
          final href = i.getAttribute('href');
          if (href == null) continue;
          final nav = (i.getAttribute('properties') ?? '').split(' ').contains('nav'), ncx = i.getAttribute('media-type') == 'application/x-dtbncx+xml';
          if (!nav && !ncx) continue;
          final from = Uri(path: to(href)), words = zip.text(to(href)) ?? '';
          for (final m in RegExp(nav ? r'<a [^>]*href="([^"#]+)[^"]*"[^>]*>(.*?)</a>()' : r'<text>(.*?)</text>.*?<content [^>]*src="([^"#]+)()', dotAll: true).allMatches(words)) {
            titles.putIfAbsent(Uri.decodeComponent(from.resolve(nav ? m[1]! : m[2]!).path), () => _plain(nav ? m[2]! : m[1]!));
          }
        }
        parts = [];
        for (final (i, r) in opf.findAllElements('itemref', namespaceUri: '*').indexed) {
          final item = items[r.getAttribute('idref')], href = item?.getAttribute('href');
          if (href == null || !all.contains(to(href)) || (item!.getAttribute('properties') ?? '').split(' ').contains('nav')) continue;
          final a = await zip.article(base + i + 1, to(href)), words = a.blocks.where((b) => b.text.trim().isNotEmpty).firstOrNull;
          if (words == null) continue; // only a cover
          final t = titles[to(href)] ?? '', start = words.text.trim();
          parts.add((document: base + i + 1, title: t.isNotEmpty ? t : a.title.isNotEmpty ? a.title : start.length > 60 ? '${start.substring(0, 60)}…' : start, path: to(href)));
        }
      }
      if (parts.isEmpty) throw const ShelfError('There are no words in this file that Ark can show.');
      // jw.org names its files after the publication: `lff_E.epub`.
      final symbol = jw.isEmpty ? null : RegExp(r'^([A-Za-z0-9-]+)_[A-Z]{1,4}$').firstMatch(stem)?[1];
      return OwnFile(key: symbol == null ? key : '$symbol|0', name: named.isEmpty ? stem : named, type: 'epub', size: bytes.length, parts: parts, cover: cover);
    } on ShelfError {
      rethrow;
    } catch (_) {
      throw const ShelfError('This EPUB couldn\'t be read. It may be damaged.');
    }
  }

  static String _plain(String s) => s.replaceAll(RegExp('<[^>]*>'), '').replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&nbsp;', ' ').replaceAll('\u200b', '').replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// What's inside such a file, held in memory only while it's open.
class OwnPages {
  OwnPages(this.type, this._bytes) {
    if (type == 'pdf') pdf = PdfPages(_bytes);
    if (type == 'jwpub') _in.addAll((_pub = JwPub(_bytes)).files);
    if (type != 'epub' && type != 'docx') return;
    try {
      for (final f in ZipDecoder().decodeBytes(_bytes)) {
        if (f.isFile) _in[f.name] = f;
      }
    } catch (_) {
      throw const ShelfError('This file couldn\'t be read. It may be damaged.');
    }
  }

  /// Unpacked beside the screen: such a file can be a hundred MB.
  static Future<OwnPages> open(String type, Uint8List bytes, {int large = 400000}) async => type == 'pdf' || bytes.length < large ? OwnPages(type, bytes) : Isolate.run(() => OwnPages(type, bytes));

  /// A publication whose words are kept, and its pictures elsewhere.
  OwnPages.pack(JwPub this._pub)
      : type = 'jwpub',
        _bytes = Uint8List(0);
  final String type;
  final Uint8List _bytes;
  final _in = <String, ArchiveFile>{};
  PdfPages? pdf;
  JwPub? _pub;

  /// Lets go of what's held outside Dart.
  void close() => pdf?.close().ignore();
  Set<String> get names => _in.keys.toSet();
  late final places = _pub?.places() ?? const [];

  Uint8List? part(String path) {
    final f = _in[path];
    return f == null || f.size > 80000000 ? null : f.readBytes();
  }

  String? text(String path) => part(path) == null ? null : _words(part(path)!);

  static String _words(Uint8List b) {
    if (b.length > 1 && (b[0] == 0xFF && b[1] == 0xFE || b[0] == 0xFE && b[1] == 0xFF)) {
      final little = b[0] == 0xFF;
      return String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) little ? b[i] | b[i + 1] << 8 : b[i] << 8 | b[i + 1]]);
    }
    final from = b.length > 2 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF ? Uint8List.sublistView(b, 3) : b;
    try {
      return utf8.decode(from);
    } on FormatException {
      return latin1.decode(from);
    }
  }

  Future<Article> article(int id, String path) async => switch (type) {
        'pdf' => await pdf!.article(id, int.parse(path)),
        'jwpub' => Article.read(id, await _pub!.page(id), from: ''),
        'epub' => Article.read(id, text(path) ?? (throw const ShelfError('That part isn\'t in the file.')), from: path),
        'docx' => Article.read(id, _docx(), from: ''),
        'txt' => Article.read(id, _plain(_words(_bytes)), from: ''),
        _ => Article.read(id, _words(_bytes), from: ''),
      };

  static String _safe(String s) => const HtmlEscape().convert(s);

  /// A blank line parts paragraphs; without any, every line is one.
  static String _plain(String s) {
    final t = s.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim(), all = t.contains(RegExp(r'\n[ \t]*\n')) ? t.split(RegExp(r'\n(?:[ \t]*\n)+')) : t.split('\n');
    return '<body>${[for (final p in all) if (p.trim().isNotEmpty) '<p>${_safe(p.trim()).replaceAll('\n', '<br/>')}</p>'].join()}</body>';
  }

  /// A Word document's words, headings, lists and pictures.
  String _docx() {
    final XmlDocument doc, links;
    try {
      doc = XmlDocument.parse(text('word/document.xml')!);
      links = XmlDocument.parse(text('word/_rels/document.xml.rels') ?? '<none/>');
    } catch (_) {
      throw const ShelfError('This Word file couldn\'t be read. It may be damaged or have a password.');
    }
    final to = {for (final r in links.findAllElements('Relationship', namespaceUri: '*')) if (r.getAttribute('TargetMode') != 'External') r.getAttribute('Id'): r.getAttribute('Target') ?? ''};
    String? at(XmlElement e, String name) => e.attributes.where((a) => a.name.local == name).firstOrNull?.value;
    XmlElement? child(XmlElement? e, String name) => e?.childElements.where((x) => x.name.local == name).firstOrNull;
    bool on(XmlElement? p, String name) => child(p, name) != null && !const {'0', 'false'}.contains(at(child(p, name)!, 'val'));
    XmlDocument part(String name) {
      try {
        return XmlDocument.parse(text('word/$name.xml') ?? '<none/>');
      } catch (_) {
        return XmlDocument.parse('<none/>'); // without it a list has dots
      }
    }

    // Its lists: what each level of one begins with (null: a dot), and how far it has counted.
    String val(XmlElement? e, String name) => child(e, name) == null ? '' : at(child(e, name)!, 'val') ?? '';
    final lists = <String, (String, Map<int, int?>)>{}, kinds = <String, Map<int, int?>>{}, counted = <String, Map<int, int>>{};
    for (final e in part('numbering').rootElement.childElements) {
      if (e.name.local == 'abstractNum') {
        kinds[at(e, 'abstractNumId') ?? ''] = {for (final l in e.childElements) if (l.name.local == 'lvl') int.tryParse(at(l, 'ilvl') ?? '') ?? 0: const {'bullet', 'none'}.contains(val(l, 'numFmt')) ? null : int.tryParse(val(l, 'start')) ?? 1};
      } else if (e.name.local == 'num') {
        final of = val(e, 'abstractNumId'), id = at(e, 'numId') ?? '', own = {for (final o in e.childElements) if (o.name.local == 'lvlOverride' && child(o, 'startOverride') != null) int.tryParse(at(o, 'ilvl') ?? '') ?? 0: int.tryParse(val(o, 'startOverride'))};
        // One that starts anew counts by itself; others go on with the same count.
        lists[id] = (own.isEmpty ? of : 'num $id', {...?kinds[of], for (final o in own.entries) if (kinds[of]?[o.key] != null) o.key: o.value});
      }
    }
    final styled = {for (final s in part('styles').rootElement.childElements) (at(s, 'styleId') ?? '').toLowerCase(): ?child(child(s, 'pPr'), 'numPr')};
    String item(XmlElement n, String style) {
      final id = val(n, 'numId').isEmpty ? val(styled[style], 'numId') : val(n, 'numId'), deep = int.tryParse(val(n, 'ilvl')) ?? 0, l = lists[id], from = l?.$2[deep];
      if (from == null) return '<li ark-step="$deep">';
      final count = counted[l!.$1] ??= {};
      count.removeWhere((k, _) => k > deep);
      return '<li ark-step="$deep" ark-n="${count[deep] = (count[deep] ?? from - 1) + 1}">';
    }

    final out = StringBuffer('<body>');
    void run(XmlElement r, StringBuffer b) {
      final p = child(r, 'rPr'), bold = on(p, 'b'), italic = on(p, 'i');
      if (on(p, 'vanish')) return;
      b.write('${bold ? '<b>' : ''}${italic ? '<i>' : ''}');
      for (final x in r.childElements) {
        switch (x.name.local) {
          case 't':
            b.write(_safe(x.innerText));
          case 'tab':
            b.write(' ');
          case 'noBreakHyphen':
            b.write('-');
          case 'br' || 'cr' when at(x, 'type') != 'page':
            b.write('<br/>');
          case 'drawing':
            final id = x.descendantElements.where((d) => d.name.local == 'blip').map((d) => at(d, 'embed')).firstOrNull;
            if (to[id] case final String t) b.write('<img src="${_safe(t.startsWith('/') ? t.substring(1) : 'word/$t')}"/>');
        }
      }
      b.write('${italic ? '</i>' : ''}${bold ? '</b>' : ''}');
    }

    void inside(XmlElement e, StringBuffer b) {
      for (final x in e.childElements) {
        switch (x.name.local) {
          case 'r':
            run(x, b);
          case 'hyperlink' || 'ins' || 'smartTag' || 'sdt' || 'sdtContent' || 'fldSimple':
            inside(x, b);
        }
      }
    }

    void walk(XmlElement e) {
      for (final x in e.childElements) {
        if (x.name.local == 'p') {
          final p = child(x, 'pPr'), style = (child(p, 'pStyle') == null ? '' : at(child(p, 'pStyle')!, 'val') ?? '').toLowerCase(), b = StringBuffer();
          inside(x, b);
          final tag = style == 'title' || style == 'heading1' ? 'h1' : style.startsWith('heading') || style == 'subtitle' ? 'h2' : 'p';
          final list = child(p, 'numPr') ?? styled[style];
          // List 0 is Word's way of saying that it's in none.
          out.write(tag == 'p' && list != null && val(list, 'numId') != '0' && '$b'.trim().isNotEmpty ? '${item(list, style)}<p>$b</p></li>' : '<$tag>$b</$tag>');
        } else if (x.name.local != 'sectPr') {
          walk(x);
        }
      }
    }

    final body = doc.descendantElements.where((x) => x.name.local == 'body').firstOrNull;
    if (body != null) walk(body);
    return '$out</body>';
  }
}
