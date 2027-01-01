part of 'shelf.dart';

/// A paragraph that has the words somebody remembers.
typedef Told = ({Para para, double score, Set<String> words});

/// How well [text] has the words [asked], 0 if it doesn't: people remember a
/// sentence roughly, leave a word out, or start in the middle of one. Words that
/// stand next to each other as they were typed count most.
({double score, Set<String> words}) tells(List<String> asked, String text, {bool typing = true}) {
  const none = (score: 0.0, words: <String>{});
  final n = asked.length;
  if (n == 0) return none;
  final said = [for (final w in wordsIn(text)) w.word];
  // The last one may be half typed still.
  bool same(int i, String w) => asked[i] == w || typing && i == n - 1 && asked[i].length > 2 && w.startsWith(asked[i]);
  final found = <String>{}, has = List.filled(n, false);
  var run = 0, before = List.filled(n + 1, 0);
  for (final w in said) {
    final now = List.filled(n + 1, 0);
    for (var i = 0; i < n; i++) {
      if (!same(i, w)) continue;
      has[i] = true;
      found.add(w);
      if ((now[i + 1] = before[i] + 1) > run) run = now[i + 1];
    }
    before = now;
  }
  final part = has.where((x) => x).length / n;
  // A few words must all be there, and together; of many a good part is enough,
  // or a long piece of it: a quotation may go on in the next paragraph.
  final good = n < 5 ? part == 1 && run >= min(2, n) : part >= .75 && run >= 3 || run >= 6;
  return good ? (score: run / n * 2 + part, words: found) : none;
}

/// Whether [tells] finds [asked] in a text, seen many times faster.
class Quick {
  Quick(List<String> asked)
      : n = asked.length,
        _all = [for (final w in asked) codeOf(w)],
        _begin = asked.last.length,
        _before = Int32List(asked.length + 1),
        _now = Int32List(asked.length + 1);
  final int n, _begin;
  final List<int> _all;
  Int32List _before, _now;
  static var _codes = Uint32List(4096);

  bool tells(String text) {
    if (_codes.length < text.length * 2 + 4) _codes = Uint32List(text.length * 2 + 4);
    final many = codesIn(text, _codes, _begin), last = n - 1, half = _begin > 2;
    var run = 0, has = 0, any = false;
    _before.fillRange(0, n + 1, 0);
    _now.fillRange(0, n + 1, 0);
    for (var k = 0; k < many; k += 2) {
      final w = _codes[k];
      var hit = false;
      for (var i = 0; i < n; i++) {
        if (_all[i] != w && !(half && i == last && _all[i] == _codes[k + 1])) {
          _now[i + 1] = 0;
          continue;
        }
        hit = true;
        has |= 1 << i;
        if ((_now[i + 1] = _before[i] + 1) > run) run = _now[i + 1];
      }
      if (!hit && !any) continue;
      any = hit;
      final b = _before;
      _before = _now;
      _now = b;
    }
    var found = 0;
    for (var i = 0; i < n; i++) {
      found += has >> i & 1;
    }
    return n < 5 ? found == n && run >= min(2, n) : found / n >= .75 && run >= 3 || run >= 6;
  }
}

/// Finding a place by what it says. The words of each publication that was
/// looked into are kept beside the rest, small, so next time it takes no
/// connection. Those of one's own files are kept sealed, on this device only.
extension Telling on Shelf {
  /// Fewer words than this are looked for by their titles only.
  static const fewest = 3;
  File _words(String key) => File('$folder/words/${key.replaceFirst('|', '-')}.gz');

  bool lookedInto(String any) => _ownWords.containsKey(catalogued(any)) || _words(catalogued(any)).existsSync();

  static bool _says(Block b) => b.kind != BlockKind.answer && b.kind != BlockKind.picture && b.text.trim().length >= 12;

