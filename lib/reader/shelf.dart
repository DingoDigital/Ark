import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../jw/place.dart';
import 'article.dart';

/// Publications from jw.org's public EPUB files, opened a page at a time: only
/// the part of the file that's being read crosses the network, and it's kept
/// for next time (docs/READER.md). Public text only; nothing of yours is here.
class Shelf {
  Shelf(this.folder, {Future<Uint8List> Function(Uri, {int? from, int? to})? get}) : _get = get ?? _web;
  final String folder;
  final Future<Uint8List> Function(Uri, {int? from, int? to}) _get;
  final _open = <String, Future<Volume>>{};
  final _pages = <String, Future<Article>>{};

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

  Future<Article> article(Volume v, int id) => _once(_pages, '${v.key} $id', () async => _read(id, await _file(v, '$id.xhtml', 'OEBPS/$id.xhtml')));

  /// On its own, so that nothing but the page goes to the other thread.
  static Future<Article> _read(int id, Uint8List bytes) => Isolate.run(() => Article.read(id, utf8.decode(bytes)));

  Future<Uint8List> picture(Volume v, String src) => _file(v, src.split('/').last, 'OEBPS/$src');
  Future<Uint8List> cover(Volume v) => v.cover == null ? throw const NotOffered() : _file(v, 'cover.jpg', v.cover!);

  /// Whether this page was read before, so it opens without a connection.
  bool has(Volume v, int id) => File('${_dir(v.key)}/$id.xhtml').existsSync();

  Future<Uint8List> _file(Volume v, String name, String inside) async {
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

  // This week's meetings

  static const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

  /// What's studied in the week of [day]: the workbook's part, and the
  /// Watchtower article. Either can be missing.
  Future<List<({String name, String publication, int document})>> week(DateTime day) async {
    final monday = DateTime(day.year, day.month, day.day - (day.weekday - 1)), start = RegExp('${_months[monday.month - 1]} ${monday.day}(?!\\d)');
    String issue(int back) {
      final d = DateTime(monday.year, monday.month - back);
      return '${d.year}${'${d.month}'.padLeft(2, '0')}00';
    }

    Future<({String name, String publication, int document})?> workbook() async {
      final key = 'mwb|${issue(monday.month.isEven ? 1 : 0)}', v = await open(key);
      final e = v.contents.where((e) => e.title.startsWith(start)).firstOrNull;
      return e == null ? null : (name: 'Meeting workbook', publication: key, document: e.document);
    }

    Future<({String name, String publication, int document})?> watchtower() async {
      for (final back in [2, 3, 1]) {
        final key = 'w|${issue(back)}', v = await open(key), list = v.contents.where((e) => e.title == 'Table of Contents').firstOrNull;
        if (list == null) continue;
        final page = utf8.decode(await _file(v, '${list.document}.xhtml', 'OEBPS/${list.document}.xhtml'));
        for (final m in RegExp(r'<h3[^>]*>(.*?)</h3>\s*<p.*?href="(\d+)\.xhtml"', dotAll: true).allMatches(page)) {
          if (_plain(m[1]!).contains(start)) return (name: 'Watchtower study', publication: key, document: int.parse(m[2]!));
        }
      }
      return null;
    }

    Future<({String name, String publication, int document})?> calm(Future<({String name, String publication, int document})?> f) => f.catchError((Object _) => null);
    return [for (final x in await Future.wait([calm(workbook()), calm(watchtower())])) ?x];
  }
}

class ShelfError implements Exception {
  const ShelfError(this.message);
  final String message;
}

/// jw.org has no EPUB of it (or not in this form).
class NotOffered extends ShelfError {
  const NotOffered() : super('jw.org doesn\'t offer this one as readable text. JW Library has it.');
}

/// One publication: what's in it, and where in the file.
class Volume {
  Volume._(this.key, Map<String, Object?> v)
      : name = v['name']! as String,
        cover = v['cover'] as String?,
        _url = Uri.parse(v['url']! as String),
        _size = v['size']! as int,
        _parts = {for (final e in (v['parts']! as Map<String, Object?>).entries) e.key: (e.value! as List).cast<int>()},
        contents = [for (final t in v['toc']! as List) (document: (t as List)[0] as int, title: t[1] as String)];
  final String key, name;
  final String? cover;
  final Uri _url;
  final int _size;
  final Map<String, List<int>> _parts;
  final List<({int document, String title})> contents;

  /// Where a note on one of its pages belongs, as JW Library writes it.
  Place place(int document) {
    final [symbol, issue] = key.split('|');
    return Place(symbol: symbol, issue: int.parse(issue), language: 0, document: document);
  }
}

/// Books and brochures that jw.org offers as text.
const shelfBooks = [
  ('lff', 'Enjoy Life Forever!'), ('lfb', 'Lessons You Can Learn From the Bible'), ('jy', 'Jesus: The Way, the Truth, the Life'), //
  ('wcg', 'Walk Courageously With God'), ('bt', 'Bearing Thorough Witness'), ('rr', 'Pure Worship of Jehovah'), ('cl', 'Draw Close to Jehovah'),
  ('lvs', 'How to Remain in God’s Love'), ('ia', 'Imitate Their Faith'), ('jr', 'God’s Word for Us Through Jeremiah'), ('od', 'Organized to Do Jehovah’s Will'),
  ('th', 'Apply Yourself to Reading and Teaching'), ('sjj', 'Sing Out Joyfully'), ('lr', 'Learn From the Great Teacher'), ('bhs', 'What Can the Bible Teach Us?'),
  ('be', 'Theocratic Ministry School Education'), ('hf', 'Your Family Can Be Happy'), ('fg', 'Good News From God!'), ('ll', 'Listen to God and Live Forever'),
];
