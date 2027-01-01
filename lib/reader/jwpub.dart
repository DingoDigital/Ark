import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/dart.dart';
import 'package:cryptography/cryptography.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;
import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:typed_data/typed_buffers.dart';

import '../jw/place.dart' show catalogued;
import '../study.dart' show books;
import 'shelf.dart' show ShelfError;

/// JW Library's own kind of file, one the person has: a zip in a zip, with the
/// pages in a small database. Its pages carry JW Library's numbers, so what's
/// marked here fits there too (docs/READER.md).
class JwPub {
  JwPub(Uint8List bytes) {
    try {
      final inner = ZipDecoder().decodeBytes(bytes).firstWhere((f) => f.name == 'contents').readBytes()!;
      for (final f in ZipDecoder().decodeBytes(inner)) {
        if (f.isFile) files[f.name] = f;
      }
      _data = files.values.firstWhere((f) => f.name.endsWith('.db')).readBytes()!;
      _path = null;
      _names = files.keys.toSet();
    } catch (_) {
      throw const ShelfError('This .jwpub file couldn\'t be read. It may be damaged.');
    }
  }

  /// Only the database, already unpacked at a path; [names]: what else there is.
  JwPub.at(String path, Set<String> names)
      : _path = path,
        _names = names;
  final files = <String, ArchiveFile>{};
  late final Uint8List _data;
  late final String? _path;
  late final Set<String> _names;
  static var _disks = 0;

  /// The database of a file of one's own is only ever in memory.
  T _with<T>(T Function(CommonDatabase db) f) {
    if (_path case final path?) {
      try {
        final db = sqlite3.open(path, mode: OpenMode.readOnly);
        try {
          return f(db);
        } finally {
          db.close();
        }
      } on SqliteException catch (e) {
        // Gone from the disk, or damaged: the shelf fetches it once more.
        if (const {10, 11, 14, 26}.contains(e.resultCode)) rethrow;
        throw const ShelfError('This one is of a newer kind that Ark doesn\'t know yet.');
      }
    }
    final disk = InMemoryFileSystem(name: 'pub-${_disks++}');
    disk.fileData['/pub.db'] = Uint8Buffer()..addAll(Uint8List.fromList(_data)..setAll(18, const [1, 1]));
    sqlite3.registerVirtualFileSystem(disk);
    try {
      final db = sqlite3.open('/pub.db', vfs: disk.name, mode: OpenMode.readOnly);
      try {
        return f(db);
      } finally {
        db.close();
      }
    } on SqliteException {
      throw const ShelfError('This .jwpub file is of a newer kind that Ark doesn\'t know yet.');
    } finally {
      sqlite3.unregisterVirtualFileSystem(disk);
    }
  }

  /// What it is and what's in it.
  ({String symbol, int issue, int language, String name, List<({int document, String title})> parts, String? cover}) about() => _with((db) {
        final p = db.select('select * from Publication').first;
        if (db.select("select 1 from sqlite_master where name = 'BibleChapter'").isNotEmpty && db.select('select 1 from BibleChapter limit 1').isNotEmpty) {
          throw const ShelfError('This file is a Bible. Ark has its own: Settings, Downloads.');
        }
        final parts = [
          for (final d in db.select('select MepsDocumentId, Title, TocTitle from Document order by DocumentId'))
            (document: d['MepsDocumentId'] as int, title: _plain(_some(d['TocTitle']) ?? _some(d['Title']) ?? 'No title').replaceFirst(RegExp(r'^\d{1,2}/\d{1,2} (?=\D)'), '')), // an issue's date
        ];
        if (parts.isEmpty) throw const ShelfError('There are no words in this file that Ark can show.');
        final issue = int.tryParse('${p['IssueTagNumber'] ?? 0}') ?? 0, pictures = db.select("select FilePath from Multimedia where MimeType like 'image/%' and CategoryType = 15 order by MultimediaId");
        return (
          symbol: '${_some(p['UndatedSymbol']) ?? p['Symbol']}',
          issue: issue,
          language: p['MepsLanguageIndex'] as int? ?? 0,
          name: _plain('${_some(p['Title']) ?? _some(p['ShortTitle']) ?? p['Symbol']}'),
          parts: parts,
          cover: pictures.map((r) => '${r['FilePath']}').where(_names.contains).firstOrNull ?? _names.where((n) => n.contains('_cvr') && n.endsWith('.jpg')).firstOrNull,
        );
      });

