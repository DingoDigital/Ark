import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../study.dart';

/// A language jw.org has the Bible in, by its own code (`E`, `S`, `TPO`).
typedef Tongue = ({String code, String name});

/// The New World Translation in one language, fetched once from jw.org's
/// public downloads onto this device. Never in the repo and never through the
/// mailbox (docs/READER.md). `E84` is the English edition of 1984.
class Bible {
  Bible._(this.code, this._names, this._text);
  final String code;
  final List<String> _names;
  final List<List<Map<int, String>>> _text; // book, chapter, verse

  static const english = 'E', old = 'E84';
  static String _link(String code) => 'https://b.jw-cdn.org/apis/pub-media/GETPUBMEDIALINKS?output=json&langwritten=${code == old ? 'E' : code}&alllangs=0&pub=${code == old ? 'bi12' : 'nwt'}&fileformat=EPUB';
  static File _file(String folder, [String code = english]) => RegExp(r'^[A-Z0-9]{1,8}$').hasMatch(code) ? File('$folder/bible-$code.gz') : throw const FormatException('Not a language');

  /// Which ones are on this device.
  static Future<List<String>> kept(String folder) async => [
        await for (final f in Directory(folder).list())
          if (RegExp(r'bible-([A-Z0-9]+)\.gz$').firstMatch(f.path)?[1] case final String c) c,
      ];

  /// JW Library's own number for this language, where it's known: highlights
  /// belong to the words of one language (docs/READER.md).
  int? get number => const {'E': 0, 'S': 1, 'X': 2, 'F': 3, 'I': 4, 'T': 5, 'O': 6, 'J': 7}[code];

  /// Whether a highlight made in that Bible is on these words.
  bool same(String? symbol, int? language) => (symbol == 'bi12' || symbol == 'Rbi8' ? code == old : code != old && (language ?? 0) == number);

  /// Ark counts words as JW Library does in this one alone.
  bool get marks => code == english;

  bool get english84 => code == english || code == old;

  /// The book's name in this language.
  String name(int book) => _names.length >= book && _names[book - 1].isNotEmpty ? _names[book - 1] : books[book - 1].name;

  late final bool fromRight = RegExp('[\u0590-\u08ff]').hasMatch(chapter(40, 1).values.join());