  /// Gets the words of all of [any] ready to be searched, when it's its turn.
  /// [now]: somebody waits for it.
  Future<void> lookInto(String any, {bool now = false}) async {
    final key = catalogued(any);
    if (lookedInto(key)) return;
    if (now) hands.hurry(key);
    return _looking[key] ??= hands.take(() => _lookInto(key), key: key, first: now).whenComplete(() {
      _looking.remove(key);
    });
  }

  Future<void> _lookInto(String key) async {
    if (own[key] case final OwnFile f) {
      try {
        if (await ownSaid?.call(f.file) case final Uint8List had) {
          _ownWords[key] = await _unpacked(key, had);
          return;
        }
      } catch (_) {} // damaged: read anew
      // Opened apart, so nothing that's being read is closed by it.
      final v = await _own(f), all = <Para>[], p = v._inside!;
      var whole = true;
      try {
        if (f.type != 'pdf') {
          all.addAll(await _ownSaid(key, p, v.contents, v._paths, JwPub.mix));
        } else {
          for (final c in v.contents) {
            try {
              all.addAll(_saying(key, c.document, c.title, await p.article(c.document, v._paths[c.document]!)));
            } catch (_) {
              whole = false; // one part that can't be read isn't all of it
            }
          }
        }
      } finally {
        p.close();
      }
      _ownWords[key] = all;
      try {
        if (whole) await keepOwnSaid?.call(f.file, await _packed(all));
      } catch (_) {} // no room: read again next time
      return;
    }
    if (key.startsWith('own-')) return;
    final packed = File('${_pack(key).parent.path}/pub.db'), had = await packed.exists(), v = await _full(key);
    final Uint8List bytes, pairs;
    if (v._inside != null) {
      (bytes, pairs) = await _pressedPack(packed.path, [for (final c in v.contents) if (v._paths.containsKey(c.document)) c], JwPub.mix);
    } else {
      // What was read before is here already, the rest comes together.
      final here = <int, (Uint8List, bool)>{}, far = <String, List<int>>{};
      for (final c in v.contents) {
        final kept = File('${_dir(key)}/${c.document}.xhtml'), part = v._parts['OEBPS/${c.document}.xhtml'];
        if (await kept.exists()) {
          here[c.document] = (await kept.readAsBytes(), true);
        } else if (part != null) {
          far['${c.document}'] = part;
        }
      }
      for (final e in (await _packedParts(v._url, v._size, far, v._base)).entries) {
        here[int.parse(e.key)] = e.value;
      }
      (bytes, pairs) = await _pressedPages([for (final c in v.contents) if (here[c.document] case final p?) (c.document, c.title, p.$1, p.$2)]);
    }
    await _keep(_pairs(_words(key).path), pairs);
    await _keep(_words(key), bytes);
    // Only its words were wanted: the file itself goes again, if nobody reads it.
    if (v._inside != null && !had && !_opened.contains(Shelf._home(key))) {
      _let('${Shelf._home(key)} packed');
      await packed.delete().onError((_, _) => packed);
    }
  }

  static List<Para> _saying(String key, int document, String title, Article a) => [for (final b in a.blocks) if (_says(b)) (publication: key, document: document, title: title, paragraph: b.pid, text: b.text)];

  // Each of these beside the screen in one go, with nothing else going along.
  static Future<List<Para>> _ownSaid(String key, OwnPages p, List<({int document, String title})> parts, Map<int, String> paths, String mix) => Isolate.run(() async {
        JwPub.mix = mix;
        return await _eachSaid(key, p, parts, paths);
      });
  static Future<Uint8List> _packed(List<Para> all) => Isolate.run(() => Uint8List.fromList(gzip.encode(utf8.encode(jsonEncode([for (final p in all) [p.document, p.title, p.paragraph, p.text]])))));
  static Future<List<Para>> _unpacked(String key, Uint8List b) => Isolate.run(() => [
        for (final p in jsonDecode(utf8.decode(gzip.decode(b))) as List)
          if (p case [final int document, final String title, final int? paragraph, final String text]) (publication: key, document: document, title: title, paragraph: paragraph, text: text),
      ]);
  static Future<(Uint8List, Uint8List)> _pressedPack(String path, List<({int document, String title})> parts, String mix) => Isolate.run(() async {
        JwPub.mix = mix;
        return _press(await _eachSaid('', OwnPages.pack(JwPub.at(path, const {})), parts, const {}, all: true));
      });
  static Future<List<Para>> _eachSaid(String key, OwnPages p, List<({int document, String title})> parts, Map<int, String> paths, {bool all = false}) async {
    final out = <Para>[];
    for (final c in parts) {
      try {
        out.addAll(_saying(key, c.document, c.title, await p.article(c.document, paths[c.document] ?? '')));
      } catch (_) {
        // One part that can't be read isn't all of it, in a file of one's own.
        // One of jw.org's is tried again another time.
        if (all) rethrow;
      }
    }
    return out;
  }

