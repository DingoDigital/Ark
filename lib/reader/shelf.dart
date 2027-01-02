import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart' hide ZLibDecoder;

import '../jw/place.dart';
import 'article.dart';
import 'hands.dart';
import 'jwpub.dart';
import 'own.dart';
import 'pdf.dart';
import 'quote.dart';
import '../search.dart' show Index, Pile, codeOf, codesIn, wordsIn;
import 'seek.dart';

part 'told.dart';

/// A paragraph of an article that was read here.
typedef Para = ({String publication, int document, String title, int? paragraph, String text});

/// Publications from jw.org's public EPUB files, opened a page at a time: only
/// the part of the file that's being read crosses the network, and it's kept
/// for next time (docs/READER.md). Public text only; nothing of yours is here.
class Shelf {
  Shelf(this.folder, {Future<Uint8List> Function(Uri, {int? from, int? to})? get}) : _ask = get ?? _web;
  final String folder;
  final Future<Uint8List> Function(Uri, {int? from, int? to}) _ask;

  /// Never more than four things asked of jw.org at once, whatever was tapped.
  final _asking = Hands(most: 4);
  Future<Uint8List> _get(Uri u, {int? from, int? to}) => _asking.take(() => _ask(u, from: from, to: to));
  final _open = <String, Future<Volume>>{};
  final _pages = <String, Future<Article>>{};

  /// For everything nobody is waiting for.
  final hands = Hands();

  /// Goes up whenever something with titles or words in it came, went or was
  /// read: what's worked out from all of it holds until then.
  int _turns = 0;

  /// Files added on this device, and how to read one. They're never fetched,
  /// never counted in [room], and never tidied away.
  Map<String, OwnFile> own = const {};
  Future<Uint8List> Function(String file)? ownBytes;

  /// The words of one as they were kept, and keeping them.
  Future<Uint8List?> Function(String file)? ownSaid;
  Future<void> Function(String file, Uint8List words)? keepOwnSaid;

  /// Opens what was opened before afresh, after a file came or went.
  void forget(String publication) {
    _let(publication);
    _let('${_home(publication)} packed');
    _pages.removeWhere((k, _) => k.startsWith('$publication '));
    _ownWords.remove(publication);
    if (_caught && own.containsKey(publication)) lookInto(publication).ignore(); // so its words are found at once
  }

  /// The words of one's own files, by file: see told.dart.
  final _ownWords = <String, List<Para>>{};
  final _looking = <String, Future<void>>{};
  int _telling = 0;
  bool _caught = false;
  Future<void> _turn = Future.value();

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

  /// How many publications are open in memory.
  int get inMemory => _open.length;

  /// How much may be kept, in MB.
  int room = 300;

  static final _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..maxConnectionsPerHost = 6;