  /// Every language the Bible can be had in, kept for next time.
  static Future<List<Tongue>> tongues(String folder) async {
    final f = File('$folder/bible-languages.json');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final a = await (await client.getUrl(Uri.parse('https://b.jw-cdn.org/apis/pub-media/GETPUBMEDIALINKS?output=json&alllangs=1&langwritten=E&pub=nwt&fileformat=EPUB'))).close().timeout(const Duration(seconds: 20));
      final all = (jsonDecode(await utf8.decodeStream(a)) as Map)['languages'] as Map;
      await f.writeAsString(jsonEncode({for (final e in all.entries) e.key: (e.value as Map)['name']}));
    } catch (_) {
      if (!await f.exists()) rethrow;
    } finally {
      client.close(force: true);
    }
    return [for (final e in (jsonDecode(await f.readAsString()) as Map).entries) (code: '${e.key}', name: '${e.value}')]..sort((a, b) => a.name.compareTo(b.name));
  }

  /// The languages' names, as far as they were looked up before.
  static Future<Map<String, String>> named(String folder) async {
    final f = File('$folder/bible-languages.json');
    return {if (await f.exists()) ...(jsonDecode(await f.readAsString()) as Map).cast<String, String>(), english: 'English', old: 'English, 1984'};
  }

  /// Verse 0 is what stands above a psalm. Empty where a language doesn't
  /// have that book yet.
  Map<int, String> chapter(int book, int chapter) => _text[book - 1].length < chapter ? const {} : _text[book - 1][chapter - 1];

  /// All of its text, verse by verse.
  List<String> get everything => [for (final b in _text) for (final c in b) ...c.values];

  static const most = 200;
  List<({int book, int chapter, int verse, String text})> find(String words, {int most = most}) {
    final want = words.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final out = <({int book, int chapter, int verse, String text})>[];
    if (want.isEmpty) return out;
    for (final (b, book) in _text.indexed) {
      for (final (c, chapter) in book.indexed) {
        for (final v in chapter.entries) {
          final all = v.value.toLowerCase();
          if (!want.every(all.contains)) continue;
          out.add((book: b + 1, chapter: c + 1, verse: v.key, text: v.value));
          if (out.length == most) return out;
        }
      }
    }
    return out;
  }

  List<({int book, int chapter, int verse, String text, String low})>? _low;

  /// The same, the best first: the words just as they were typed, then whole
  /// words, then parts of words.
  List<({int book, int chapter, int verse, String text})> search(String words, {int most = most}) {
    String flat(String s) => s.toLowerCase().replaceAll('’', "'").replaceAll(RegExp('[“”‘"\u200b]'), '').replaceAll(RegExp(r'[\s\u00a0]+'), ' ');
    final all = flat(words).trim(), want = all.split(' ').where((w) => w.isNotEmpty).toList();
    if (want.isEmpty) return const [];
    final verses = _low ??= [
      for (final (b, book) in _text.indexed)
        for (final (c, chapter) in book.indexed)
          for (final v in chapter.entries) (book: b + 1, chapter: c + 1, verse: v.key, text: v.value, low: flat(v.value)),
    ];
    final whole = [for (final w in want) RegExp('(?<!\\p{L})${RegExp.escape(w)}(?!\\p{L})', unicode: true)], sorts = [for (var i = 0; i < 3; i++) <({int book, int chapter, int verse, String text})>[]];
    for (final v in verses) {
      if (!want.every(v.low.contains)) continue;
      final sort = want.length > 1 && v.low.contains(all) ? 0 : whole.every(v.low.contains) ? 1 : 2;
      if (sorts[sort].length < most) sorts[sort].add((book: v.book, chapter: v.chapter, verse: v.verse, text: v.text));
      if (sorts[0].length == most) break;
    }
    return [for (final s in sorts) ...s].take(most).toList();
  }

  /// Lets go of what only searching needs.
  void rest() => _low = null;

  static Future<void> drop(String folder, [String code = english]) async {
    if (await _file(folder, code).exists()) await _file(folder, code).delete();
  }

  static Future<Bible?> load(String folder, [String code = english]) async {
    final f = _file(folder, code);
    if (!await f.exists()) return null;
    final (names, text) = await _reading(await f.readAsBytes());
    return Bible._(code, names, text);
  }

  static Future<(List<String>, List<List<Map<int, String>>>)> _reading(Uint8List bytes) => Isolate.run(() => _read(bytes));

  /// Ark's first ones held only the text, without the books' names.
  static (List<String>, List<List<Map<int, String>>>) _read(List<int> bytes) {
    final all = jsonDecode(utf8.decode(gzip.decode(bytes)));
    return (
      all is Map ? (all['names'] as List).cast<String>() : const [],
      [
        for (final b in (all is Map ? all['text'] : all) as List)
          [for (final c in b as List) {for (final v in (c as Map<String, Object?>).entries) int.parse(v.key): v.value! as String}],
      ],
    );
  }

  /// Downloads it, checks that it's whole, and keeps the text.
  static Future<Bible> fetch(String folder, void Function(double part) progress, [String code = english]) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      Future<HttpClientResponse> get(Uri u) async {
        if (u.scheme != 'https' || !u.host.endsWith('.jw-cdn.org')) throw const HttpException('Not a jw.org address');
        final a = await (await client.getUrl(u)).close();
        return a.statusCode == 200 ? a : throw HttpException('jw.org answered ${a.statusCode}');
      }

      final about = jsonDecode(await utf8.decodeStream(await get(Uri.parse(_link(code))))) as Map;
      final file = ((((about['files'] as Map)[code == old ? 'E' : code] as Map)['EPUB'] as List).first as Map);
      final size = file['filesize'] as int, all = BytesBuilder(copy: false);
      await for (final part in (await get(Uri.parse((file['file'] as Map)['url'] as String))).timeout(const Duration(seconds: 30))) {
        all.add(part);
        progress((all.length / size).clamp(0, 1));
      }
      final book = all.takeBytes();
      if (book.length != size) throw const HttpException('The download was cut short');
      final kept = await _pack(book);
      final f = _file(folder, code), part = File('${f.path}.part');
      await part.writeAsBytes(kept, flush: true);
      await part.rename(f.path);
      return (await load(folder, code))!;
    } finally {
      client.close(force: true);
    }
  }

  /// On its own, so that nothing but the file goes to the other thread.
  static Future<List<int>> _pack(Uint8List epub) => Isolate.run(() {
        final (names, text) = unpack(epub);
        return gzip.encode(utf8.encode(jsonEncode({
          'names': names,
          'text': [for (final b in text) [for (final c in b) {for (final v in c.entries) '${v.key}': v.value}]],
        })));
      });

  static const _firstBook = 1001061105;

  /// The books' names and their verses. Some languages don't have every book
  /// yet; a book that's there must be there whole.
  static (List<String>, List<List<Map<int, String>>>) unpack(Uint8List epub) {
    final zip = ZipDecoder().decodeBytes(epub), out = <List<Map<int, String>>>[], names = <String>[];
    final older = [for (final f in zip) if (RegExp(r'^OEBPS/\d\d_BI12_[^-]*\.xhtml$').hasMatch(f.name)) f.name.substring(0, f.name.length - 6)]..sort();
    for (final b in books) {
      final base = older.isEmpty ? 'OEBPS/${_firstBook + b.number - 1}' : older[b.number + 3], chapters = <Map<int, String>>[];
      var name = '';
      for (var c = 1; c <= b.chapters; c++) {
        final f = zip.findFile('$base${c == 1 ? '' : '-split$c'}.xhtml');
        if (f == null && c == 1) break;
        final page = f == null ? '' : utf8.decode(f.readBytes()!), verses = f == null ? const <int, String>{} : read(page, c);
        if (verses.length < 2) throw FormatException('${b.name} $c is missing');
        if (c == 1) name = RegExp(r'<a href="biblebooknav\.xhtml">(.*?)</a>').firstMatch(page)?[1]?.replaceAll(RegExp('<[^>]*>|&[^;]*;'), ' ').trim() ?? '';
        chapters.add(verses);
      }
      names.add(name);
      out.add(chapters);
    }
    if (out.where((b) => b.isNotEmpty).length < 20) throw const FormatException('That isn\'t a Bible');
    return (names, out);
  }

  /// The verses of one chapter's page, without footnote marks.
  static Map<int, String> read(String page, int chapter) {
    var t = page.substring(page.indexOf('<body'));
    final notes = t.indexOf(RegExp('<div class="groupFootnote'));
    if (notes >= 0) t = t.substring(0, notes);
    t = t
        .replaceAll(RegExp('<header>.*?</header>', dotAll: true), '')
        .replaceAll(RegExp('<p class="w_navigation.*?</p>', dotAll: true), '')
        .replaceAll(RegExp('<a epub:type="noteref".*?</a>', dotAll: true), '')
        .replaceAll(RegExp('<p class="w_biblebookname">.*?</p>|<p class="st">.*?</p>|<rt>.*?</rt>', dotAll: true), '')
        .replaceAll(RegExp('<span class="w_ch">.*?</span>', dotAll: true), '')
        .replaceAll(RegExp(r'<(strong|b)>\s*<sup>\s*\d+\s*</sup>\s*</\1>'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAllMapped(RegExp('<(?:span|a) id="chapter${chapter}_verse(\\d+)"></(?:span|a)>'), (m) => '\u0001${m[1]}\u0002')
        .replaceAll(RegExp('</p>|</div>|<br ?/>'), '\n')
        .replaceAll(RegExp('<[^>]*>'), '')
        .replaceAllMapped(RegExp('&(#x?)?([0-9A-Za-z]+);'), (m) => switch (m[1]) {
              '#' => String.fromCharCode(int.parse(m[2]!)),
              '#x' => String.fromCharCode(int.parse(m[2]!, radix: 16)),
              _ => const {'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': ' '}[m[2]] ?? m[0]!,
            });
    final out = <int, String>{}, parts = t.split('\u0001');
    void put(int v, String text) {
      final clean = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).join('\n');
      if (clean.isNotEmpty) out[v] = clean;
    }

    put(0, parts.first);
    for (final p in parts.skip(1)) {
      final i = p.indexOf('\u0002');
      put(int.parse(p.substring(0, i)), p.substring(i + 1));
    }
    return out;
  }
}