  static Future<(Uint8List, Uint8List)> _pressedPages(List<(int, String, Uint8List, bool)> pages) => Isolate.run(() => _press([
        for (final (document, title, b, plain) in pages) ..._saying('', document, title, Article.read(document, utf8.decode(plain ? b : ZLibDecoder(raw: true).convert(b)))),
      ]));

  static (Uint8List, Uint8List) _press(List<Para> all) {
    final by = <int, List<Object?>>{};
    for (final p in all) {
      ((by[p.document] ??= [p.document, p.title, <Object?>[]])[2]! as List).add([p.paragraph, p.text]);
    }
    return (Uint8List.fromList(gzip.encode(utf8.encode(jsonEncode([...by.values])))), Pairs.of(all.map((p) => p.text)));
  }

  /// Beside the words of each: which words follow which in it.
  static File _pairs(String words) => File('${words.substring(0, words.length - 3)}.pairs');

  /// Older ones that were opened before Ark kept their words, and his own files.
  Future<void> catchUp() async {
    _caught = true;
    final old = <String>[];
    if (await Directory(folder).exists()) {
      await for (final d in Directory(folder).list()) {
        final at = d.path.split(RegExp(r'[/\\]')).last, cut = at.lastIndexOf('-');
        if (d is! Directory || cut < 1 || !await File('${d.path}/pub.db').exists()) continue;
        final key = '${at.substring(0, cut)}|${at.substring(cut + 1)}';
        // A whole Bible or Insight takes long, and is looked into when asked.
        if (sortOf(key) != Sort.bible && key != 'it|0') old.add(key);
      }
    }
    for (final key in [...own.keys, ...old]) {
      try {
        await lookInto(key);
      } catch (_) {} // damaged, or no connection
    }
    // What an older Ark looked into, without what makes the search quick.
    final bare = [for (final (_, path) in await _kept()) if (!await _pairs(path).exists()) path];
    for (var i = 0; i < bare.length && !_shut; i += 20) {
      await hands.take(() => _pair(bare.sublist(i, min(bare.length, i + 20))));
    }
  }

  static Future<void> _pair(List<String> paths) => Isolate.run(() {
        for (final path in paths) {
          try {
            final all = jsonDecode(utf8.decode(gzip.decode(File(path).readAsBytesSync()))) as List;
            _pairs(path).writeAsBytesSync(Pairs.of([for (final d in all) for (final b in (d as List)[2] as List) (b as List)[1] as String]));
          } catch (_) {} // damaged, or no room: it goes without
        }
      });

  /// Nothing to read there, on jw.org or here: it isn't asked for again.
  Future<void> nothingIn(String key) => _keep(_words(key), gzip.encode(utf8.encode('[]')));

  /// All that were looked into.
  Future<Set<String>> lookedIntoAll() async => {..._ownWords.keys, for (final (key, _) in await _kept()) key};

  Future<List<(String, String)>> _kept() async {
    final dir = Directory('$folder/words');
    if (!await dir.exists()) return const [];
    return [await for (final f in dir.list()) if (f is File && f.path.endsWith('.gz') && f.path.contains('-')) (_keyOf(f.path), f.path)];
  }

