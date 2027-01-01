import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';

import '../ark.dart';
import '../bookmarks.dart' show bookmarkName;
import '../jw/place.dart';
import '../parts.dart' show colourNames;
import '../rich.dart';
import '../study.dart';
import 'given.dart';
import 'words.dart';

/// Everything out of Ark as ordinary files: a web page for each note and study,
/// in folders, with the pictures and recordings beside them and a list at the
/// front. Readable without Ark, on anything, for as long as there are browsers.
/// Of publications only the reference goes along, never their words.

/// Where the files go: a folder, or one .zip.
abstract class Outbox {
  Future<void> put(String path, List<int> bytes, DateTime? at);
  Future<void> close();
}

class FolderBox implements Outbox {
  FolderBox(this.dir);
  final Directory dir;

  /// A new folder in [inside]: nothing that's there is ever written over.
  static Future<FolderBox> fresh(String inside, String name) async {
    for (var n = 1;; n++) {
      final d = Directory('$inside${Platform.pathSeparator}$name${n == 1 ? '' : ' ($n)'}');
      if (await d.exists()) continue;
      return FolderBox(await d.create(recursive: true));
    }
  }

  @override
  Future<void> put(String path, List<int> bytes, DateTime? at) async {
    final f = File([dir.path, ...path.split('/')].join(Platform.pathSeparator));
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes);
    if (at != null) await f.setLastModified(at).catchError((_) {});
  }

  @override
  Future<void> close() async {}
}

/// Written as it goes, so it never has to fit in memory.
class ZipBox implements Outbox {
  ZipBox(String path) {
    _zip.create(path);
  }
  final _zip = ZipFileEncoder();
  static final _packed = RegExp(r'\.(jpg|png|webp|gif|m4a|mp3|aac|ogg|opus|flac|mp4)$');

  @override
  Future<void> put(String path, List<int> bytes, DateTime? at) async {
    final f = ArchiveFile.bytes(path, bytes is Uint8List ? bytes : Uint8List.fromList(bytes));
    if (at != null) f.lastModTime = at.millisecondsSinceEpoch ~/ 1000;
    // Pictures and sound don't get any smaller.
    if (_packed.hasMatch(path)) f.compression = CompressionType.none;
    _zip.addArchiveFile(f);
  }

  @override
  Future<void> close() => _zip.close();
}

/// What came out, and what couldn't: sound that's on another device, pictures
/// that haven't come across yet.
class TakenOut {
  int notes = 0, studies = 0, pictures = 0, recordings = 0, elsewhere = 0, missing = 0;
}

/// Thrown when it was stopped halfway.
class Stopped implements Exception {
  const Stopped();
}

class Everything {
  Everything(this.ark);
  final Ark ark;
  final done = TakenOut();
  final _taken = <String>{}, _pictures = <String, String>{}, _pageOf = <String, String>{}, _clipOf = <String, String>{};

  /// A path nothing else has; Windows doesn't tell capitals from small ones.
  String _free(String folder, String name, String type) {
    for (var n = 1;; n++) {
      final path = '$folder/${fileName(name, most: 60)}${n == 1 ? '' : ' ($n)'}.$type';
      if (_taken.add(path.toLowerCase())) return path;
    }
  }

  static String _folder(String top, String section) => [top, for (final s in section.split('/')) if (s.trim().isNotEmpty) fileName(s, most: 40)].join('/');

  /// From a page in [folder] to the file at [path].
  static String _from(String folder, String path) => [for (final _ in folder.split('/')) '..', ...path.split('/').map(Uri.encodeComponent)].join('/');

