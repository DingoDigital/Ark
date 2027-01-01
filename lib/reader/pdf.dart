import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show Rect;

import 'package:pdfrx_engine/pdfrx_engine.dart';

import 'article.dart';
import 'shelf.dart' show ShelfError;

/// A PDF, open. It's read from memory: nothing of it is written anywhere.
class PdfPages {
  PdfPages(this._bytes);
  final Uint8List _bytes;
  Future<PdfDocument>? _doc;

  /// It goes on in a thread of its own, whoever asked first, so nothing of the
  /// one who asks may cling to it. What goes wrong is told to whoever asks.
  static Future<T> _apart<T>(Future<T> Function() f) {
    final c = Completer<T>();
    Zone.root.run(() => f().then(c.complete, onError: c.completeError));
    return c.future;
  }

  Future<PdfDocument> _open() => _doc ??= () async {
        try {
          await pdfrxInitialize(tmpPath: Directory.systemTemp.path);
          final d = await PdfDocument.openData(_bytes, sourceName: 'own ${identityHashCode(this)}', maxSizeToCacheOnMemory: 64 << 20);
          if (d.pages.isEmpty) throw const ShelfError('There are no pages in this PDF.');
          return d;
        } on PdfPasswordException {
          throw const ShelfError('This PDF has a password. Save a copy without it, and add that.');
        } on PdfException {
          throw const ShelfError('This PDF couldn\'t be read. It may be damaged.');
        }
      }();

  /// Lets go of the memory. Whatever asks for a page next opens it again.
  Future<void> close() => _apart(_close);
  Future<void> _close() async {
    final d = _doc;
    _doc = null;
    if (d != null) await d.then((d) => d.dispose(), onError: (_) {});
  }

  /// What to call each page: its number, and the chapter that starts there.
  Future<List<String>> titles() => _apart(_titles);
  Future<List<String>> _titles() async {
    final d = await _open(), starts = <int, String>{};
    void go(List<PdfOutlineNode> all, int deep) {
      for (final o in all) {
        final n = o.dest?.pageNumber, t = o.title.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (n != null && t.isNotEmpty) starts.putIfAbsent(n, () => t);
        if (deep < 2) go(o.children, deep + 1);
      }
    }

    try {
      go(await d.loadOutline(), 0);
    } catch (_) {} // the numbers will do
    return [for (var i = 1; i <= d.pages.length; i++) starts[i] == null ? 'Page $i' : 'Page $i: ${starts[i]}'];
  }

  /// The words of page [i], from 0.
  Future<Article> article(int id, int i) => _apart(() => _article(id, i));
  Future<Article> _article(int id, int i) async {
    final p = (await _open()).pages[i], raw = await p.loadText();
    final boxes = [
      for (final r in raw?.charRects ?? const <PdfRect>[])
        () {
          final t = r.rotate(p.rotation.index, p);
          return Rect.fromLTRB(t.left, p.height - t.top, t.right, p.height - t.bottom);
        }(),
    ];
    final found = pieces(raw?.fullText ?? '', boxes);
    return Article(id, [for (final (n, f) in found.indexed) Block(f.kind, pid: n + 1, runs: [Run(f.text)])], const {}, plan: PagePlan(p.width, p.height, {for (final (n, f) in found.indexed) n + 1: f.letters}));
  }

  /// Page [i] as a picture, [width] dots wide.
  Future<ui.Image> picture(int i, int width) => _apart(() => _picture(i, width));
  Future<ui.Image> _picture(int i, int width) async {
    final d = await _open();
    final p = d.pages[i], h = (width * p.height / p.width).round();
    final got = await p.render(width: width, height: h, fullWidth: width.toDouble(), fullHeight: h.toDouble(), backgroundColor: 0xFFFFFFFF);
    if (got == null) throw const ShelfError('This page couldn\'t be drawn.');
    try {
      final from = await ui.ImmutableBuffer.fromUint8List(got.pixels), about = ui.ImageDescriptor.raw(from, width: got.width, height: got.height, pixelFormat: ui.PixelFormat.bgra8888);
      try {
        return (await (await about.instantiateCodec()).getNextFrame()).image;
      } finally {
        about.dispose();
        from.dispose();
      }
    } finally {
      got.dispose();
    }
  }