  static bool _has(CommonDatabase db, String table, [String? column]) => db.select('pragma table_info("$table")').any((r) => column == null || r['name'] == column);

  /// The chapter and the printed pages of each part, where the file says so.
  List<({int document, int? chapter, int first, int last})> places() => _with((db) => !_has(db, 'Document', 'FirstPageNumber')
      ? const []
      : [
          for (final d in db.select('select * from Document order by DocumentId'))
            (document: d['MepsDocumentId'] as int, chapter: d['ChapterNumber'] as int?, first: d['FirstPageNumber'] as int? ?? 0, last: d['LastPageNumber'] as int? ?? 0),
        ]);

  static String? _some(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
  static String _plain(String s) => s.replaceAll(RegExp('<[^>]*>'), '').replaceAll('\u200b', '').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// One page, written the way jw.org's EPUBs are, so that it's read the same.
  Future<String> page(int document) async {
    final (:key, :body, :notes, :quoted, :from) = _with((db) {
      final p = db.select('select * from Publication').first, issue = '${p['IssueTagNumber'] ?? 0}';
      final d = db.select('select DocumentId, Content from Document where MepsDocumentId = ?', [document]).firstOrNull;
      if (d == null) throw const ShelfError('That part isn\'t in the file.');
      return (
        key: '${p['MepsLanguageIndex']}_${p['Symbol']}_${p['Year']}${issue == '0' || issue.isEmpty ? '' : '_$issue'}',
        body: d['Content'] as Uint8List?,
        notes: [if (_has(db, 'Footnote')) for (final f in db.select('select FootnoteIndex, Content from Footnote where DocumentId = ? order by FootnoteIndex', [d['DocumentId']])) (f['FootnoteIndex'] as int, f['Content'] as Uint8List?)],
        // An issue that quotes nothing can lack the tables for it.
        quoted: !_has(db, 'Extract') || !_has(db, 'DocumentExtract') ? const <String, Uint8List?>{} : {for (final e in db.select('select e.Link, e.Content from Extract e join DocumentExtract x on x.ExtractId = e.ExtractId where x.DocumentId = ?', [d['DocumentId']])) '${e['Link']}': e['Content'] as Uint8List?},
        // Newer files say which publication it's from.
        from: !_has(db, 'DocumentExtract') || !_has(db, 'RefPublication') || !_has(db, 'Extract', 'RefMepsDocumentId')
            ? const <String, Map<String, Object?>>{}
            : {
                for (final e in db.select('select e.Link, e.Caption, e.RefMepsDocumentId, e.RefBeginParagraphOrdinal, e.RefEndParagraphOrdinal, r.UndatedSymbol, r.IssueTagNumber, r.ShortTitle from Extract e join DocumentExtract x on x.ExtractId = e.ExtractId join RefPublication r on r.RefPublicationId = e.RefPublicationId where x.DocumentId = ? and r.MepsLanguageIndex = ?', [d['DocumentId'], p['MepsLanguageIndex']]))
                  '${e['Link']}': {
                    'pub': catalogued('${e['UndatedSymbol']}|${int.tryParse('${e['IssueTagNumber'] ?? 0}') ?? 0}'), 'doc': e['RefMepsDocumentId'], 'first': e['RefBeginParagraphOrdinal'], 'last': e['RefEndParagraphOrdinal'], //
                    'name': _plain('${_some(e['Caption'])?.split('<span class="etitle">').first ?? _some(e['ShortTitle']) ?? e['UndatedSymbol']}'),
                  },
              },
      );
    });
    final page = html.parseFragment(await _words(body, key), container: 'body');
    final under = StringBuffer(), asides = StringBuffer();
    for (final e in page.querySelectorAll('img')) {
      e.attributes['src'] = (e.attributes['src'] ?? '').replaceFirst('jwpub-media://', '');
    }
    var n = 0;
    for (final a in page.querySelectorAll('a')) {
      final to = a.attributes['href'] ?? '', verse = RegExp(r'^jwpub://b/[^/]*/(\d+):(\d+):(\d+)-(\d+):(\d+):(\d+)').firstMatch(to);
      if (verse != null) {
        final v = [for (var i = 1; i < 7; i++) int.parse(verse[i]!)];
        if (v[0] < 1 || v[0] > 66) continue;
        // One that runs into the next chapter opens at its start.
        final last = v[3] == v[0] && v[4] == v[1] && v[5] > v[2] ? '-${v[5]}' : '';
        a.attributes['href'] = '#citation-${++n}';
        asides.write('<div class="extScrpCite" id="citation-$n"><p>${books[v[0] - 1].name} ${v[1]}:${v[2]}$last</p></div>');
      } else if (quoted[to.replaceFirst('jwpub://', '').split(r'$').first] ?? quoted[to.replaceFirst('jwpub://', '')] case final Uint8List words) {
        a.attributes['href'] = '#extract-${++n}';
        final f = from[to.replaceFirst('jwpub://', '').split(r'$').first] ?? from[to.replaceFirst('jwpub://', '')] ?? const {};
        asides.write('<div class="extScrpCite" id="extract-$n"${[for (final MapEntry(:key, :value) in f.entries) if (value != null) ' data-$key="${const HtmlEscape().convert('$value')}"'].join()}>${await _words(words, key)}</div>');
      }
    }
    for (final s in page.querySelectorAll('span[data-fnid]')) {
      s.replaceWith(Element.tag('a')
        ..attributes['href'] = '#footnote${s.attributes['data-fnid']}'
        ..text = '*'); // it says a, b, c; jw.org's EPUBs have a star
    }
    for (final (i, words) in notes) {
      under.write('<div id="footnote$i">${(await _words(words, key)).replaceAll('id="footnote', 'data-was="')}</div>');
    }
    final out = Element.tag('body')..nodes.addAll([...page.nodes]);
    return '${out.innerHtml}<div class="groupExt">$asides</div><div class="groupFootnote">$under</div>';
  }

  /// The words are scrambled, the same way for everyone: AES with a key made
  /// from what the publication is called, then packed.
  static Future<String> _words(Uint8List? packed, String name) async {
    if (packed == null || packed.isEmpty) return '';
    if (!can) throw const ShelfError('This copy of Ark can\'t read .jwpub files.');
    final from = const DartSha256().hashSync(name.codeUnits).bytes, key = [for (var i = 0; i < 32; i++) from[i] ^ int.parse(mix.substring(i * 2, i * 2 + 2), radix: 16)];
    try {
      final clear = await DartAesCbc.with128bits(macAlgorithm: MacAlgorithm.empty).decrypt(SecretBox(packed, nonce: key.sublist(16), mac: Mac.empty), secretKey: SecretKeyData(key.sublist(0, 16)));
      return utf8.decode(const ZLibDecoder().decodeBytes(clear));
    } catch (_) {
      throw const ShelfError('This .jwpub file is of a newer kind that Ark doesn\'t know yet.');
    }
  }

  /// What the scramble is made with isn't in the code: the build puts it in
  /// (docs/READER.md).
  static String mix = const String.fromEnvironment('JWPUB');
  static bool get can => mix.length == 64;
}
