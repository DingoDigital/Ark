import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../jw/place.dart';
import 'article.dart';
import 'own.dart';
import 'pdf.dart';
import 'quote.dart';

/// Publications from jw.org's public EPUB files, opened a page at a time: only
/// the part of the file that's being read crosses the network, and it's kept
/// for next time (docs/READER.md). Public text only; nothing of yours is here.
class Shelf {
  Shelf(this.folder, {Future<Uint8List> Function(Uri, {int? from, int? to})? get}) : _get = get ?? _web;
  final String folder;
  final Future<Uint8List> Function(Uri, {int? from, int? to}) _get;
  final _open = <String, Future<Volume>>{};
  final _pages = <String, Future<Article>>{};

  /// Files added on this device, and how to read one. They're never fetched,
  /// never counted in [room], and never tidied away.
  Map<String, OwnFile> own = const {};
  Future<Uint8List> Function(String file)? ownBytes;

  /// Opens what was opened before afresh, after a file came or went.
  void forget(String publication) {
    _let(publication);
    _pages.removeWhere((k, _) => k.startsWith('$publication '));
  }

  /// The files of one's own that are open: whole in memory, so only a few.
  final _held = <String>[];
  void _hold(String publication) {
    _held
      ..remove(publication)
      ..add(publication);
    while (_held.length > 2) {
      _let(_held.first);
    }
  }

  void _let(String publication) {
    _held.remove(publication);
    _open.remove(publication)?.then((v) => v._inside?.close()).ignore();
  }

  /// How much may be kept, in MB.
  int room = 300;

  static final _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..maxConnectionsPerHost = 6;

  static Future<Uint8List> _web(Uri u, {int? from, int? to}) async {
    if (u.scheme != 'https' || !u.host.endsWith('.jw-cdn.org')) throw const ShelfError('That isn\'t a jw.org address.');
    try {
      final q = await _client.getUrl(u);
      if (from != null) q.headers.set('range', 'bytes=$from-$to');
      final a = await q.close().timeout(const Duration(seconds: 20));
      if (a.statusCode != (from == null ? 200 : 206)) {
        await a.drain<void>();
        if (a.statusCode == 404) throw const NotOffered();
        throw ShelfError('jw.org answered ${a.statusCode}. Try again in a moment.');
      }
      final all = BytesBuilder(copy: false);
      await a.timeout(const Duration(seconds: 20)).forEach(all.add);
      return all.takeBytes();
    } on ShelfError {
      rethrow;
    } catch (_) {
      throw const ShelfError('No connection to jw.org. What you opened before still opens.');
    }
  }

  static final _safe = RegExp(r'^[A-Za-z0-9-]+$');
  String _dir(String publication) {
    final [symbol, issue] = publication.split('|');
    if (!_safe.hasMatch(symbol)) throw const NotOffered();
    return '$folder/$symbol-${int.parse(issue)}';
  }

  /// [publication] as [Place.publication] writes it: `w|20251200`.
  Future<Volume> open(String publication) => _once(_open, publication, () async {
        if (own[publication] case final OwnFile f) {
          final v = await _own(f);
          _hold(publication);
          return v;
        }
        if (publication.startsWith('own-')) throw const ShelfError('This file isn\'t on this device. Add it here in the Library, and what you marked shows on it again.');
        final dir = _dir(publication), kept = File('$dir/index.json');
        if (await kept.exists()) {
          try {
            return Volume._(publication, jsonDecode(await kept.readAsString()) as Map<String, Object?>);
          } catch (_) {} // damaged: fetched again
        }
        final [symbol, issue] = publication.split('|');
        final n = int.parse(issue), dated = n == 0 ? '' : '&issue=${n % 100 == 0 ? n ~/ 100 : n}';
        final about = jsonDecode(utf8.decode(await _get(Uri.parse('https://b.jw-cdn.org/apis/pub-media/GETPUBMEDIALINKS?output=json&langwritten=E&alllangs=0&fileformat=EPUB&pub=$symbol$dated'))));
        final epubs = switch (about) { {'files': {'E': {'EPUB': final List l}}} => l, _ => null };
        if (epubs == null || epubs.isEmpty) throw const NotOffered();
        final f = epubs.first as Map, size = f['filesize'] as int, url = Uri.parse((f['file'] as Map)['url'] as String);
        final parts = await _index(url, size);
        final v = <String, Object?>{'url': '$url', 'size': size, 'parts': parts, 'name': '${(about as Map)['pubName']}'};
        final toc = utf8.decode(await _part(url, size, parts['OEBPS/toc.xhtml'] ?? (throw const NotOffered())));
        final first = toc.contains('</nav>') ? toc.substring(0, toc.indexOf('</nav>')) : toc;
        v['toc'] = [
          for (final m in RegExp(r'<a [^>]*href="(\d+)(-split\d+)?\.xhtml"[^>]*>(.*?)</a>', dotAll: true).allMatches(first))
            if (m[2] == null) [int.parse(m[1]!), _plain(m[3]!)],
        ];
        v['cover'] = parts.keys.where((k) => k.startsWith('OEBPS/images/') && k.contains('_cvr')).firstOrNull;
        await _keep(kept, utf8.encode(jsonEncode(v)));
        return Volume._(publication, v);
      });

