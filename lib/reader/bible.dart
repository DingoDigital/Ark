import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../study.dart';

/// The New World Translation, fetched once from jw.org's public downloads
/// onto this device. Never in the repo and never through the mailbox
/// (docs/READER.md).
class Bible {
  Bible._(this._text);
  final List<List<Map<int, String>>> _text; // book, chapter, verse

  static const _link = 'https://b.jw-cdn.org/apis/pub-media/GETPUBMEDIALINKS?output=json&langwritten=E&alllangs=0&pub=nwt&fileformat=EPUB';
  static File _file(String folder) => File('$folder/bible-E.gz');

  /// Verse 0 is what stands above a psalm.
  Map<int, String> chapter(int book, int chapter) => _text[book - 1][chapter - 1];

  List<({int book, int chapter, int verse, String text})> find(String words, {int most = 200}) {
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

  static Future<void> drop(String folder) async {
    if (await _file(folder).exists()) await _file(folder).delete();
  }

  static Future<Bible?> load(String folder) async {
    final f = _file(folder);
    if (!await f.exists()) return null;
    final bytes = await f.readAsBytes();
    return Bible._(await Isolate.run(() => _read(bytes)));
  }

  static List<List<Map<int, String>>> _read(List<int> bytes) => [
        for (final b in jsonDecode(utf8.decode(gzip.decode(bytes))) as List)
          [for (final c in b as List) {for (final v in (c as Map<String, Object?>).entries) int.parse(v.key): v.value! as String}],
      ];

  /// Downloads it, checks that it's whole, and keeps the text.
  static Future<Bible> fetch(String folder, void Function(double part) progress) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      Future<HttpClientResponse> get(Uri u) async {
        if (u.scheme != 'https' || !u.host.endsWith('.jw-cdn.org')) throw const HttpException('Not a jw.org address');
        final a = await (await client.getUrl(u)).close();
        return a.statusCode == 200 ? a : throw HttpException('jw.org answered ${a.statusCode}');
      }

      final about = jsonDecode(await utf8.decodeStream(await get(Uri.parse(_link)))) as Map;
      final file = ((((about['files'] as Map)['E'] as Map)['EPUB'] as List).first as Map);
      final size = file['filesize'] as int, all = BytesBuilder(copy: false);
      await for (final part in (await get(Uri.parse((file['file'] as Map)['url'] as String))).timeout(const Duration(seconds: 30))) {
        all.add(part);
        progress((all.length / size).clamp(0, 1));
      }
      final book = all.takeBytes();
      if (book.length != size) throw const HttpException('The download was cut short');
      final kept = await _pack(book);
      final f = _file(folder), part = File('${f.path}.part');
      await part.writeAsBytes(kept, flush: true);
      await part.rename(f.path);
      return (await load(folder))!;
    } finally {
      client.close(force: true);
    }
  }

  /// On its own, so that nothing but the file goes to the other thread.
  static Future<List<int>> _pack(Uint8List epub) => Isolate.run(() => gzip.encode(utf8.encode(jsonEncode([
        for (final b in unpack(epub)) [for (final c in b) {for (final v in c.entries) '${v.key}': v.value}],
      ]))));

  static const _firstBook = 1001061105;

  static List<List<Map<int, String>>> unpack(Uint8List epub) {
    final zip = ZipDecoder().decodeBytes(epub), out = <List<Map<int, String>>>[];
    for (final b in books) {
      final chapters = <Map<int, String>>[];
      for (var c = 1; c <= b.chapters; c++) {
        final f = zip.findFile('OEBPS/${_firstBook + b.number - 1}${c == 1 ? '' : '-split$c'}.xhtml');
        final verses = f == null ? const <int, String>{} : read(utf8.decode(f.readBytes()!), c);
        if (verses.length < 2) throw FormatException('${b.name} $c is missing');
        chapters.add(verses);
      }
      out.add(chapters);
    }
    return out;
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
        .replaceAll(RegExp('<span class="w_ch">.*?</span>', dotAll: true), '')
        .replaceAll(RegExp(r'<strong>\s*<sup>\s*\d+\s*</sup>\s*</strong>'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAllMapped(RegExp('<span id="chapter${chapter}_verse(\\d+)"></span>'), (m) => '\u0001${m[1]}\u0002')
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
