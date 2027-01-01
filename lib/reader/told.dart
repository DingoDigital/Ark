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

/// Finding a place by what it says. The words of each publication that was
/// looked into are kept beside the rest, small, so next time it takes no
/// connection. Those of one's own files only ever stay in memory.
extension Telling on Shelf {
  static final _marks = RegExp('[\'’ʹ·\u00ad\u200b\u2060]');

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
      // Opened apart, so nothing that's being read is closed by it.
      final v = await _own(f), all = <Para>[], p = v._inside!;
      try {
        if (f.type != 'pdf') {
          all.addAll(await _ownSaid(key, p, v.contents, v._paths, JwPub.mix));
        } else {
          for (final c in v.contents) {
            try {
              all.addAll(_saying(key, c.document, c.title, await p.article(c.document, v._paths[c.document]!)));
            } catch (_) {} // one part that can't be read isn't all of it
          }
        }
      } finally {
        p.close();
      }
      _ownWords[key] = all;
      return;
    }
    if (key.startsWith('own-')) return;
    final packed = File('${_pack(key).parent.path}/pub.db'), had = await packed.exists(), open = _open.containsKey('${Shelf._home(key)} packed'), v = await full(key);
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
    if (v._inside != null && !had && !open) {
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
  }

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
    final recent = [
      for (final e in _ownWords.entries) if (own.containsKey(e.key) && (where == null || where(e.key))) ...e.value,
      for (final p in (await passages()).items) if (where == null || where(p.publication)) p,
    ];
    final files = [for (final (key, path) in await _kept()) if (where == null || where(key)) path]..sort();
    final seen = <String>{};
    var all = <Told>[];
    // Two at once, and only for what was asked last: not for every letter.
    final no = where == null ? ++_telling : 0;
    for (var i = 0; i == 0 || i < files.length; i += 600) {
      if (where == null) {
        await _turn;
        if (no != _telling) return;
      }
      final now = Future.wait([for (var j = i; j == 0 || j < min(files.length, i + 600); j += 300) _beside(files.sublist(j, min(files.length, j + 300)), j == 0 ? recent : const [], asked, most)]);
      if (where == null) _turn = now.then((_) {}, onError: (_) {});
      for (final more in await now) {
        all = [...all, for (final t in more) if (seen.add('${t.para.publication} ${t.para.document} ${t.para.paragraph ?? t.para.text}')) t];
      }
      yield all = (all..sort((a, b) => b.score.compareTo(a.score))).take(most).toList();
    }
  }

  // On its own, so that nothing else goes to the other thread.
  static Future<List<Told>> _beside(List<String> files, List<Para> recent, List<String> asked, int most) => Isolate.run(() {
        final out = <Told>[], seen = <String>{};
        // Most of them can be left out at a glance: the longest words aren't in it.
        final long = ([...asked.take(asked.length - 1)]..sort((a, b) => b.length.compareTo(a.length))).take(4).toList();
        void look(Para p) {
          final t = tells(asked, p.text);
          if (t.score > 0 && seen.add('${p.publication} ${p.document} ${p.paragraph} ${p.paragraph == null ? p.text : ''}')) out.add((para: p, score: t.score, words: t.words));
        }

        bool likely(String text) {
          final l = text.toLowerCase().replaceAll(_marks, '');
          return long.where(l.contains).length * 2 >= long.length;
        }

        for (final p in recent) {
          if (likely(p.text)) look(p);
        }
        for (final path in files) {
          try {
            // Nearly all of them can't have it, and say so without being unpacked.
            final pairs = _pairs(path), known = pairs.existsSync() ? pairs.readAsBytesSync() : null;
            if (known != null && Pairs.whole(known)) {
              if (!Pairs.may(known, asked)) continue;
            } else {
              // From an Ark that didn't make them yet, and only this once.
              final all = [for (final d in jsonDecode(utf8.decode(gzip.decode(File(path).readAsBytesSync()))) as List) for (final b in (d as List)[2] as List) (b as List)[1] as String];
              try {
                pairs.writeAsBytesSync(Pairs.of(all));
              } catch (_) {} // no room: it goes without
            }
            final text = utf8.decode(gzip.decode(File(path).readAsBytesSync()));
            if (!likely(text)) continue;
            final key = _keyOf(path);
            for (final d in jsonDecode(text) as List) {
              final [document as int, title as String, all as List] = d as List;
              for (final b in all) {
                final [pid as int?, said as String] = b as List;
                if (likely(said)) look((publication: key, document: document, title: title, paragraph: pid, text: said));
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
  static int _mix(String a, String b) {
    var h = 0x811c9dc5;
    for (final s in [a, ' ', b]) {
      for (var i = 0; i < s.length; i++) {
        h = ((h ^ s.codeUnitAt(i)) * 0x01000193) & 0xffffffff;
      }
    }
    h ^= h >> 15;
    h = (h * 0x2c1b3c6d) & 0xffffffff;
    return h ^ h >> 13;
  }

  // The last word may be half typed, so the one that follows counts by how it begins.
  static String _start(String w) => w.length > 3 ? w.substring(0, 3) : w;

  static Uint8List of(Iterable<String> texts) {
    final all = <int>{};
    for (final t in texts) {
      var before = '';
      for (final w in wordsIn(t)) {
        all
          ..add(_mix(w.word, ''))
          ..add(_mix('', _start(w.word)));
        if (before.isNotEmpty) all.add(_mix(before, _start(w.word)));
        before = w.word;
      }
    }
    var size = 64;
    while (size < all.length) {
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

  /// See [tells]: what has to be there for it to find [asked].
  static bool may(Uint8List b, List<String> asked) {
    bool has(int h) => _at(h, b.length).every((n) => b[n >> 3] & 1 << (n & 7) != 0);
    final n = asked.length;
    // A last word of a letter or two is only ever whole.
    final words = [for (final (i, w) in asked.indexed) has(i == n - 1 && w.length > 2 ? _mix('', _start(w)) : _mix(w, ''))];
    final pairs = [for (var i = 1; i < n; i++) words[i - 1] && words[i] && has(_mix(asked[i - 1], _start(asked[i])))];
    if (n < 5) return words.every((x) => x) && (n < 2 || pairs.any((x) => x));
    var run = 1, best = 1;
    for (final p in pairs) {
      best = max(best, run = p ? run + 1 : 1);
    }
    return best >= 6 || best >= 3 && words.where((x) => x).length >= n * .75;
  }
}