  Future<Volume> _own(OwnFile f) async => Volume._own(f, OwnPages(f.type, await ownBytes!(f.file)));

  /// The front of [publication], without keeping a whole file open for it.
  Future<Uint8List> front(String publication) async {
    final f = own[publication];
    if (f == null || _open.containsKey(publication)) return cover(await open(publication));
    final v = await _own(f);
    try {
      return await cover(v);
    } finally {
      v._inside!.close();
    }
  }

  static String _plain(String s) => s.replaceAll(RegExp('<[^>]*>'), '').replaceAll('&amp;', '&').replaceAll('&nbsp;', ' ').replaceAll('\u200b', '').replaceAll(RegExp(r'\s+'), ' ').trim();

  Future<T> _once<T>(Map<String, Future<T>> open, String key, Future<T> Function() make) {
    final had = open[key];
    if (had != null) return had;
    final now = open[key] = make();
    now.then((_) {}, onError: (_) {
      open.remove(key);
    }); // so trying again tries again
    return now;
  }

  Future<Article> article(Volume v, int id) => _once(_pages, '${v.key} $id', () async {
        if (v._inside case final OwnPages p) return p.article(id, v._paths[id] ?? (throw const ShelfError('That part isn\'t in the file.')));
        return _read(id, await _file(v, '$id.xhtml', 'OEBPS/$id.xhtml'));
      });

  /// On its own, so that nothing but the page goes to the other thread.
  static Future<Article> _read(int id, Uint8List bytes) => Isolate.run(() => Article.read(id, utf8.decode(bytes)));

  static final _number = RegExp(r'^\D{0,9}(\d{1,3})(?!\d|:|-)');

  /// The article each printed page starts in.
  Future<Map<int, int>> _pagesOf(Volume v) async {
    final page = utf8.decode(await _file(v, 'toc.xhtml', 'OEBPS/toc.xhtml')), at = page.indexOf('page-list');
    return {if (at > 0) for (final m in RegExp(r'<a [^>]*href="(\d+)\.xhtml#page(\d+)"').allMatches(page, at)) int.parse(m[2]!): int.parse(m[1]!)};
  }