  /// A connection that broke off, or a server that was busy, gets a second try
  /// by itself before anything is said about it.
  static Future<Uint8List> _web(Uri u, {int? from, int? to}) async {
    if (u.scheme != 'https' || !u.host.endsWith('.jw-cdn.org')) throw const ShelfError('That isn\'t a jw.org address.');
    try {
      return await _webOnce(u, from, to);
    } on ShelfError catch (e) {
      if (e is! NoLine && !(e is NotNow && (e.status >= 500 || e.status == 429))) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 900));
      return _webOnce(u, from, to);
    }
  }

  static Future<Uint8List> _webOnce(Uri u, int? from, int? to) async {
    try {
      final q = await _client.getUrl(u);
      if (from != null) q.headers.set('range', 'bytes=$from-$to');
      final a = await q.close().timeout(const Duration(seconds: 20));
      if (a.statusCode != (from == null ? 200 : 206)) {
        await a.drain<void>();
        // 400 is its answer to a name it doesn't know.
        if (a.statusCode == 404 || a.statusCode == 400) throw const NotOffered();
        throw NotNow(a.statusCode);
      }
      final all = BytesBuilder(copy: false);
      await a.timeout(const Duration(seconds: 20)).forEach(all.add);
      return all.takeBytes();
    } on ShelfError {
      rethrow;
    } catch (_) {
      throw const NoLine();
    }
  }

  static final _safe = RegExp(r'^[A-Za-z0-9-]+$');
  String _dir(String publication) {
    final [symbol, issue] = publication.split('|');
    if (!_safe.hasMatch(symbol)) throw const NotOffered();
    return '$folder/$symbol-${int.parse(issue)}';
  }

  /// [publication] as [Place.publication] writes it: `w|20251200`. As an EPUB
  /// if there is one; many older ones are only offered as JW Library's own file.
  Future<Volume> open(String publication) async {
    final key = catalogued(publication);
    return _again(key, () async {
      try {
        return await _light(key);
      } on NotOffered {
        return _packed(key);
      }
    });
  }

  /// What was kept may be damaged, or jw.org may have put another file at the
  /// same address: then the list of what's in it leads to the wrong place. It's
  /// dropped and asked for once more before anything is said about it.
  Future<T> _again<T>(String key, Future<T> Function() f) async {
    try {
      return await f();
    } on ShelfError {
      rethrow;
    } catch (_) {
      if (own[key] == null && own[_home(key)] == null) await _drop(key);
    }
    try {
      return await f();
    } on ShelfError {
      rethrow;
    } catch (e) {
      // The kind of thing that went wrong, so it can be told.
      throw ShelfError('${publicationName(key)} couldn\'t be read (${e.runtimeType}). Try again in a moment.');
    }
  }

  Future<void> _drop(String key) async {
    _turns++;
    forget(key);
    for (final f in [File('${_dir(key)}/index.json'), _pack(key), File('${_pack(key).parent.path}/pub.db')]) {
      try {
        await f.delete();
      } catch (_) {} // not there, or held by something else
    }
  }

  /// Both volumes of Insight are one file.
  static String _home(String publication) => publication.replaceFirst(RegExp(r'^it-[12]\|'), 'it|');
  File _pack(String publication) => File('${_dir(_home(publication))}/pack.json');

  /// JW Library's own file of it. That's a zip in a zip, neither packed twice,
  /// so its words are fetched and kept without the pictures; one of those comes
  /// when it's shown.
  Future<Volume> _packed(String publication, {bool read = true}) async {
    if (!JwPub.can) throw const NotOffered();
    final home = _home(publication), key = '$home packed', about = _pack(publication), words = File('${about.parent.path}/pub.db');
    // The words may have been tidied away since.
    if (_open.containsKey(key) && !await words.exists()) _let(key);
    final v = await _once(_open, key, () async {
      final Map<String, Object?> p;
      if (await about.exists() && await words.exists()) {
        p = jsonDecode(await about.readAsString()) as Map<String, Object?>;
      } else {
        final (_, url, size) = await _offer(publication, 'JWPUB');
        final (base, length, parts) = await _within(url, await _index(url, size));
        final db = parts.entries.where((e) => e.key.endsWith('.db')).firstOrNull?.value ?? (throw const NotOffered());
        if (db[1] > 80000000) throw const ShelfError('This one is too big to open here. The website has it.');
        final packed = await _packedPart(url, length, db, base), plain = db[2] == 0;
        await _keep(words, await _unpack(packed, plain));
        p = {'url': '$url', 'size': length, 'base': base, 'parts': parts};
        await _keep(about, utf8.encode(jsonEncode(p)));
      }
      try {
        final pub = JwPub.at(words.path, (p['parts']! as Map).keys.cast<String>().toSet());
        return Volume._inPack(home, p, pub.about(), OwnPages.pack(pub));
      } catch (_) {
        await about.delete().onError((_, _) => about); // damaged: fetched again
        rethrow;
      }
    });
    if (read) words.setLastModified(DateTime.now()).ignore(); // so the oldest go first
    return v;
  }

  /// The zip inside JW Library's file: where it begins, its size and parts.
  Future<(int, int, Map<String, List<int>>)> _within(Uri url, Map<String, List<int>> outer) async {
    final [at, length, method, _] = outer['contents'] ?? (throw const NotOffered());
    if (method != 0) throw const NotOffered();
    final head = await _get(url, from: at, to: at + 29), base = at + 30 + (head[26] | head[27] << 8) + (head[28] | head[29] << 8);
    return (base, length, await _index(url, length, base));
  }

  /// The cover out of JW Library's file and nothing else of it. The file says
  /// first which pictures it has: those of the older issues have none.
  Future<Uint8List> _peek(String publication) async {
    final (_, url, size) = await _offer(publication, 'JWPUB');
    final outer = await _index(url, size), about = outer['manifest.json'] ?? (throw const NotOffered());
    final all = switch (jsonDecode(utf8.decode(await _part(url, size, about)))) {
      {'publication': {'images': final List l}} => [for (final i in l) if (i case {'fileName': final String name, 'type': final String type}) (name, type, i['width'] as int? ?? 0)],
      _ => const <(String, String, int)>[],
    };
    // The cover itself, or else the square one that stands for it.
    final best = [for (final i in all) if (i.$2 == 'c' || i.$2 == 't') i]..sort((a, b) => a.$2 != b.$2 ? a.$2.compareTo(b.$2) : b.$3.compareTo(a.$3));
    if (best.isEmpty) throw const NotOffered();
    final (base, length, parts) = await _within(url, outer);
    return _part(url, length, parts[best.first.$1] ?? (throw const NotOffered()), base);
  }

  /// On another thread: Insight is 40 MB of words. SQLite is told that nothing
  /// else writes in it.
  static Future<Uint8List> _unpack(Uint8List b, bool plain) => Isolate.run(() => (plain ? Uint8List.fromList(b) : Uint8List.fromList(ZLibDecoder(raw: true).convert(b)))..setAll(18, const [1, 1]));

  /// What jw.org's public list has of it in this form.
  Future<(String, Uri, int)> _offer(String publication, String form) async {
    final [symbol, issue] = publication.split('|');
    if (!_safe.hasMatch(symbol)) throw const NotOffered();
    final n = int.parse(issue);
    if (n == 0 && const {'w', 'wp', 'ws', 'g', 'mwb', 'km'}.contains(symbol)) throw const ShelfError('It doesn\'t say which issue.');
    final dated = n == 0 ? '' : '&issue=${n % 100 == 0 ? n ~/ 100 : n}';
    final about = jsonDecode(utf8.decode(await _get(Uri.parse('https://b.jw-cdn.org/apis/pub-media/GETPUBMEDIALINKS?output=json&langwritten=E&alllangs=0&fileformat=$form&pub=$symbol$dated'))));
    final all = switch (about) { {'files': {'E': final Map m}} when m[form] is List => m[form] as List, _ => const [] };
    if (all.isEmpty) throw const NotOffered();
    final f = all.first as Map;
    return ('${(about as Map)['pubName']}', Uri.parse((f['file'] as Map)['url'] as String), f['filesize'] as int);
  }

  /// One's own file or the EPUB, of which only what's read is fetched.
  Future<Volume> _light(String publication) => _once(_open, publication, () async {
        if (own[publication] ?? own[_home(publication)] case final OwnFile f) {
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
        // Known to have no EPUB: opens without a connection too.
        if (await _pack(publication).exists()) throw const NotOffered();
        final (name, url, size) = await _offer(publication, 'EPUB');
        final parts = await _index(url, size);
        final v = <String, Object?>{'url': '$url', 'size': size, 'parts': parts, 'name': name};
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

  Future<Volume> _own(OwnFile f) async => Volume._own(f, await OwnPages.open(f.type, await ownBytes!(f.file)));

  /// Covers of one's own files, only in memory: a whole file is read for each.
  final _fronts = <String, Uint8List>{};

  /// The front of [publication], without keeping a whole file open for it.
  Future<Uint8List> front(String any) async {
    final publication = catalogued(any), f = own[publication];
    if (f == null && own[_home(publication)] == null) {
      final dir = _dir(publication), kept = File('$dir/cover.jpg'), none = File('$dir/nocover');
      if (await kept.exists()) return kept.readAsBytes();
      // Looked for and not there. A new one may come: asked again in two weeks.
      if (await none.exists() && DateTime.now().difference(await none.lastModified()).inDays < 14) throw const NotOffered();
      try {
        Uint8List b;
        try {
          b = await cover(await _light(publication));
        } on NotOffered {
          b = await _peek(publication);
        }
        if (!await kept.exists()) await _keep(kept, b);
        return b;
      } on NotOffered {
        await _keep(none, const []);
        rethrow;
      }
    }
    if (f == null) return cover(await _light(publication));
    if (_fronts[f.file] case final had?) return had;
    if (_open.containsKey(publication)) return _fronts[f.file] = await cover(await _light(publication));
    final v = await _own(f);
    try {
      return _fronts[f.file] = await cover(v);
    } finally {
      v._inside!.close();
    }
  }

  static String _plain(String s) => s.replaceAll(RegExp('<[^>]*>'), '').replaceAll('&amp;', '&').replaceAll('&nbsp;', ' ').replaceAll('\u200b', '').replaceAll(RegExp(r'\s+'), ' ').trim();

  Future<T> _once<T>(Map<String, Future<T>> open, String key, Future<T> Function() make) {
    final had = open[key];
    if (had != null) {
      if (identical(open, _open) && !key.contains(' ')) _open[key] = _open.remove(key)!; // used last, kept longest
      return had;
    }
    final now = open[key] = make();
    now.then((_) {}, onError: (_) {
      open.remove(key);
    }); // so trying again tries again
    // Going over thousands of pages mustn't keep them all in memory.
    while (identical(open, _pages) && open.length > 40) {
      open.remove(open.keys.first);
    }
    // Nor the list of what's in each of them. Those with a file open close it
    // in their own way.
    if (identical(open, _open) && open.length > 30) {
      final light = [for (final k in open.keys) if (k != key && !k.contains(' ') && !own.containsKey(k) && !own.containsKey(_home(k))) k];
      light.take(max(0, light.length - 24)).forEach(open.remove);
    }
    return now;
  }

  Future<Article> article(Volume v, int id) async {
    try {
      return await _article(v, id);
    } on ShelfError {
      rethrow;
    } catch (e) {
      if (v.own) {
        // Only a few are kept open: this one was put away while it was shown.
        try {
          return await _article(await open(v.key), id);
        } on ShelfError {
          rethrow;
        } catch (e) {
          throw ShelfError('That part couldn\'t be read (${e.runtimeType}).');
        }
      }
      // See _again.
      try {
        await File('${_dir(v.key)}/$id.xhtml').delete();
      } catch (_) {}
    }
    return _again(v.key, () async => _article(v._inside == null ? await _light(v.key) : await _packed(v.key), id));
  }

  Future<Article> _article(Volume v, int id) => _once(_pages, '${v.key} ${v.own ? '' : v._inside == null ? '' : 'packed '}$id', () async {
        if (v._inside case final OwnPages p) {
          // What's read can be found by its words later.
          if (!v.own && v.key != 'it|0' && sortOf(v.key) != Sort.bible) lookInto(v.key).ignore();
          return p.article(id, v._paths[id] ?? (throw const ShelfError('That part isn\'t in the file.')));
        }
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

  /// What stands on a printed page, the shortest first. [volume]: Insight counts
  /// its pages again from the start in the second one.
  static List<int> _onPage(Volume v, int page, [int volume = 0]) {
    final insight = v.key == 'it|0', on = <({int document, int long})>[];
    var now = 0, last = 0;
    for (final p in v._inside!.places) {
      if (p.first < 1) continue;
      if (insight && p.first < last - 300) now++;
      last = p.first;
      if (now == volume && p.first <= page && p.last >= page) on.add((document: p.document, long: p.last - p.first));
    }
    return [for (final p in on..sort((a, b) => a.long.compareTo(b.long))) p.document];
  }

  /// Looks up what [c] says. Throws a [ShelfError] in plain words.
  Future<Quote> find(PubCite c) async {
    c = asPrinted(c);
    Volume v;
    try {
      v = await open(c.publication);
    } on NotOffered {
      if (c.page == null || c.document != null || c.publication.endsWith('|0')) rethrow;
      return _printed(c);
    }
    final docs = <int>[], mine = isOwnPlace(c.publication);
    Map<int, int> pages = const {};
    if (c.document != null) {
      docs.add(c.document!);
    } else if (c.title.isNotEmpty) {
      final want = bare(c.title);
      docs.addAll((v.contents.where((e) => bare(e.title) == want).followedBy(v.contents.where((e) => want.length > 6 && bare(e.title).startsWith(want)))).map((e) => e.document).take(1));
    } else if (c.part != null && mine) {
      // "My file 3f9a2c, part 3": simply the third.
      docs.addAll(v.contents.skip(c.part! - 1).take(1).map((e) => e.document));
    } else if (c.part != null) {
      final places = v._inside?.places ?? const [];
      docs.addAll(places.where((p) => p.chapter == c.part).map((p) => p.document).take(1));
      if (docs.isEmpty) docs.addAll(v.contents.where((e) => int.tryParse(_number.firstMatch(e.title)?[1] ?? '') == c.part).map((e) => e.document).take(1));
    } else if (c.page != null) {
      if (v._inside != null) {
        docs.addAll(_onPage(v, c.page!, c.publication.startsWith('it-2|') ? 1 : 0));
      } else {
        pages = await _pagesOf(v);
        // A paragraph on a page where the next article starts can be in either.
        docs.addAll({?pages[c.page], ?pages[c.page! + 1]});
      }
    }
    // The EPUBs of 2012 to 2015 are laid out without numbers: the other file
    // has them.
    if (docs.isEmpty && c.page != null && !v.own && !c.publication.endsWith('|0')) {
      if (v._inside == null) {
        try {
          v = await _packed(c.publication);
          docs.addAll(_onPage(v, c.page!));
        } on ShelfError {
          docs.clear(); // then the PDF
        }
      }
      if (docs.isEmpty) {
        try {
          return await _printed(c);
        } on NotOffered {
          // Once the pages were counted through the whole year.
          final on = [for (final p in v._inside?.places ?? const <({int document, int? chapter, int first, int last})>[]) if (p.first > 0) ...[p.first, p.last]];
          final [symbol, issue] = c.publication.split('|');
          final there = symbol == 'w' ? issueWith(int.parse(issue) ~/ 10000, c.page!) : null;
          if (there != null && there != c.publication) throw ShelfError('Page ${c.page} isn\'t in this issue but in ${publicationName(there)}. They were counted through the whole year then.');
          throw ShelfError(on.isEmpty ? 'Ark couldn\'t find that page in it.' : 'Page ${c.page} isn\'t in it: this issue has the pages ${on.reduce(min)} to ${on.reduce(max)}.');
        }
      }
    }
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
    final a = start!, i = c.page == null && c.from != null ? 0 : a.blocks.indexWhere((b) => b.pid != null && b.pid == a.pages[c.page]);
    if (i >= 0 && c.from != null && a.blocks.every((b) => b.printed == null)) {
      // Without numbers they're counted from the top of the page, or article.
      final on = a.counted(i).skip(c.from! - 1).take(c.to! - c.from! + 1).toList();
      // With what stands between them.
      if (on.isNotEmpty) return quote(docs.first, a, [for (final b in a.blocks.sublist(a.blocks.indexOf(on.first), max(a.blocks.indexOf(on.first), a.blocks.indexOf(on.last)) + 1)) if (shown(b)) b]);
    }
    if (c.page == null || i < 0) return quote(docs.first, a, a.blocks);
    final next = a.pages[(c.pageTo ?? c.page!) + 1], z = next == null ? a.blocks.length : a.blocks.indexWhere((b) => b.pid == next);
    return quote(docs.first, a, a.blocks.sublist(i, z <= i ? min(i + 3, a.blocks.length) : z).where(shown).toList());
  }

  /// Without either file an issue of 2011 to 2015 is read from its PDF. There the page is looked up, with the pages around it.
  Future<Quote> _printed(PubCite c) async {
    final kept = File('${_dir(c.publication)}/issue.pdf'), about = File('${_dir(c.publication)}/issue.json');
    String name;
    Uint8List bytes;
    if (await kept.exists() && await about.exists()) {
      name = await about.readAsString();
      bytes = await kept.readAsBytes();
      kept.setLastModified(DateTime.now()).ignore();
    } else {
      final (called, url, size) = await _offer(c.publication, 'PDF');
      if (size > 40000000) throw const NotOffered();
      name = called;
      bytes = await _get(url);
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
          final now = Block(b.kind, pid: all.length + 1, runs: b.runs, count: b.count, step: b.step);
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

  Future<Uint8List> picture(Volume v, String src) => v._inside != null ? _file(v, src, src) : _file(v, src.split('/').last, 'OEBPS/$src');
  Future<Uint8List> cover(Volume v) => v._inside?.pdf != null ? v._inside!.pdf!.front() : v.cover == null ? throw const NotOffered() : _file(v, 'cover.jpg', v.cover!);

  /// Whether this page was read before, so it opens without a connection.
  bool has(Volume v, int id) => v._inside != null || File('${_dir(v.key)}/$id.xhtml').existsSync();

  Future<Uint8List> _file(Volume v, String name, String inside) async {
    if (v.own) return v._inside!.part(inside) ?? (throw const NotOffered());
    if (name.contains('..') || name.contains(RegExp(r'[/\\:]'))) throw const NotOffered();
    final f = File('${_dir(v.key)}/$name');
    if (await f.exists()) {
      f.setLastModified(DateTime.now()).ignore(); // so the oldest go first
      if (name.endsWith('.xhtml') && !_lastRead.contains('${v.key.replaceAll('|', '-')}/$name')) _turns++;
      return f.readAsBytes();
    }
    Future<Uint8List> part(Volume v) async => _part(v._url, v._size, v._parts[inside] ?? (throw const NotOffered()), v._base);
    Uint8List bytes;
    try {
      bytes = await part(v);
    } on NotOffered {
      // jw.org puts a corrected file at another address: it's asked for anew.
      if (!v._parts.containsKey(inside)) rethrow;
      bytes = await part(await _anew(v));
    }
    try {
      await _keep(f, bytes);
    } on NoRoom catch (_) {} // it's read all the same, and kept another time
    return bytes;
  }

  Future<Volume> _anew(Volume v) => _once(_open, '${v.key} anew', () async {
        final pack = v._inside != null, about = pack ? _pack(v.key) : File('${_dir(v.key)}/index.json'), then = await about.exists() ? await about.readAsString() : null;
        _let(pack ? '${v.key} packed' : v.key);
        try {
          if (then != null) await about.delete();
          return await (pack ? _packed(v.key) : _light(v.key));
        } catch (_) {
          if (then != null && !await about.exists()) await _keep(about, utf8.encode(then)); // what's here goes on being found
          rethrow;
        }
      });

  /// The same file may be wanted from two places at once: each writes its own
  /// part, and the last one stays.
  static var _nth = 0;
  static final _tells = RegExp(r'((index|pack)\.json|pub\.db|\d\.xhtml)$');
  Future<void> _keep(File f, List<int> bytes) async {
    if (_shut) return;
    if (_tells.hasMatch(f.path)) _turns++;
    _grown += bytes.length;
    final now = _write(f, bytes);
    _writing.add(now);
    try {
      await now;
    } on FileSystemException catch (e) {
      // Windows, when another program has hold of it: there's room enough then.
      if (Platform.isWindows && const {5, 32, 33}.contains(e.osError?.errorCode)) throw const ShelfError('Another program is holding the file just now. Try again in a moment.');
      throw const NoRoom();
    } finally {
      _writing.remove(now);
    }
  }

  // Ark closes: what's being written is finished, and nothing after it.
  bool _shut = false;
  final _writing = <Future<void>>{};
  Future<void> close() {
    _shut = true;
    return Future.wait([for (final w in _writing) w.onError((_, _) {})]);
  }

  static Future<void> _write(File f, List<int> bytes) async {
    await f.parent.create(recursive: true);
    final part = File('${f.path}.${_nth++}.part');
    await part.writeAsBytes(bytes, flush: true);
    // On Windows a file can be held for a moment, by what looks for viruses or
    // by somebody reading it.
    for (var i = 0;; i++) {
      try {
        await part.rename(f.path);
        return;
      } on FileSystemException {
        if (i == 5 || !Platform.isWindows) {
          part.delete().ignore();
          rethrow;
        }
        await Future<void>.delayed(Duration(milliseconds: 40 << i));
      }
    }
  }

  // The zip, read from afar: its list of contents is at the end of the file.

  Future<Map<String, List<int>>> _index(Uri u, int size, [int zero = 0]) async {
    final from = max(0, size - 60000);
    var tail = await _get(u, from: zero + from, to: zero + size - 1), base = from;
    var end = tail.length - 22;
    int u32(Uint8List b, int i) => b[i] | b[i + 1] << 8 | b[i + 2] << 16 | b[i + 3] << 24;
    int u16(Uint8List b, int i) => b[i] | b[i + 1] << 8;
    while (end >= 0 && u32(tail, end) != 0x06054b50) {
      end--;
    }
    if (end < 0) throw const NotOffered();
    final many = u16(tail, end + 10), length = u32(tail, end + 12), start = u32(tail, end + 16);
    if (start < base) {
      tail = await _get(u, from: zero + start, to: zero + start + length - 1);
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

  Future<Uint8List> _part(Uri u, int size, List<int> p, [int zero = 0]) async {
    final packed = await _packedPart(u, size, p, zero);
    return p[2] == 0 ? Uint8List.fromList(packed) : Uint8List.fromList(Inflate(packed).getBytes());
  }

  /// [zero]: where the zip itself begins in the file.
  Future<Uint8List> _packedPart(Uri u, int size, List<int> p, [int zero = 0]) async {
    final [at, length, _, name] = p;
    var b = await _get(u, from: zero + at, to: zero + min<int>(size, at + 30 + name + 300 + length) - 1);
    final skip = 30 + (b[26] | b[27] << 8) + (b[28] | b[29] << 8);
    if (skip + length > b.length) b = await _get(u, from: zero + at, to: zero + at + skip + length - 1);
    return Uint8List.sublistView(b, skip, skip + length);
  }

  /// Many parts of the zip at once. What lies close together is fetched in one
  /// go: each time it's asked wakes the radio, and there are twenty pages in an
  /// issue. Still packed.
  Future<Map<String, (Uint8List, bool)>> _packedParts(Uri u, int size, Map<String, List<int>> parts, int zero) async {
    final all = parts.entries.toList()..sort((a, b) => a.value[0].compareTo(b.value[0])), out = <String, (Uint8List, bool)>{};
    int end(List<int> p) => min(size, p[0] + 30 + p[3] + 300 + p[1]);
    for (var i = 0; i < all.length;) {
      final from = all[i].value[0];
      var j = i + 1, to = end(all[i].value);
      while (j < all.length && all[j].value[0] - to < 40000 && end(all[j].value) - from < 3000000) {
        to = max(to, end(all[j++].value));
      }
      final b = await _get(u, from: zero + from, to: zero + to - 1);
      for (final MapEntry(key: name, value: p) in all.sublist(i, j)) {
        final at = p[0] - from, skip = at + 30 + (b[at + 26] | b[at + 27] << 8) + (b[at + 28] | b[at + 29] << 8);
        out[name] = (skip + p[1] <= b.length ? Uint8List.sublistView(b, skip, skip + p[1]) : await _packedPart(u, size, p, zero), p[2] == 0);
      }
      i = j;
    }
    return out;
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
  /// Going over every file is a lot of work with many of them, so after the
  /// first time only once there's a good deal more.
  Future<void> tidy({bool sure = false}) async {
    if (!sure && _grown < 20000000) return;
    _grown = 0;
    if (!await Directory(folder).exists()) return;
    await _tidy((f) => !f.contains(_inWords), room);
  }

  int _grown = 20000000;

  static final _inWords = RegExp(r'[/\\]words[/\\]');

  // The words to search in aren't tidied away: they're small, he asked for them
  // by name, and they'd be fetched again just to be dropped again.
  Future<void> _tidy(bool Function(String path) which, int room) async {
    final all = [for (final f in await Directory(folder).list(recursive: true).toList()) if (f is File && which(f.path) && !f.path.endsWith('index.json') && !f.path.endsWith('pack.json') && !f.path.endsWith('years.json') && !f.path.endsWith('cover.jpg') && !f.path.endsWith('nocover')) (f, await f.stat())]
      ..sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    var over = all.fold(0, (n, f) => n + f.$2.size) - room * 1000000;
    for (final (f, s) in all) {
      if (over <= 0) break;
      _turns++;
      await f.delete();
      over -= s.size;
    }
  }

  Future<void> clear() async {
    _open.clear();
    _pages.clear();
    _years = null;
    _turns++;
    if (await Directory(folder).exists()) await Directory(folder).delete(recursive: true);
  }

  // Titles, to look a publication up by

  static const _noTitle = {'Table of Contents', 'Title Page/Publishers’ Page', 'Study Edition', 'Page Two', 'Page Thirty-Two'};

  /// [open], and where the EPUB doesn't say what's in it, the other file.
  Future<Volume> full(String any) {
    _opened.add(_home(catalogued(any)));
    return _full(any);
  }

  /// What somebody opened, and not only Ark for its words.
  final _opened = <String>{};
  Future<Volume> _full(String any) async {
    final publication = catalogued(any), v = await open(publication);
    if (v.contents.isNotEmpty || v._inside != null) return v;
    try {
      return await _packed(publication);
    } on NotOffered {
      return v;
    }
  }

  /// The titles in everything that's here: whatever was opened before.
  Future<List<Titled>> titles() => _lately(#titles, _titled);

  /// What [f] found before, if nothing changed here since.
  Future<T> _lately<T>(Symbol what, Future<T> Function() f) async {
    if (_found[what] case (final int at, final T had) when at == _turns) return had;
    // While a lot is coming in there's something new every second.
    if (_looking.length > 1 && _foundAt[what] != null && DateTime.now().difference(_foundAt[what]!) < const Duration(seconds: 20)) return _found[what]!.$2 as T;
    // Asked again while it's being worked out: the same answer does for both.
    if (_finding[what] case (final int at, final Future<T> now) when at == _turns) return now;
    final at = _turns, now = f();
    _finding[what] = (at, now);
    try {
      _found[what] = (at, await now as Object);
      _foundAt[what] = DateTime.now();
      return await now;
    } finally {
      if (identical(_finding[what]?.$2, now)) _finding.remove(what);
    }
  }

  final _finding = <Symbol, (int, Object)>{}, _foundAt = <Symbol, DateTime>{};

  final _found = <Symbol, (int, Object)>{};
  Future<List<Titled>> _titled() async {
    final (out, packed) = await _titlesIn(folder);
    for (final key in packed) {
      if (!JwPub.can) break;
      try {
        out.addAll((await _packed(key, read: false)).contents.map((e) => Titled(key, e.title, e.document)));
      } catch (_) {} // one that's damaged is fetched again when it's opened
    }
    return out..removeWhere((t) => _noTitle.contains(t.title));
  }

  /// Beside the screen: there may be thousands. Also which of them are JW
  /// Library's own file, and have to be asked themselves.
  static Future<(List<Titled>, List<String>)> _titlesIn(String folder) => Isolate.run(() {
        final out = <Titled>[], packed = <String>[], all = Directory(folder);
        if (!all.existsSync()) return (out, packed);
        for (final d in all.listSync()) {
          final at = d.path.split(RegExp(r'[/\\]')).last, cut = at.lastIndexOf('-');
          if (d is! Directory || cut < 1) continue;
          final key = '${at.substring(0, cut)}|${at.substring(cut + 1)}', light = File('${d.path}/index.json');
          try {
            if (light.existsSync()) {
              for (final t in (jsonDecode(light.readAsStringSync()) as Map)['toc'] as List) {
                out.add(Titled(key, (t as List)[1] as String, t[0] as int));
              }
            } else if (File('${d.path}/pack.json').existsSync() && File('${d.path}/pub.db').existsSync()) {
              packed.add(key);
            }
          } catch (_) {} // one that's damaged is fetched again when it's opened
        }
        return (out, packed);
      });

  Index<Para>? _passages;

  /// The words of the articles read here lately, paragraph by paragraph.
  Future<Index<Para>> passages() => _lately(#passages, _passed);
  Future<Index<Para>> _passed({int most = 200}) async {
    final names = {for (final t in await titles()) if (t.document != null) '${t.publication} ${t.document}': t.title}, paths = await _readLately(folder, most);
    if (_passages != null && _passagesOf == paths.join()) return _passages!;
    final (all, pile) = paths.isEmpty ? (const <Para>[], Pile(const [])) : await _readAll(paths, names);
    _passagesOf = paths.join();
    _lastRead = {for (final p in paths) p.split(RegExp(r'[/\\]')).reversed.take(2).toList().reversed.join('/')};
    return _passages = Index.of(all, pile);
  }

  static Future<List<String>> _readLately(String folder, int most) => Isolate.run(() {
        final files = <(DateTime, String)>[], page = RegExp(r'[/\\][A-Za-z0-9-]+-\d+[/\\]\d+\.xhtml$');
        if (!Directory(folder).existsSync()) return const [];
        for (final f in Directory(folder).listSync(recursive: true)) {
          if (f is File && page.hasMatch(f.path)) files.add((f.statSync().modified, f.path));
        }
        files.sort((a, b) => b.$1.compareTo(a.$1));
        return [for (final f in files.take(most)) f.$2];
      });

  String _passagesOf = '';
  var _lastRead = const <String>{};
  static Future<(List<Para>, Pile)> _readAll(List<String> paths, Map<String, String> names) => Isolate.run(() {
        final out = <Para>[], groups = <int>[];
        for (final (n, path) in paths.indexed) {
          final parts = path.split(RegExp(r'[/\\]')), at = parts[parts.length - 2], file = parts.last, cut = at.lastIndexOf('-'), key = '${at.substring(0, cut)}|${at.substring(cut + 1)}', id = int.parse(file.split('.').first);
          try {
            for (final b in Article.read(id, File(path).readAsStringSync()).blocks) {
              if (b.kind == BlockKind.answer || b.kind == BlockKind.picture || b.text.trim().length < 20) continue;
              out.add((publication: key, document: id, title: names['$key $id'] ?? '', paragraph: b.pid, text: b.text));
              groups.add(n);
            }
          } catch (_) {} // one that's damaged is fetched again when it's opened
        }
        return (out, Pile([for (final p in out) [(p.text, 1.0)]], groups: groups));
      });

  /// What jw.org calls [symbols]; asked once a month at most for one it doesn't
  /// know. Names only.
  Future<Map<String, String>> called(Iterable<String> symbols) async {
    final f = File('$folder/names.json'), now = DateTime.now().millisecondsSinceEpoch;
    var had = <String, Object?>{};
    try {
      if (await f.exists()) had = jsonDecode(await f.readAsString()) as Map<String, Object?>;
    } catch (_) {} // damaged: asked again
    var fresh = false;
    for (final s in symbols) {
      if (!_safe.hasMatch(s) || had[s] is String || had[s] is int && now - (had[s]! as int) < const Duration(days: 30).inMilliseconds) continue;
      try {
        final a = jsonDecode(utf8.decode(await _get(Uri.parse('https://b.jw-cdn.org/apis/pub-media/GETPUBMEDIALINKS?output=json&langwritten=E&alllangs=0&pub=$s&fileformat=JWPUB,EPUB,PDF')))) as Map;
        final name = _plain('${a['pubName'] ?? ''}');
        had[s] = name.isEmpty ? now : name;
      } on NotOffered {
        had[s] = now;
      } catch (_) {
        break; // no connection: another time
      }
      fresh = true;
    }
    if (fresh) await _keep(f, utf8.encode(jsonEncode(had)));
    return {for (final e in had.entries) if (e.value case final String n) e.key: n};
  }

  Map<String, List<Titled>>? _years;
  File get _yearly => File('$folder/years.json');

  /// The lists of a whole year that were fetched before: `w|2017`.
  Future<Map<String, List<Titled>>> years() async {
    if (_years case final had?) return had;
    final out = <String, List<Titled>>{};
    try {
      if (await _yearly.exists()) {
        for (final e in (jsonDecode(await _yearly.readAsString()) as Map<String, Object?>).entries) {
          out[e.key] = [for (final t in e.value! as List) Titled((t as List)[1] as String, t[0] as String, null)];
        }
      }
    } catch (_) {} // damaged: they're fetched again
    return _years = out;
  }

  /// The titles of one year of the Watchtower or Awake!, from the list in its
  /// last issue. Empty where that year has none.
  Future<List<Titled>> year(String symbol, int y) async {
    final all = await years(), key = '$symbol|$y';
    if (all[key] case final had?) return had;
    final last = symbol == 'w' ? (y < 2016 ? 1215 : 1200) : y < 2006 ? 1222 : y < 2016 ? 1200 : null;
    final issue = last != null ? '$symbol|${y * 10000 + last}' : issuesOf(symbol, DateTime(y + 1)).where((k) => k.contains('|$y')).firstOrNull;
    final got = <Titled>[];
    if (issue != null) {
      try {
        final v = await full(issue);
        for (final e in v.contents.where((e) => RegExp(r'\bindex\b', caseSensitive: false).hasMatch(e.title) && !e.title.contains('Scripture'))) {
          got.addAll(yearList(symbol, y, (await article(v, e.document)).blocks.map((b) => b.text)));
        }
      } on NotOffered {
        got.clear();
      }
    }
    // The newest years have no list: then what's in each issue.
    if (got.isEmpty && y > 2015) {
      for (final k in issuesOf(symbol, DateTime(y + 1)).where((k) => k.contains('|$y') && int.parse(k.split('|')[1]) ~/ 100 <= DateTime.now().year * 100 + DateTime.now().month)) {
        try {
          got.addAll((await full(k)).contents.where((e) => !_noTitle.contains(e.title)).map((e) => Titled(k, e.title, e.document)));
        } on NotOffered {
          continue;
        }
      }
      // This year's goes on: looked at again next time.
      if (y >= DateTime.now().year) return got;
    }
    all[key] = got;
    await _keep(_yearly, utf8.encode(jsonEncode({for (final e in all.entries) e.key: [for (final t in e.value) [t.title, t.publication]]})));
    return got;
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

  /// What the workbook has read in each week of [monday]'s issue, as it's
  /// written there ("ISAIAH 17-20").
  Future<Map<DateTime, String>> readings(DateTime monday) async {
    final v = await _light('mwb|${monday.year}${'${monday.month.isEven ? monday.month - 1 : monday.month}'.padLeft(2, '0')}00');
    return {
      for (final m in await weeks(v))
        m.monday: switch (RegExp('<h2[^>]*>(.*?)</h2>', dotAll: true).firstMatch(utf8.decode(await _file(v, '${m.document}.xhtml', 'OEBPS/${m.document}.xhtml')))) { final h? => _plain(h[1]!), _ => '' },
    };
  }

  /// What's studied in the week of [monday]: `w` or `mwb`. Null if there's
  /// nothing, or it isn't out yet.
  Future<Meeting?> meeting(String symbol, DateTime monday) async {
    ShelfError? wrong;
    for (final back in symbol == 'w' ? const [2, 3, 1] : [monday.month.isEven && monday.year > 2020 ? 1 : 0, 1, -1]) {
      final d = DateTime(monday.year, monday.month - back);
      try {
        final hit = (await weeks(await _light('$symbol|${d.year}${'${d.month}'.padLeft(2, '0')}00'))).where((m) => m.monday == monday).firstOrNull;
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
  @override
  String toString() => message;
}

/// This device can't keep it. Asking again right away doesn't help.
class NoRoom extends ShelfError {
  const NoRoom() : super('There\'s no room left on this device.');
}

/// There's no connection just now.
class NoLine extends ShelfError {
  const NoLine() : super('No connection to jw.org. What you opened before still opens.');
}

/// jw.org is there and doesn't want to answer just now.
class NotNow extends ShelfError {
  final int status;
  const NotNow(this.status) : super('jw.org answered $status. Try again in a moment.');
}

/// jw.org's list has nothing of it that Ark can read.
class NotOffered extends ShelfError {
  const NotOffered() : super('jw.org has no file of this one that Ark can read. If you have one, add it in the Library.');
}

/// One publication: what's in it, and where in the file.
class Volume {
  Volume._(this.key, Map<String, Object?> v)
      : name = v['name']! as String,
        cover = v['cover'] as String?,
        _inside = null,
        own = false,
        _paths = const {},
        language = 0,
        _url = Uri.parse(v['url']! as String),
        _size = v['size']! as int,
        _base = 0,
        _parts = {for (final e in (v['parts']! as Map<String, Object?>).entries) e.key: (e.value! as List).cast<int>()},
        contents = [for (final t in v['toc']! as List) (document: (t as List)[0] as int, title: t[1] as String)];
  Volume._own(OwnFile f, OwnPages this._inside)
      : key = f.key,
        name = f.name,
        cover = f.cover,
        language = f.language,
        _url = Uri(),
        _size = 0,
        _base = 0,
        _parts = const {},
        _paths = {for (final p in f.parts) p.document: p.path},
        own = true,
        contents = [for (final p in f.parts) (document: p.document, title: p.title)];
  Volume._inPack(this.key, Map<String, Object?> p, ({String symbol, int issue, int language, String name, List<({int document, String title})> parts, String? cover}) a, OwnPages this._inside)
      : name = a.name,
        cover = a.cover,
        language = a.language,
        _url = Uri.parse(p['url']! as String),
        _size = p['size']! as int,
        _base = p['base']! as int,
        _parts = {for (final e in (p['parts']! as Map<String, Object?>).entries) e.key: (e.value! as List).cast<int>()},
        _paths = {for (final d in a.parts) d.document: ''},
        own = false,
        contents = a.parts;
  final String key, name;
  final int language;
  final String? cover;
  final OwnPages? _inside;

  /// For a PDF, whose pages are shown as they look.
  PdfPages? get pdf => _inside?.pdf;
  final Map<int, String> _paths;

  /// The chapter that [document] is, where the file counts them.
  int? chapter(int document) => _inside?.places.where((p) => p.document == document).firstOrNull?.chapter;

  /// Whether it's a file of one's own.
  final bool own;
  final Uri _url;
  final int _size, _base;
  final Map<String, List<int>> _parts;
  final List<({int document, String title})> contents;

  /// Where a note on one of its pages belongs, as JW Library writes it.
  Place place(int document) {
    final [symbol, issue] = key.split('|');
    return Place(symbol: symbol, issue: int.parse(issue), language: language, document: document);
  }
}