  static String _keyOf(String path) {
    final at = path.split(RegExp(r'[/\\]')).last, cut = at.lastIndexOf('-');
    return '${at.substring(0, cut)}|${at.substring(cut + 1, at.length - 3)}';
  }

  /// The paragraphs that say [typed], the best first. It may be a lot to go
  /// through, so what's found until then is said on the way. [where]: only in those.
  Stream<List<Told>> told(String typed, {bool Function(String key)? where, int most = 40}) async* {
    final asked = [for (final w in wordsIn(typed)) w.word];
    if (asked.length < fewest) {
      yield const [];
      return;
    }
    final no = where == null ? ++_telling : 0;
    // For what was asked last, and not for every letter of it.
    if (where == null) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (no != _telling) return;
      await _turn;
      if (no != _telling) return;
    }
    final turn = Completer<void>();
    if (where == null) _turn = turn.future;
    try {
      final recent = [
        for (final e in _ownWords.entries) if (own.containsKey(e.key) && (where == null || where(e.key))) ...e.value,
        for (final p in (await passages()).items) if (where == null || where(p.publication)) p,
      ];
      // The most promising first, each with the best it can be.
      final files = await _promising([for (final (key, path) in await _kept()) if (where == null || where(key)) path]..sort(), asked), seen = <String>{};
      var all = <Told>[];
      for (var i = 0; i == 0 || i < files.length; i += 60) {
        if (where == null && no != _telling) return;
        // Nothing that's left can be better than what's shown at the top: the
        // whole sentence stands somewhere, or enough comes near it.
        if (i > 0 && (all.isNotEmpty && all.first.score >= 3 && files[i].$2 < 3 || all.length >= 12 && all[11].score >= files[i].$2 || all.length >= most && i >= 300)) break;
        List<String> some(int from) => [for (final f in files.skip(i + from).take(30)) f.$1];
        for (final more in await Future.wait([_beside(some(0), i == 0 ? recent : const [], asked, most), if (files.length > i + 30) _beside(some(30), const [], asked, most)])) {
          all = [...all, for (final t in more) if (seen.add('${t.para.publication} ${t.para.document} ${t.para.paragraph ?? t.para.text}')) t];
        }
        yield all = (all..sort((a, b) => b.score.compareTo(a.score))).take(most).toList();
      }
    } finally {
      turn.complete();
    }
  }

  /// Nearly all publications can't have it, and that's seen without unpacking them.
  static Future<List<(String, double)>> _promising(List<String> files, List<String> asked) => Isolate.run(() {
        final out = <(String, double)>[];
        for (final path in files) {
          var best = 4.0; // not known: an older Ark looked into it
          try {
            final known = _pairs(path).readAsBytesSync();
            if (Pairs.whole(known)) best = Pairs.most(known, asked);
          } catch (_) {}
          if (best > 0) out.add((path, best));
        }
        return out..sort((a, b) => b.$2 != a.$2 ? b.$2.compareTo(a.$2) : a.$1.compareTo(b.$1));
      });

  // On its own, so that nothing else goes to the other thread.
  static Future<List<Told>> _beside(List<String> files, List<Para> recent, List<String> asked, int most) => Isolate.run(() {
        final out = <Told>[], seen = <String>{}, quick = Quick(asked);
        void look(Para p) {
          final t = tells(asked, p.text);
          if (t.score > 0 && seen.add('${p.publication} ${p.document} ${p.paragraph} ${p.paragraph == null ? p.text : ''}')) out.add((para: p, score: t.score, words: t.words));
        }

        for (final p in recent) {
          if (quick.tells(p.text)) look(p);
        }
        for (final path in files) {
          try {
            final key = _keyOf(path);
            for (final d in jsonDecode(utf8.decode(gzip.decode(File(path).readAsBytesSync()))) as List) {
              final [document as int, title as String, all as List] = d as List;
              for (final b in all) {
                final [pid as int?, said as String] = b as List;
                if (quick.tells(said)) look((publication: key, document: document, title: title, paragraph: pid, text: said));
              }
            }
          } catch (_) {} // damaged: it's looked into again some day
        }
        out.sort((a, b) => b.score.compareTo(a.score));
        return out.take(most).toList();
      });

  /// Where in [a] these words are, or null.
  static Block? where(Article a, String typed) {
    final asked = [for (final w in wordsIn(typed)) w.word];
    if (asked.length < fewest) return null;
    Block? best;
    var top = 0.0;
    for (final b in a.blocks) {
      if (!_says(b)) continue;
      final n = tells(asked, b.text).score;
      if (n > top) (top, best) = (n, b);
    }
    return best;
  }
}