  /// Looks up what [c] says. Throws a [ShelfError] in plain words.
  Future<Quote> find(PubCite c) async {
    final Volume v;
    try {
      v = await open(c.publication);
    } on NotOffered {
      if (c.page == null || c.document != null || c.publication.endsWith('|0')) rethrow;
      return _printed(c);
    }
    final docs = <int>[];
    Map<int, int> pages = const {};
    if (c.document != null) {
      docs.add(c.document!);
    } else if (c.part != null) {
      final places = v._inside?.places ?? const [];
      docs.addAll(places.where((p) => p.chapter == c.part).map((p) => p.document).take(1));
      if (docs.isEmpty) docs.addAll(v.contents.where((e) => int.tryParse(_number.firstMatch(e.title)?[1] ?? '') == c.part).map((e) => e.document).take(1));
    } else if (c.page != null) {
      if (v._inside case final OwnPages own) {
        docs.addAll((own.places.where((p) => p.first <= c.page! && p.last >= c.page!).toList()..sort((a, b) => (a.last - a.first).compareTo(b.last - b.first))).map((p) => p.document));
      } else {
        pages = await _pagesOf(v);
        // A paragraph on a page where the next article starts can be in either.
        docs.addAll({?pages[c.page], ?pages[c.page! + 1]});
      }
    }
    // The EPUBs of 2012 to 2015 are laid out without numbers.
    if (docs.isEmpty && c.page != null && !v.own && !c.publication.endsWith('|0')) return _printed(c);
    if (docs.isEmpty) throw const ShelfError('Ark couldn\'t find that place in it.');
    Quote quote(int document, Article a, List<Block> blocks) => Quote(v.name, v.contents.where((e) => e.document == document).firstOrNull?.title ?? a.title, document, a, [for (final b in blocks) if (b.kind != BlockKind.answer) b], paragraph: blocks.length == a.blocks.length ? null : blocks.map((b) => b.pid).nonNulls.firstOrNull);
    bool shown(Block b) => b.kind != BlockKind.question && b.kind != BlockKind.picture;
    Article? start;
    for (final d in docs) {
      final a = await article(v, d);
      start ??= a;
      int at(int? pid) => a.blocks.indexWhere((b) => b.pid == pid);
      if (c.first != null && at(c.first) >= 0) {
        final z = at(c.last);
        return quote(d, a, a.blocks.sublist(at(c.first), max(z, at(c.first)) + 1).where(shown).toList());
      }
      if (c.from == null) break;
      final i = a.blocks.indexWhere((b) => b.printed == c.from);
      var z = a.blocks.lastIndexWhere((b) => (b.printed ?? 999) <= (c.to ?? c.from!));
      // The points that belong to it have no number.
      while (z >= 0 && z + 1 < a.blocks.length && a.blocks[z + 1].printed == null && !a.blocks[z + 1].boxed && const {BlockKind.item, BlockKind.text}.contains(a.blocks[z + 1].kind)) {
        z++;
      }
      if (i >= 0) return quote(d, a, a.blocks.sublist(i, max(i, z) + 1).where(shown).toList());
    }
    // The whole article, or from where the page starts to where it ends.
    final a = start!, i = a.blocks.indexWhere((b) => b.pid != null && b.pid == a.pages[c.page]);
    if (c.page == null || i < 0) return quote(docs.first, a, a.blocks);
    if (c.from != null && a.blocks.every((b) => b.printed == null)) {
      // Without numbers they're counted from the top of the page.
      final on = a.blocks.sublist(i).where((b) => b.kind == BlockKind.text || b.kind == BlockKind.item).skip(c.from! - 1).take(c.to! - c.from! + 1).toList();
      if (on.isNotEmpty) return quote(docs.first, a, on);
    }
    final next = a.pages[(c.pageTo ?? c.page!) + 1], z = next == null ? a.blocks.length : a.blocks.indexWhere((b) => b.pid == next);
    return quote(docs.first, a, a.blocks.sublist(i, z <= i ? min(i + 3, a.blocks.length) : z).where(shown).toList());
  }