  Future<Uint8List> front() async {
    final i = await picture(0, 400);
    try {
      return (await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    } finally {
      i.dispose();
    }
  }
}

typedef Piece = ({BlockKind kind, String text, List<Rect?> letters});

/// Puts a page's loose letters together to lines, and those to paragraphs.
///
/// Highlights are kept as "words 3 to 9 of piece 5", so what this gives for a
/// page must never change: `test/reader/pdf_test.dart` holds it still.
List<Piece> pieces(String text, List<Rect> at) {
  final lines = <_Line>[];
  _Line? line;
  for (var i = 0; i < text.length && i < at.length; i++) {
    final c = text[i], r = at[i], code = text.codeUnitAt(i);
    if (c == '\n' || c == '\r') {
      line = null;
      continue;
    }
    // Where a word is broken over two lines.
    final broken = code == 0xFFFE || code == 0xAD || code == 2;
    if (broken) {
      line?.broken = true;
      continue;
    }
    if (code < 32 || code == 0xFFFF || code == 0xFEFF || code == 0x200B) continue;
    final space = c.trim().isEmpty;
    if (space && (line == null || line._space)) continue;
    // A line can go on in the next without a sign.
    if (!space && line != null && line.broken) line = null;
    if (!space && line != null && line.box != null && r.height > 0 && r.right < line.box!.left + line.box!.width * .5 && r.top > line.box!.bottom - r.height * .3) line = null;
    if (space && line == null) continue;
    if (line == null) lines.add(line = _Line());
    line.add(space ? ' ' : c, space ? null : r);
  }
  for (final l in lines) {
    l.trim();
  }
  lines.removeWhere((l) => l.text.isEmpty || l.box == null || l.box!.isEmpty);
  if (lines.isEmpty) return const [];
  final sizes = <double>[for (final l in lines) for (var i = 0; i < l.text.length; i += 10) l.size]..sort();
  final usual = sizes[sizes.length ~/ 2];

  final out = <List<_Line>>[];
  for (final l in lines) {
    final p = out.lastOrNull, q = p?.last;
    if (p == null || q == null || !_goesOn(p, q, l)) {
      out.add([l]);
    } else {
      p.add(l);
    }
  }
  return [
    for (final p in out)
      () {
        final b = StringBuffer(), letters = <Rect?>[];
        for (final (i, l) in p.indexed) {
          b.write(l.text);
          letters.addAll(l.at);
          if (i < p.length - 1 && !l.broken) {
            b.write(' ');
            letters.add(null);
          }
        }
        final words = b.toString(), big = p.map((l) => l.size).reduce((a, b) => a > b ? a : b) / usual;
        final kind = big > 1.6 && words.length < 160 ? BlockKind.heading : big > 1.18 && words.length < 200 ? BlockKind.subheading : big < .8 ? BlockKind.small : _bullet.hasMatch(words) ? BlockKind.item : BlockKind.text;
        return (kind: kind, text: words, letters: letters);
      }(),
  ];
}

final _ends = RegExp('[.!?:…][)\\]"\u201d\u2019]*\$');
final _bullet = RegExp(r'^(?:[•▪‣◦●■□–-]|\(?\d{1,3}[.)]|\(?[a-z][.)])\s');

bool _goesOn(List<_Line> p, _Line q, _Line l) {
  if ((q.size - l.size).abs() > .15 * (q.size > l.size ? q.size : l.size) || _bullet.hasMatch(l.text) || q.shouts != l.shouts && l.text.length > 3 && p.every((x) => x.shouts)) return false;
  final a = q.box!, b = l.box!, gap = b.top - a.bottom, unit = q.size, ended = _ends.hasMatch(q.text);
  if (b.top < a.top - unit || b.left > a.right || b.right < a.left) return !ended && b.width > unit * 4; // the next column
  if (gap > unit * 1.1 && !(p.length > 1 && gap <= p[1].box!.top - p[0].box!.bottom + unit * .25)) return false;
  // Its first line is set in, or the last one stopped short.
  final left = p.length > 1 ? p[1].box!.left : a.left, right = p.map((x) => x.box!.right).reduce((x, y) => x > y ? x : y);
  if (b.left > left + unit * .8 && !_bullet.hasMatch(p.first.text) && p.length > 1) return false;
  if (ended && a.right < (b.right > right ? b.right : right) - (b.right - b.left) * .25) return false;
  return !(ended && b.left > a.left + unit * .8 && !_bullet.hasMatch(p.first.text));
}

class _Line {
  final _b = StringBuffer();

  // Only put together when it's asked for: not for every letter.
  String? _text = '';
  String get text => _text ??= _b.toString();
  final at = <Rect?>[];
  Rect? box;
  bool broken = false, _space = false;
  double size = 0;
  final _tall = <double>[];

  /// All in capitals, as a heading can be.
  bool get shouts => RegExp(r'\p{L}{2}', unicode: true).hasMatch(text) && text == text.toUpperCase() && text != text.toLowerCase();

  /// Whether its last sign is a hyphen, which then stays.
  bool get hyphen => text.endsWith('-');

  void add(String c, Rect? r) {
    _b.write(c);
    _text = null;
    _space = c == ' ';
    at.add(r);
    if (r == null || r.isEmpty) return;
    box = box?.expandToInclude(r) ?? r;
    _tall.add(r.height);
  }

  void trim() {
    final t = text.trimRight();
    at.length = t.length;
    _text = t;
    _tall.sort();
    // Capitals and long letters say how big the writing is.
    if (_tall.isNotEmpty) size = _tall[(_tall.length * .85).floor().clamp(0, _tall.length - 1)];
    if (hyphen) broken = true;
  }
}