  static String _day(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

  /// Puts it all in [box]. [step] hears how far it is, from 0 to 1, and answers
  /// whether to go on.
  Future<TakenOut> into(Outbox box, bool Function(double) step) async {
    final study = ark.study, clips = ark.clips, total = study.notes.length + study.pages.length + clips.length + 1;
    var n = 0;
    final watch = Stopwatch()..start();
    Future<void> on() async {
      if (!step(++n / total)) throw const Stopped();
      // The screen goes on moving meanwhile.
      if (watch.elapsedMilliseconds > 8) {
        await Future<void>.delayed(Duration.zero);
        watch.reset();
      }
    }

    // First where everything will be, so pages can lead to each other.
    final names = {for (final p in study.pages) p.id: p.name};
    for (final p in study.pages) {
      _pageOf[p.id] = _free(_folder(p.sticky ? 'Sticky notes' : 'Studies', p.section), p.name, 'html');
    }
    final where = {for (final m in study.notes) m: _free('Notes/${fileName(_group(m), most: 50)}', m.title.isEmpty ? m.where : m.title, 'html')};
    for (final c in clips) {
      if (await ark.vault.hasFile(c.file)) {
        _clipOf[c.id] = _free('Recordings', c.title, RegExp(r'^\w{1,5}$').hasMatch(c.type) ? c.type : 'm4a');
      } else {
        done.elsewhere++;
      }
    }

    for (final c in clips) {
      if (_clipOf[c.id] case final path?) {
        await box.put(path, await ark.vault.file(c.file), c.made);
        done.recordings++;
      }
      await on();
    }

    Future<void> page(String path, String title, Rich rich, List<String> about, DateTime at) async {
      final folder = path.substring(0, path.lastIndexOf('/'));
      final g = await give(ark, title, rich, about: about, link: (p) => switch (p) {
            ScrollPart(:final id) || Pin(:final id) || NotePart(:final id) when _pageOf[id] != null => (names[id]!, _from(folder, _pageOf[id]!)),
            ClipPart(:final id) when _clipOf[id] != null => (clips.firstWhere((c) => c.id == id).title, _from(folder, _clipOf[id]!)),
            _ => null,
          });
      for (final p in [for (final l in g.lines) ...[l.part, for (final b in l.beside) b.part]]) {
        if (p is! GPicture || _pictures.containsKey(p.file)) continue;
        final to = _pictures[p.file] = 'Pictures/${_pictures.length + 1}.${p.kind == 'png' ? 'png' : 'jpg'}';
        await box.put(to, p.bytes, null);
        done.pictures++;
      }
      await box.put(path, utf8.encode(asPage(g, picture: (p) => _from(folder, _pictures[p.file]!), up: ('Everything', _from(folder, 'index.html')))), at);
      await on();
    }

    for (final p in study.pages) {
      await page(_pageOf[p.id]!, p.title, p.rich, [if (names[p.under] case final up?) 'In "$up"', if (p.tags.isNotEmpty) 'Tags: ${p.tags.join(', ')}', _day(p.changed)], p.changed);
      done.studies++;
    }
    for (final MapEntry(key: m, value: path) in where.entries) {
      await page(path, m.title, m.rich.rich, [if (m.at != null || m.book != null) m.where, if (m.tags.isNotEmpty) 'Tags: ${m.tags.join(', ')}', if (m.colour > 0) colourNames[m.colour - 1], _day(m.changed)], m.changed);
      done.notes++;
    }

    // The rest are lists, each on a page of its own.
    final more = <(String, String, int)>[];
    Future<void> list(String name, List<(String, List<List<String>>)> parts) async {
      if (parts.isEmpty) return;
      final lines = [
        for (final (head, rows) in parts) ...[
          GLine([Bit(head)], head: 2),
          for (final r in rows)
            if (r.length == 1) GLine([Bit(r[0])], list: 'bullet') else ...[GLine([Bit(r[0], bold: true)]), GLine([Bit(r[1])], indent: 1)],
        ],
      ];
      await box.put('$name.html', utf8.encode(asPage(Given(name, lines), up: ('Everything', 'index.html'))), null);
      more.add((name, '$name.html', parts.fold(0, (n, p) => n + p.$2.length)));
    }

    final written = <String, List<List<String>>>{};
    for (final a in [for (final l in study.answers.values) ...l]) {
      if (!a.tick && a.text.trim().isNotEmpty) (written[_title(a.at)] ??= []).add(['Box ${(written[_title(a.at)]?.length ?? 0) + 1}', a.text.trim()]);
    }
    await list('Answers', [for (final e in written.entries) (e.key, e.value)]);
    await list('Highlights', _marks());
    await list('Bookmarks', [
      for (final e in _by(study.bookmarks, (b) => publicationNameOf(b.at)).entries)
        (e.key, [for (final b in e.value) [bookmarkName(b)]]),
    ]);
    if (clips.isNotEmpty) await list('Recordings', [('Recordings', [for (final c in clips) [_clipOf[c.id] == null ? '${c.title} (it\'s on ${ark.nameOf(c.on)})' : c.title]])]);
    await box.put('index.html', utf8.encode(_index(study, where, names, more)), null);
    step(1);
    return done;
  }

  static Map<String, List<T>> _by<T>(Iterable<T> all, String Function(T) of) {
    final out = <String, List<T>>{};
    for (final x in all) {
      (out[of(x)] ??= []).add(x);
    }
    return out;
  }

  /// The folder a note goes in: its Bible book, its publication, or on its own.
  static String _group(Note n) => n.book != null ? '${'${n.book}'.padLeft(2, '0')} ${books[n.book! - 1].name}' : n.at == null ? 'On their own' : publicationNameOf(n.at!);

  String _title(Place at) => [?ark.study.titles[at.key], publicationNameOf(at)].join(', ');

  /// By reference and colour only: the words are the publication's.
  List<(String, List<List<String>>)> _marks() {
    final s = ark.study, bible = [...s.marks]..sort((a, b) => a.book != b.book ? a.book - b.book : a.chapter != b.chapter ? a.chapter - b.chapter : a.verse - b.verse);
    final out = <(String, List<List<String>>)>[];
    for (final e in _by(bible.where((m) => m.book > 0), (m) => books[m.book - 1].name).entries) {
      out.add((e.key, [for (final m in e.value) ['${m.chapter}:${m.verse}, ${_colour(m)}']]));
    }
    final inside = <String, List<List<String>>>{};
    for (final r in ark.records.of('mark')) {
      if (r.gone || r['place'] is! String) continue;
      final at = Place.parse(r['place']! as String);
      if (at.isBible) continue;
      for (final m in s.inDocuments[at.document] ?? const <Mark>[]) {
        if (m.id == r.id) (inside[_title(at)] ??= []).add(['Paragraph ${m.verse}, ${_colour(m)}']);
      }
    }
    return [...out, for (final e in inside.entries) (e.key, e.value)];
  }

  static String _colour(Mark m) => m.colour > 0 && m.colour <= colourNames.length ? colourNames[m.colour - 1].toLowerCase() : 'plain';

  String _index(Study study, Map<Note, String> where, Map<String, String> names, List<(String, String, int)> more) {
    const safe = HtmlEscape(HtmlEscapeMode.attribute);
    String href(String path) => path.split('/').map(Uri.encodeComponent).join('/');
    String part(String name, List<(String, String)> all) => '<details><summary>${safe.convert(name)} <span class="small">${all.length}</span></summary>\n<ul>\n${[for (final (t, p) in all) '<li><a href="${href(p)}">${safe.convert(t)}</a></li>\n'].join()}</ul></details>\n';
    final out = StringBuffer();
    void section(String head, Map<String, List<(String, String)>> parts) {
      if (parts.isEmpty) return;
      out.writeln('<h2>$head</h2>');
      for (final k in parts.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()))) {
        out.write(part(k, parts[k]!));
      }
    }

    Map<String, List<(String, String)>> leaves(bool sticky) => {for (final e in _by(study.pages.where((p) => p.sticky == sticky), (p) => p.section.isEmpty ? 'No folder' : p.section).entries) e.key: [for (final p in e.value) (p.name, _pageOf[p.id]!)]};
    section('Studies', leaves(false));
    section('Sticky notes', leaves(true));
    section('Notes', {for (final e in _by(where.entries, (e) => _group(e.key)).entries) e.key: [for (final x in e.value) (x.key.title.isEmpty ? x.key.where : x.key.title, x.value)]});
    if (more.isNotEmpty) out.writeln('<h2>Lists</h2>\n<ul>${[for (final (n, p, c) in more) '<li><a href="${href(p)}">$n</a> <span class="small">$c</span></li>'].join()}</ul>');
    return '''
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Out of Ark</title>
<style>
$pageStyle
summary { cursor: pointer; font-weight: bold; padding: .25em 0; }
</style>
</head>
<body>
<h1>Out of Ark</h1>
<p class="about">${_day(DateTime.now())}. These are ordinary files: whoever has them can read them.</p>
$out</body>
</html>
''';
  }
}