  /// The issues of 2011 to 2015 are read from their PDF. There the page is looked up, with the pages around it.
  Future<Quote> _printed(PubCite c) async {
    final kept = File('${_dir(c.publication)}/issue.pdf'), about = File('${_dir(c.publication)}/issue.json');
    String name;
    Uint8List bytes;
    if (await kept.exists() && await about.exists()) {
      name = await about.readAsString();
      bytes = await kept.readAsBytes();
      kept.setLastModified(DateTime.now()).ignore();
    } else {
      final [symbol, issue] = c.publication.split('|');
      final n = int.parse(issue), found = jsonDecode(utf8.decode(await _get(Uri.parse('https://b.jw-cdn.org/apis/pub-media/GETPUBMEDIALINKS?output=json&langwritten=E&alllangs=0&fileformat=PDF&pub=$symbol&issue=${n % 100 == 0 ? n ~/ 100 : n}'))));
      final pdfs = switch (found) { {'files': {'E': {'PDF': final List l}}} => l, _ => null };
      if (pdfs == null || pdfs.isEmpty || (pdfs.first as Map)['filesize'] as int > 40000000) throw const NotOffered();
      name = '${(found as Map)['pubName']}';
      bytes = await _get(Uri.parse(((pdfs.first as Map)['file'] as Map)['url'] as String));
      await _keep(kept, bytes);
      await _keep(about, utf8.encode(name));
    }
    final pdf = PdfPages(bytes), all = <Block>[], cited = <Block>[], last = c.pageTo ?? c.page!;
    try {
      final many = (await pdf.titles()).length;
      if (c.page! < 1 || c.page! > many) throw const ShelfError('Ark couldn\'t find that place in it.');
      for (var p = max(1, c.page! - 2); p <= min(many, last + 2); p++) {
        for (final b in (await pdf.article(0, p - 1)).blocks) {
          // The line at the top and bottom of every page says nothing here.
          if (b.text.contains(_running) || b.text.trim().length < 3) continue;
          final now = Block(b.kind, pid: all.length + 1, runs: b.runs);
          all.add(now);
          if (p >= c.page! && p <= last) cited.add(now);
        }
      }
    } finally {
      await pdf.close();
    }
    if (c.from != null) {
      // Each paragraph begins with its number.
      int at(int n, [int from = 0]) => cited.indexWhere((b) => RegExp('(?:^|[\u201d.?!] )$n(?:[,–-] ?\\d+)? [^\\d.]').hasMatch(b.text) && b.kind == BlockKind.text, from);
      final a = at(c.from!), z = a < 0 ? -1 : at((c.to ?? c.from!) + 1, a + 1);
      if (a >= 0) cited.replaceRange(0, cited.length, cited.sublist(a, z > a ? z : min(a + 2, cited.length)));
    }
    if (cited.isEmpty) throw const ShelfError('Ark couldn\'t find that place in it.');
    return Quote(name, last == c.page ? 'page ${c.page}' : 'pages ${c.page}-$last', 0, Article(0, all, const {}), cited);
  }

  static final _running = RegExp(r'^(?:\d{1,3} )?(?:THE WATCHTOWER|Awake!)\b.{0,40}\d{4}(?: \d{1,3})?$|^w\d\d \d\d/\d\d|^[A-Z][A-Za-z]{2,8} (?:\d{1,2}, )?\d{4} \d{1,3}$', caseSensitive: false);

  Future<Uint8List> picture(Volume v, String src) => v._inside != null ? _file(v, '', src) : _file(v, src.split('/').last, 'OEBPS/$src');
  Future<Uint8List> cover(Volume v) => v._inside?.pdf != null ? v._inside!.pdf!.front() : v.cover == null ? throw const NotOffered() : _file(v, 'cover.jpg', v.cover!);

  /// Whether this page was read before, so it opens without a connection.
  bool has(Volume v, int id) => v._inside != null || File('${_dir(v.key)}/$id.xhtml').existsSync();

  Future<Uint8List> _file(Volume v, String name, String inside) async {
    if (v._inside case final OwnPages p) return p.part(inside) ?? (throw const NotOffered());
    if (name.contains('..') || name.contains(RegExp(r'[/\\:]'))) throw const NotOffered();
    final f = File('${_dir(v.key)}/$name');
    if (await f.exists()) {
      f.setLastModified(DateTime.now()).ignore(); // so the oldest go first
      return f.readAsBytes();
    }
    final bytes = await _part(v._url, v._size, v._parts[inside] ?? (throw const NotOffered()));
    await _keep(f, bytes);
    return bytes;
  }