/// Which words stand next to each other in a publication, in a few thousand
/// bytes: whether a sentence can be in it is seen without reading it. It may
/// say yes wrongly, never no.
abstract final class Pairs {
  static int _mix(int kind, int a, [int b = 0, int c = 0]) {
    var h = kind * 0x9e3779b1 & 0xffffffff;
    for (final x in [a, b, c]) {
      h = ((h ^ x) * 0x2c1b3c6d) & 0xffffffff;
      h ^= h >> 15;
    }
    return h;
  }

  // The last word may be half typed, so the one that follows counts by how it begins.
  static const _begin = 3;
  static int _word(int w) => _mix(1, w);
  static int _starts(int s) => _mix(2, s);
  static int _two(int a, int s) => _mix(3, a, s);
  static int _three(int a, int b, int s) => _mix(4, a, b, s);

  static Uint8List of(Iterable<String> texts) {
    final all = <int>{};
    var codes = Uint32List(4096);
    for (final t in texts) {
      if (codes.length < t.length * 2 + 4) codes = Uint32List(t.length * 2 + 4);
      final many = codesIn(t, codes, _begin);
      for (var k = 0; k < many; k += 2) {
        final w = codes[k], begins = codes[k + 1];
        all
          ..add(_word(w))
          ..add(_starts(begins));
        if (k > 1) all.add(_two(codes[k - 2], begins));
        if (k > 3) all.add(_three(codes[k - 4], codes[k - 2], begins));
      }
    }
    var size = 64;
    while (size * 8 < all.length * 6) {
      size *= 2;
    }
    final out = Uint8List(size);
    for (final h in all) {
      for (final n in _at(h, size)) {
        out[n >> 3] |= 1 << (n & 7);
      }
    }
    return out;
  }

  static List<int> _at(int h, int size) => [h & size * 8 - 1, (h * 0x9e3779b1 >> 7) & size * 8 - 1];
  static bool whole(Uint8List b) => b.length >= 64 && b.length & b.length - 1 == 0;

  /// The best score [tells] can give for anything in it, or 0.
  static double most(Uint8List b, List<String> asked) {
    bool has(int h) => _at(h, b.length).every((n) => b[n >> 3] & 1 << (n & 7) != 0);
    final n = asked.length, code = [for (final w in asked) codeOf(w)], begins = [for (final w in asked) codeOf(w, _begin)];
    // A last word of a letter or two is only ever whole.
    final words = [for (final (i, w) in asked.indexed) has(i == n - 1 && w.length > 2 ? _starts(begins[i]) : _word(code[i]))], part = words.where((x) => x).length / n;
    if (part < .75 && n < 6 || n < 5 && part < 1) return 0;
    // How many in a row: two and two together, or three and three in a longer one.
    final by = n < 5 ? 1 : 2;
    var run = 1, now = by;
    for (var i = by; i < n; i++) {
      final on = words[i] && words[i - 1] && words[i - by] && has(by == 1 ? _two(code[i - 1], begins[i]) : _three(code[i - 2], code[i - 1], begins[i]));
      run = max(run, now = on ? now + 1 : by);
    }
    final good = n < 5 ? run >= min(2, n) : part >= .75 && run >= 3 || run >= 6;
    return good ? run / n * 2 + part : 0;
  }
}
