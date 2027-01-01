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

  /// Gets the words of all of [any] ready to be searched.
  Future<void> lookInto(String any) async {
    final key = catalogued(any);
    if (lookedInto(key)) return;
    return _looking[key] ??= _lookInto(key).whenComplete(() {
      _looking.remove(key);
    });
  }

  Future<void> _lookInto(String key) async {
    final all = <Para>[], f = own[key];
    void add(int document, String title, Article a) => all.addAll([for (final b in a.blocks) if (_says(b)) (publication: key, document: document, title: title, paragraph: b.pid, text: b.text)]);
    if (f != null) {
      // Opened apart, so nothing that's being read is closed by it.
      final v = await _own(f);
      try {
        for (final c in v.contents) {
          try {
            add(c.document, c.title, await v._inside!.article(c.document, v._paths[c.document]!));
          } catch (_) {} // one part that can't be read isn't all of it
        }
      } finally {
        v._inside!.close();
      }
      _ownWords[key] = all;
      return;
    }
    if (key.startsWith('own-')) return;
    final packed = File('${_pack(key).parent.path}/pub.db'), had = await packed.exists(), open = _open.containsKey('${Shelf._home(key)} packed'), v = await full(key);
    for (final c in v.contents) {
      Article a;
      if (v._inside case final OwnPages p) {
        final at = v._paths[c.document];
        if (at == null) continue;
        a = await p.article(c.document, at);
      } else {
        final kept = File('${_dir(key)}/${c.document}.xhtml'), part = v._parts['OEBPS/${c.document}.xhtml'];
        if (part == null && !await kept.exists()) continue;
        a = await Shelf._read(c.document, await kept.exists() ? await kept.readAsBytes() : await _part(v._url, v._size, part!, v._base));
      }
      add(c.document, c.title, a);
    }
    await Shelf._keep(_words(key), await _pressed(all));
    // Only its words were wanted: the file itself goes again, if nobody reads it.
    if (v._inside != null && !had && !open) {
      _let('${Shelf._home(key)} packed');
      await packed.delete().onError((_, _) => packed);
    }
  }

  static Future<Uint8List> _pressed(List<Para> all) => Isolate.run(() {
        final by = <int, List<Object?>>{};
        for (final p in all) {
          ((by[p.document] ??= [p.document, p.title, <Object?>[]])[2]! as List).add([p.paragraph, p.text]);
        }
        return Uint8List.fromList(gzip.encode(utf8.encode(jsonEncode([...by.values]))));
      });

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
  Future<void> nothingIn(String key) => Shelf._keep(_words(key), gzip.encode(utf8.encode('[]')));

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
    // Three at once, and only for what was asked last: not for every letter.
    final no = where == null ? ++_telling : 0;
    for (var i = 0; i == 0 || i < files.length; i += 480) {
      if (where == null) {
        await _turn;
        if (no != _telling) return;
      }
      final now = Future.wait([for (var j = i; j == 0 || j < min(files.length, i + 480); j += 160) _beside(files.sublist(j, min(files.length, j + 160)), j == 0 ? recent : const [], asked, most)]);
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