  static Future<void> _keep(File f, List<int> bytes) async {
    await f.parent.create(recursive: true);
    final part = File('${f.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(f.path);
  }

  // The zip, read from afar: its list of contents is at the end of the file.

  Future<Map<String, List<int>>> _index(Uri u, int size) async {
    final from = max(0, size - 60000);
    var tail = await _get(u, from: from, to: size - 1), base = from;
    var end = tail.length - 22;
    int u32(Uint8List b, int i) => b[i] | b[i + 1] << 8 | b[i + 2] << 16 | b[i + 3] << 24;
    int u16(Uint8List b, int i) => b[i] | b[i + 1] << 8;
    while (end >= 0 && u32(tail, end) != 0x06054b50) {
      end--;
    }
    if (end < 0) throw const NotOffered();
    final many = u16(tail, end + 10), length = u32(tail, end + 12), start = u32(tail, end + 16);
    if (start < base) {
      tail = await _get(u, from: start, to: start + length - 1);
      base = start;
    }
    final out = <String, List<int>>{};
    var i = start - base;
    for (var n = 0; n < many && u32(tail, i) == 0x02014b50; n++) {
      final name = u16(tail, i + 28);
      out[utf8.decode(tail.sublist(i + 46, i + 46 + name))] = [u32(tail, i + 42), u32(tail, i + 20), u16(tail, i + 10), name];
      i += 46 + name + u16(tail, i + 30) + u16(tail, i + 32);
    }
    return out;
  }

  Future<Uint8List> _part(Uri u, int size, List<int> p) async {
    final [at, length, method, name] = p;
    var b = await _get(u, from: at, to: min(size, at + 30 + name + 300 + length) - 1);
    final skip = 30 + (b[26] | b[27] << 8) + (b[28] | b[29] << 8);
    if (skip + length > b.length) b = await _get(u, from: at, to: at + skip + length - 1);
    final packed = Uint8List.sublistView(b, skip, skip + length);
    return method == 0 ? Uint8List.fromList(packed) : Uint8List.fromList(Inflate(packed).getBytes());
  }

  /// How much is kept, in bytes.
  Future<int> kept() async {
    var n = 0;
    if (!await Directory(folder).exists()) return 0;
    await for (final f in Directory(folder).list(recursive: true)) {
      if (f is File) n += await f.length();
    }
    return n;
  }

  /// Drops what was read longest ago until the rest fits in [room].
  Future<void> tidy() async {
    if (!await Directory(folder).exists()) return;
    final all = [for (final f in await Directory(folder).list(recursive: true).toList()) if (f is File && !f.path.endsWith('index.json')) (f, await f.stat())]
      ..sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    var over = all.fold(0, (n, f) => n + f.$2.size) - room * 1000000;
    for (final (f, s) in all) {
      if (over <= 0) break;
      await f.delete();
      over -= s.size;
    }
  }

  Future<void> clear() async {
    _open.clear();
    _pages.clear();
    if (await Directory(folder).exists()) await Directory(folder).delete(recursive: true);
  }

  // The meetings, week by week

  static const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  static final _date = RegExp('(${_months.join('|')}) (\\d{1,2})(?!\\d)');

  static DateTime mondayOf(DateTime day) => DateTime(day.year, day.month, day.day - (day.weekday - 1));

  /// The Monday that "January 26–February 1" starts with. The year is the one
  /// that suits the issue: a Watchtower is studied two months later.
  static DateTime? _monday(String words, String publication) {
    final m = _date.firstMatch(words), issue = int.parse(publication.split('|')[1]) ~/ 100;
    if (m == null || issue == 0) return null;
    final about = DateTime(issue ~/ 100, issue % 100, publication.startsWith('w|') ? 75 : 30);
    int off(DateTime d) => d.difference(about).inDays.abs();
    final all = [for (final y in [-1, 0, 1]) DateTime(about.year + y, _months.indexOf(m[1]!) + 1, int.parse(m[2]!))]..sort((a, b) => off(a).compareTo(off(b)));
    return mondayOf(all.first);
  }

  /// What one issue has for each week. Empty for everything but the study
  /// Watchtower and the workbook.
  Future<List<Meeting>> weeks(Volume v) async {
    final symbol = v.key.split('|').first;
    if (symbol == 'mwb') {
      return [for (final e in v.contents) if (_date.matchAsPrefix(e.title) != null) if (_monday(e.title, v.key) case final DateTime d) Meeting(v.key, e.document, e.title, d)];
    }
    final list = symbol == 'w' ? v.contents.where((e) => e.title == 'Table of Contents').firstOrNull : null;
    if (list == null) return const [];
    final page = utf8.decode(await _file(v, '${list.document}.xhtml', 'OEBPS/${list.document}.xhtml'));
    return [
      for (final m in RegExp(r'<h3[^>]*>(.*?)</h3>\s*<p.*?href="(\d+)\.xhtml"[^>]*>(.*?)</a>', dotAll: true).allMatches(page))
        if (_monday(_plain(m[1]!), v.key) case final DateTime d) Meeting(v.key, int.parse(m[2]!), _plain(m[3]!), d),
    ];
  }

  /// What's studied in the week of [monday]: `w` or `mwb`. Null if there's
  /// nothing, or it isn't out yet.
  Future<Meeting?> meeting(String symbol, DateTime monday) async {
    ShelfError? wrong;
    for (final back in symbol == 'w' ? const [2, 3, 1] : [monday.month.isEven && monday.year > 2020 ? 1 : 0, 1, -1]) {
      final d = DateTime(monday.year, monday.month - back);
      try {
        final hit = (await weeks(await open('$symbol|${d.year}${'${d.month}'.padLeft(2, '0')}00'))).where((m) => m.monday == monday).firstOrNull;
        if (hit != null) return hit;
      } on NotOffered {
        continue;
      } on ShelfError catch (e) {
        wrong = e;
      }
    }
    return wrong == null ? null : throw wrong;
  }

  /// The workbook's part and the Watchtower article of the week of [day].
  /// Either can be missing.
  Future<List<Meeting>> week(DateTime day) async {
    final monday = mondayOf(day);
    return [for (final m in await Future.wait([for (final s in const ['mwb', 'w']) meeting(s, monday).onError((_, _) => null)])) ?m];
  }
}

/// One week's part of a meeting.
class Meeting {
  const Meeting(this.publication, this.document, this.title, this.monday);
  final String publication, title;
  final int document;
  final DateTime monday;
  bool get workbook => publication.startsWith('mwb');
  String get name => workbook ? 'Meeting workbook' : 'Watchtower study';
}

class ShelfError implements Exception {
  const ShelfError(this.message);
  final String message;
}

/// jw.org has no EPUB of it (or not in this form).
class NotOffered extends ShelfError {
  const NotOffered() : super('jw.org doesn\'t offer this one as readable text. If you have the file, add it in the Library.');
}

/// One publication: what's in it, and where in the file.
class Volume {
  Volume._(this.key, Map<String, Object?> v)
      : name = v['name']! as String,
        cover = v['cover'] as String?,
        _inside = null,
        _paths = const {},
        language = 0,
        _url = Uri.parse(v['url']! as String),
        _size = v['size']! as int,
        _parts = {for (final e in (v['parts']! as Map<String, Object?>).entries) e.key: (e.value! as List).cast<int>()},
        contents = [for (final t in v['toc']! as List) (document: (t as List)[0] as int, title: t[1] as String)];
  Volume._own(OwnFile f, OwnPages this._inside)
      : key = f.key,
        name = f.name,
        cover = f.cover,
        language = f.language,
        _url = Uri(),
        _size = 0,
        _parts = const {},
        _paths = {for (final p in f.parts) p.document: p.path},
        contents = [for (final p in f.parts) (document: p.document, title: p.title)];
  final String key, name;
  final int language;
  final String? cover;
  final OwnPages? _inside;

  /// For a PDF, whose pages are shown as they look.
  PdfPages? get pdf => _inside?.pdf;
  final Map<int, String> _paths;

  /// Whether it's a file of one's own.
  bool get own => _inside != null;
  final Uri _url;
  final int _size;
  final Map<String, List<int>> _parts;
  final List<({int document, String title})> contents;

  /// Where a note on one of its pages belongs, as JW Library writes it.
  Place place(int document) {
    final [symbol, issue] = key.split('|');
    return Place(symbol: symbol, issue: int.parse(issue), language: language, document: document);
  }
}
