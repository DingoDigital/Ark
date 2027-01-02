import 'dart:convert';
import 'dart:io' show zlib;
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;

import 'font.dart';
import 'given.dart';

/// A PDF of [g], on A4. [scale] makes all the letters larger. The words flow
/// around what lies free, as they do in Ark.
Future<Uint8List> asPdf(Given g, {double scale = 1}) async {
  final fonts = [for (final f in const ['GentiumBookPlus-Regular', 'GentiumBookPlus-Bold', 'GentiumBookPlus-Italic', 'NotoSans-Regular']) (await rootBundle.load('fonts/$f.ttf')).buffer.asUint8List()];
  return Isolate.run(() => pdfOf(g, fonts, scale));
}

Uint8List pdfOf(Given g, List<Uint8List> fonts, double scale) => (_Paper(g, [for (final f in fonts) Font(f)], scale)..run()).file();

const _w = 595.28, _h = 841.89, _edge = 62.0, _wide = _w - _edge * 2, _low = _h - _edge;

/// Something between two gaps: letters that all look the same.
class _Word {
  _Word(this.bit, this.text, this.size, this.runs, this.width, this.gap);
  final Bit bit;
  final String text;
  final double size;

  /// Which font, and the letters.
  final List<(int, List<int>)> runs;
  final double width;

  /// The space after it; [tied] if none is there, so the line can't end here.
  double gap;
  bool tied = false, ends = false;
}

class _Paper {
  _Paper(this.g, this.fonts, this.scale);
  final Given g;
  final List<Font> fonts;
  final double scale;
  final pages = <(StringBuffer, List<(Rect4, String)>)>[];
  late StringBuffer page;

  /// What the words on this page go around.
  final around = <Rect4>[];
  double y = _edge;
  double get size => 12.5 * scale;
  static const spacing = 1.42;

  void _turn() {
    pages.add((page = StringBuffer(), []));
    around.clear();
    y = _edge;
  }

  static String _n(double v) => v.toStringAsFixed(2);
  static String _rgb(String hex) => [for (var i = 0; i < 6; i += 2) (int.parse(hex.substring(i, i + 2), radix: 16) / 255).toStringAsFixed(3)].join(' ');

  void run() {
    _turn();
    if (g.title.isNotEmpty) {
      _lines([Bit(g.title, bold: true)], size * 1.75, height: 1.25);
      y += size * .5;
    }
    for (final a in g.about) {
      _lines([Bit(a, ink: '6E6880')], size * .85);
    }
    if (g.about.isNotEmpty) y += size * .6;
    for (final l in g.lines) {
      _line(l);
    }
    if (pages.length < 2) return;
    for (final (i, p) in pages.indexed) {
      page = p.$1;
      final all = _words([Bit('${i + 1} / ${pages.length}', ink: '6E6880')], size * .75), w = all.fold(0.0, (n, x) => n + x.width + x.gap);
      _write(all, (_w - w) / 2, _h - _edge / 2, 0);
    }
  }

  void _line(GLine l) {
    if (l.part case final p?) {
      // What fills the line stands below whatever lies free.
      for (final r in around) {
        if (r.bottom > y) y = r.bottom;
      }
      _part(p, _edge, _wide);
      return;
    }
    final big = switch (l.head) { 1 => 1.5, 2 => 1.28, 3 => 1.12, _ => 1.0 } * size, line = size * spacing;
    if (l.head > 0) {
      y += size * .7;
      // A heading isn't left alone at the foot of a page.
      if (y + big * 1.3 + line * 2 > _low) _turn();
    }
    // With what lies free, a paragraph begins where that still fits.
    final free = [for (final b in l.beside) if (!_over(b)) (b, _wide * (b.w ?? _own(b.part)), _tall(b.part, _wide * (b.w ?? _own(b.part))))];
    // What is taller than a page can't lie free on it.
    for (final b in l.beside) {
      if (_over(b)) _part(b.part, _edge, _wide);
    }
    if (y > _edge && free.any((f) => y + f.$1.y * line + f.$3 > _low)) _turn();
    for (final (b, w, h) in free) {
      final x = _edge + min(b.x * _wide, _wide - w), top = max(_edge, min(y + b.y * line, _low - h)), was = y;
      y = top;
      _part(b.part, x, w, free: true);
      y = was;
      around.add(Rect4(x - size * .7, top - size * .25, x + w + size * .7, top + h + size * .35));
    }
    final listed = l.list.isNotEmpty, left = _edge + size * 1.5 * l.indent + (listed ? size * 1.5 : l.quote ? size : 0);
    final ink = l.list == 'checked' ? '6E6880' : null;
    void Function(double x, double base)? sign;
    if (listed) {
      sign = (x, base) {
        final at = x - size * 1.5;
        switch (l.list) {
          case 'ordered':
            _write(_words([Bit('${l.n}.', bold: true, ink: '68519A')], size), at, base, 0);
          case 'bullet':
            l.indent % 3 == 2 ? page.writeln('${_rgb('68519A')} rg ${_n(at + size * .22)} ${_n(_h - base + size * .15)} ${_n(size * .26)} ${_n(size * .26)} re f') : _dot(at + size * .35, base - size * .28, size * .16, l.indent % 3 == 0);
          default:
            _dot(at + size * .45, base - size * .3, size * .36, l.list == 'checked');
        }
      };
    }
    final from = (pages.length, y);
    _lines([for (final b in l.bits) ink == null ? b : Bit(b.text, bold: b.bold, italic: b.italic, under: b.under, strike: true, ink: ink, paint: b.paint, size: b.size, link: b.link, bubble: b.bubble)], big, left: left, height: l.head > 0 ? 1.3 : spacing, align: l.align, bold: l.head > 0, sign: sign);
    if (l.quote) {
      final start = from.$1 == pages.length ? from.$2 : _edge;
      page.writeln('${_rgb('B9A9DC')} rg ${_n(left - size * .9)} ${_n(_h - y)} ${_n(size * .2)} ${_n(y - start)} re f');
    }
    y += l.head > 0 ? size * .15 : size * .1;
  }

  bool _over(Beside b) => b.part is GTable && _tall(b.part, _wide * (b.w ?? _own(b.part))) > _low - _edge;

  /// How wide something is that has no width of its own.
  double _own(GPart p) => switch (p) {
        GPicture(:final share) => share,
        GTable() => .5,
        GWords(:final bit) => min(1, (_words([bit], size).fold(0.0, (n, w) => n + w.width + w.gap) + size * 1.4) / _wide),
      };
  double _tall(GPart p, double w) => switch (p) {
        GPicture() => w * p.h / p.w + (p.caption.isEmpty ? 0 : size * (.3 + 1.05 * _caption(p, w).length)),
        GTable() => _rows(p, w).fold(0.0, (n, r) => n + r.$2),
        GWords() => size * 1.9,
      };

  void _part(GPart p, double x, double w, {bool free = false}) {
    switch (p) {
      case GPicture():
        var wide = free ? w : min(w * p.share, p.w * .75 * scale), tall = wide * p.h / p.w;
        final most = (_low - _edge) * .9;
        if (tall > most) (wide, tall) = (wide * most / tall, most);
        if (!free) {
          y += size * .5;
          if (y + tall + (p.caption.isEmpty ? 0 : size * (.4 + 1.05 * _caption(p, max(wide, size * 9)).length)) > _low) _turn();
        }
        final n = _pictures.putIfAbsent(p.file, () => (_pictures.length + 1, p)).$1;
        page.writeln('q ${_n(wide)} 0 0 ${_n(tall)} ${_n(x)} ${_n(_h - y - tall)} cm /P$n Do Q');
        y += tall;
        if (p.caption.isNotEmpty) {
          for (final line in _caption(p, max(wide, size * 9))) {
            _write(line, x, y + size * 1.05, 0);
            y += size * 1.05;
          }
          y += size * .3;
        }
        if (!free) y += size * .5;
      case GTable():
        final cols = p.rows.first.length, each = w / cols;
        if (!free) y += size * .4;
        for (final (i, (cells, tall)) in _rows(p, w).indexed) {
          if (!free && tall > _low - _edge) {
            _long(cells, x, each, size);
            continue;
          }
          if (!free && y > _edge && y + tall > _low) _turn();
          if (i == 0 && p.head) page.writeln('${_rgb('EFEAF8')} rg ${_n(x)} ${_n(_h - y - tall)} ${_n(w)} ${_n(tall)} re f');
          page.writeln('${_rgb('BBB5C9')} RG .6 w');
          for (final (c, lines) in cells.indexed) {
            page.writeln('${_n(x + c * each)} ${_n(_h - y - tall)} ${_n(each)} ${_n(tall)} re S');
            for (final (k, line) in lines.indexed) {
              _write(line, x + c * each + size * .4, y + size * (1.2 + k * 1.25), 0);
            }
          }
          y += tall;
        }
        if (!free) y += size * .6;
      case GWords():
        final words = _cut(_words([p.bit], size), w - size * 1.2);
        if (!p.bit.bubble) _round(x, y, w, size * 1.7);
        _write(words, x + size * (p.bit.bubble ? .25 : .7), y + size * 1.2, 0);
        y += size * 1.9;
    }
  }

  List<List<_Word>> _caption(GPicture p, double w) => _broken(_words([Bit(p.caption, italic: true, ink: '6E6880')], size * .82), w);

  /// A row that is taller than a page goes on over the next ones.
  void _long(List<List<List<_Word>>> cells, double x, double each, double size) {
    final most = cells.fold(0, (n, c) => max(n, c.length));
    for (var from = 0; from < most;) {
      var n = (_low - y - size * .6) ~/ (size * 1.25);
      if (n < min(3, most - from)) {
        _turn();
        n = (_low - y - size * .6) ~/ (size * 1.25);
      }
      n = min(n, most - from);
      final tall = n * size * 1.25 + size * .6;
      page.writeln('${_rgb('BBB5C9')} RG .6 w');
      for (final (c, lines) in cells.indexed) {
        page.writeln('${_n(x + c * each)} ${_n(_h - y - tall)} ${_n(each)} ${_n(tall)} re S');
        for (final (k, line) in lines.skip(from).take(n).indexed) {
          _write(line, x + c * each + size * .4, y + size * (1.2 + k * 1.25), 0);
        }
      }
      y += tall;
      from += n;
    }
  }

  /// The rows of a table: the lines in each cell, and how high it is.
  List<(List<List<List<_Word>>>, double)> _rows(GTable t, double w) {
    final each = w / t.rows.first.length - size * .8;
    return [
      for (final (i, r) in t.rows.indexed)
        () {
          final cells = [for (final c in r) [for (final part in c.split('\n')) ..._broken(_words([Bit(part, bold: i == 0 && t.head)], size * .92), each)]];
          return (cells, cells.fold(1, (n, c) => max(n, c.length)) * size * 1.25 + size * .6);
        }(),
    ];
  }

  List<List<_Word>> _broken(List<_Word> all, double w) {
    final out = <List<_Word>>[[]];
    var at = 0.0;
    for (final word in all) {
      if (at > 0 && at + word.width > w && !(out.last.lastOrNull?.tied ?? false)) {
        out.add([]);
        at = 0;
      }
      out.last.add(word);
      at += word.width + word.gap;
    }
    return out;
  }

  List<_Word> _cut(List<_Word> all, double w) {
    var at = 0.0;
    return [for (final x in all) if ((at += x.width) <= w + 1) () { at += x.gap; return x; }()];
  }

  int _fontFor(Bit b, int letter, bool bold) {
    final first = bold || b.bold ? 1 : b.italic ? 2 : 0;
    return fonts[first].has(letter) ? first : fonts[0].has(letter) ? 0 : 3;
  }

  List<_Word> _words(List<Bit> bits, double size, {bool bold = false}) {
    final out = <_Word>[];
    for (final b in bits) {
      final s = size * b.size, space = fonts[0].width(32) * s;
      for (final m in RegExp(r'\n|[^ \n]+| +').allMatches(b.bubble ? b.text.replaceAll(' ', '\u00a0') : b.text.replaceAll('\t', '        '))) {
        final t = m[0]!;
        if (t == '\n') {
          out.isEmpty ? out.add(_Word(b, '', s, const [], 0, 0)..ends = true) : out.last.ends = true;
          continue;
        }
        if (t.startsWith(' ')) {
          if (out.isEmpty || out.last.ends) out.add(_Word(b, '', s, const [], 0, 0));
          out.last
            ..gap += space * t.length
            ..tied = false;
          continue;
        }
        final runs = <(int, List<int>)>[];
        var w = 0.0;
        for (final c in t.runes) {
          final f = _fontFor(b, c, bold);
          // Pictures such as smileys aren't in any of the fonts.
          if (!fonts[f].has(c)) continue;
          if (runs.isEmpty || runs.last.$1 != f) runs.add((f, []));
          runs.last.$2.add(c);
          w += fonts[f].width(c) * s;
        }
        out.add(_Word(b, t, s, runs, w + (b.bubble ? s * .9 : 0), 0)..tied = true);
      }
    }
    if (out.isNotEmpty) out.last.tied = false;
    return out;
  }

  /// Where words can stand between [top] and [bottom]: beside what lies free,
  /// if there's room for a line one would want to read.
  List<(double, double)> _room(double left, double top, double bottom) {
    var out = [(left, _w - _edge)];
    for (final r in around) {
      if (r.bottom <= top || r.top >= bottom) continue;
      out = [for (final (a, b) in out) ...r.right <= a || r.left >= b ? [(a, b)] : [(a, r.left), (r.right, b)]];
    }
    final least = min(size * spacing * 4.4, (_w - _edge - left) * .9);
    return [for (final (a, b) in out) if (b - a >= least) (a, b)];
  }

  void _lines(List<Bit> bits, double size, {double left = _edge, double height = spacing, String align = 'left', bool bold = false, void Function(double x, double base)? sign}) {
    final all = _words(bits, size, bold: bold);
    if (all.isEmpty) all.add(_Word(const Bit(''), '', size, const [], 0, 0));
    for (var i = 0; i < all.length;) {
      var tall = size * height;
      final most = all.skip(i).take(24).fold(size, (n, w) => max(n, w.size));
      if (most > size) tall = most * height;
      if (y + tall > _low) _turn();
      final room = _room(left, y, y + tall);
      if (room.isEmpty) {
        // Down to where the next free piece ends.
        y = around.where((r) => r.bottom > y).map((r) => r.bottom).reduce(min);
        continue;
      }
      final base = y + tall * .5 + size * .34;
      for (final (from, to) in room) {
        if (i >= all.length) break;
        final line = <_Word>[];
        var at = 0.0, end = false;
        while (i < all.length && !end) {
          // Words that hang together, such as "bold" and its comma, stay so.
          var j = i, w = 0.0;
          do {
            w += all[j].width;
          } while (all[j].tied && !all[j].ends && ++j < all.length);
          j = min(j, all.length - 1);
          if (at > 0 && at + w > to - from) break;
          if (w > to - from) {
            // Longer than the line: cut where it's full.
            _split(all, i, to - from);
            j = i;
          }
          for (; i <= j; i++) {
            line.add(all[i]);
            at += all[i].width + all[i].gap;
            end = all[i].ends;
          }
        }
        if (line.isEmpty) continue;
        final wide = at - line.last.gap, spare = to - from - wide, gaps = line.take(line.length - 1).where((w) => w.gap > 0).length;
        if (sign != null) sign(from, base);
        sign = null;
        _write(line, from + switch (align) { 'center' => spare / 2, 'right' => spare, _ => 0 }, base, align == 'justify' && i < all.length && !end && gaps > 0 ? spare / gaps : 0);
        if (end) break;
      }
      y += tall;
    }
  }

  void _split(List<_Word> all, int i, double most) {
    final w = all[i], runes = w.text.runes.toList();
    if (runes.length < 2 || w.width <= most) return;
    var n = 0, at = 0.0;
    while (n < runes.length - 1) {
      final f = fonts[_fontFor(w.bit, runes[n], false)], next = f.width(runes[n]) * w.size;
      if (at + next > most && n > 0) break;
      at += next;
      n++;
    }
    _Word part(List<int> r) => _words([Bit(String.fromCharCodes(r).replaceAll(' ', '\u00a0'), bold: w.bit.bold, italic: w.bit.italic, under: w.bit.under, ink: w.bit.ink, paint: w.bit.paint, link: w.bit.link)], w.size).first..tied = false;
    all.replaceRange(i, i + 1, [part(runes.sublist(0, n)), part(runes.sublist(n))..gap = w.gap..tied = w.tied..ends = w.ends]);
  }

  void _write(List<_Word> line, double x, double base, double more) {
    for (final (i, w) in line.indexed) {
      final b = w.bit, gap = w.gap + (w.gap > 0 ? more : 0), on = i + 1 < line.length && identical(line[i + 1].bit, b) ? gap : 0.0, ink = b.ink ?? (b.link != null ? '68519A' : '221E2E');
      if (b.paint != null) page.writeln('${_rgb(b.paint!)} rg ${_n(x)} ${_n(_h - base - w.size * .24)} ${_n(w.width + on)} ${_n(w.size * 1.12)} re f');
      if (b.bubble) _round(x, base - w.size * 1.05, w.width, w.size * 1.45);
      page.writeln('${_rgb(ink)} rg');
      var at = x + (b.bubble ? w.size * .45 : 0);
      for (final (f, letters) in w.runs) {
        final hex = StringBuffer();
        for (final c in letters) {
          hex.write(fonts[f].glyph(c).toRadixString(16).padLeft(4, '0'));
        }
        // There's no bold and italic in one: the slant is added.
        final slant = f == 1 && b.italic || f == 3 && b.italic ? '.2' : '0';
        page.writeln('BT /F$f ${_n(w.size)} Tf 1 0 $slant 1 ${_n(at)} ${_n(_h - base)} Tm <$hex> Tj ET');
        at += letters.fold(0.0, (n, c) => n + fonts[f].width(c) * w.size);
      }
      void rule(double up) => page.writeln('${_n(x)} ${_n(_h - base + up)} ${_n(w.width + on)} ${_n(w.size * .055)} re f');
      if (b.under || b.link != null && !b.bubble) rule(-w.size * .14);
      if (b.strike) rule(w.size * .24);
      if (b.link != null && b.link!.startsWith('http')) pages[pages.indexWhere((p) => identical(p.$1, page))].$2.add((Rect4(x, base - w.size, x + w.width + on, base + w.size * .3), b.link!));
      x += w.width + gap;
    }
  }

  void _dot(double x, double y, double r, bool full) {
    final k = r * .5523, c = _h - y;
    page.writeln('${_rgb('68519A')} ${full ? 'rg' : 'RG 1 w'} ${_n(x + r)} ${_n(c)} m ${_n(x + r)} ${_n(c + k)} ${_n(x + k)} ${_n(c + r)} ${_n(x)} ${_n(c + r)} c ${_n(x - k)} ${_n(c + r)} ${_n(x - r)} ${_n(c + k)} ${_n(x - r)} ${_n(c)} c '
        '${_n(x - r)} ${_n(c - k)} ${_n(x - k)} ${_n(c - r)} ${_n(x)} ${_n(c - r)} c ${_n(x + k)} ${_n(c - r)} ${_n(x + r)} ${_n(c - k)} ${_n(x + r)} ${_n(c)} c ${full ? 'f' : 's'}');
    if (full && r > size * .3) page.writeln('1 1 1 RG ${_n(r * .22)} w ${_n(x - r * .45)} ${_n(c)} m ${_n(x - r * .1)} ${_n(c - r * .38)} l ${_n(x + r * .5)} ${_n(c + r * .38)} l S');
  }

  void _round(double x, double top, double w, double h) {
    final r = h / 2, k = r * .5523, a = _h - top - h, b = _h - top;
    page.writeln('${_rgb('EFEAF8')} rg ${_rgb('B9A9DC')} RG .7 w ${_n(x + r)} ${_n(a)} m ${_n(x + w - r)} ${_n(a)} l ${_n(x + w - r + k)} ${_n(a)} ${_n(x + w)} ${_n(a + r - k)} ${_n(x + w)} ${_n(a + r)} c ${_n(x + w)} ${_n(a + r + k)} ${_n(x + w - r + k)} ${_n(b)} ${_n(x + w - r)} ${_n(b)} c '
        '${_n(x + r)} ${_n(b)} l ${_n(x + r - k)} ${_n(b)} ${_n(x)} ${_n(a + r + k)} ${_n(x)} ${_n(a + r)} c ${_n(x)} ${_n(a + r - k)} ${_n(x + r - k)} ${_n(a)} ${_n(x + r)} ${_n(a)} c b');
  }

  // The file itself.

  final _pictures = <String, (int, GPicture)>{};
  final _out = BytesBuilder(), _places = <int>[];
  int _put(String about, [List<int>? stream]) {
    _places.add(_out.length);
    _out.add(latin1.encode('${_places.length} 0 obj\n'));
    if (stream == null) {
      _out.add(latin1.encode('$about\nendobj\n'));
    } else {
      _out
        ..add(latin1.encode('${about.substring(0, about.length - 2)} /Length ${stream.length} >>\nstream\n'))
        ..add(stream)
        ..add(latin1.encode('\nendstream\nendobj\n'));
    }
    return _places.length;
  }

  static String _text(String s) => '<feff${s.codeUnits.map((c) => c.toRadixString(16).padLeft(4, '0')).join()}>';

  int _picture(GPicture p) {
    if (!p.png) {
      // How many colours it has stands in its frame.
      var colours = 3;
      for (var i = 2; i + 9 < p.bytes.length && p.bytes[i] == 0xff;) {
        final m = p.bytes[i + 1];
        if (m >= 0xc0 && m <= 0xc3) {
          colours = p.bytes[i + 9];
          break;
        }
        i += 2 + (p.bytes[i + 2] << 8 | p.bytes[i + 3]);
      }
      return _put('<< /Type /XObject /Subtype /Image /Width ${p.w.round()} /Height ${p.h.round()} /ColorSpace /${colours == 1 ? 'DeviceGray' : 'DeviceRGB'} /BitsPerComponent 8 /Filter /DCTDecode >>', p.bytes);
    }
    final i = img.decodePng(p.bytes)!.convert(numChannels: 4), raw = i.toUint8List(), rgb = Uint8List(i.width * i.height * 3);
    for (var a = 0, b = 0; a < raw.length; a += 4, b += 3) {
      for (var k = 0; k < 3; k++) {
        rgb[b + k] = 255 - (255 - raw[a + k]) * raw[a + 3] ~/ 255; // on white
      }
    }
    return _put('<< /Type /XObject /Subtype /Image /Width ${i.width} /Height ${i.height} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode >>', zlib.encode(rgb));
  }

  Uint8List file() {
    _out.add([...latin1.encode('%PDF-1.7\n%'), 0xe2, 0xe3, 0xcf, 0xd3, 10]);
    final named = <String>[], shown = <String>[];
    for (final (i, f) in fonts.indexed) {
      if (f.used.isEmpty) continue;
      final small = f.small(), data = _put('<< /Filter /FlateDecode /Length1 ${small.length} >>', zlib.encode(small)), name = 'ARKARK+${const ['Gentium', 'GentiumBold', 'GentiumItalic', 'Noto'][i]}';
      final about = _put('<< /Type /FontDescriptor /FontName /$name /Flags 4 /FontBBox [${f.box.join(' ')}] /ItalicAngle 0 /Ascent ${(f.ascent * 1000).round()} /Descent ${(f.descent * 1000).round()} /CapHeight 700 /StemV 80 /FontFile2 $data 0 R >>');
      final cid = _put('<< /Type /Font /Subtype /CIDFontType2 /BaseFont /$name /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> /FontDescriptor $about 0 R /CIDToGIDMap /Identity /W [${f.widths}] >>');
      final all = f.used.entries.where((e) => e.key != 0).toList(), map = StringBuffer('/CIDInit /ProcSet findresource begin 12 dict begin begincmap /CMapName /Ark def /CMapType 2 def 1 begincodespacerange <0000> <ffff> endcodespacerange\n');
      for (var k = 0; k < all.length; k += 100) {
        final part = all.skip(k).take(100).toList();
        map.writeln('${part.length} beginbfchar');
        for (final e in part) {
          map.writeln('<${e.key.toRadixString(16).padLeft(4, '0')}> <${String.fromCharCode(e.value).codeUnits.map((c) => c.toRadixString(16).padLeft(4, '0')).join()}>');
        }
        map.writeln('endbfchar');
      }
      map.write('endcmap CMapName currentdict /CMap defineresource pop end end');
      final words = _put('<< /Filter /FlateDecode >>', zlib.encode(latin1.encode('$map')));
      named.add('/F$i ${_put('<< /Type /Font /Subtype /Type0 /BaseFont /$name /Encoding /Identity-H /DescendantFonts [$cid 0 R] /ToUnicode $words 0 R >>')} 0 R');
    }
    for (final (n, p) in _pictures.values) {
      shown.add('/P$n ${_picture(p)} 0 R');
    }
    final has = _put('<< /Font << ${named.join(' ')} >> /XObject << ${shown.join(' ')} >> >>'), kids = <int>[], root = _places.length + pages.length * 2 + 1;
    for (final (content, links) in pages) {
      final words = _put('<< /Filter /FlateDecode >>', zlib.encode(latin1.encode('$content')));
      final notes = [for (final (r, to) in links) '<< /Type /Annot /Subtype /Link /Border [0 0 0] /Rect [${_n(r.left)} ${_n(_h - r.bottom)} ${_n(r.right)} ${_n(_h - r.top)}] /A << /S /URI /URI (${to.replaceAllMapped(RegExp(r'[\\()]'), (m) => '\\${m[0]}').replaceAll(RegExp(r'[^\x20-\x7e]'), '')}) >> >>'];
      kids.add(_put('<< /Type /Page /Parent $root 0 R /MediaBox [0 0 $_w $_h] /Resources $has 0 R /Contents $words 0 R${notes.isEmpty ? '' : ' /Annots [${notes.join(' ')}]'} >>'));
    }
    _put('<< /Type /Pages /Count ${kids.length} /Kids [${kids.map((k) => '$k 0 R').join(' ')}] >>');
    final top = _put('<< /Type /Catalog /Pages $root 0 R >>'), about = _put('<< /Title ${_text(g.title)} /Producer (Ark) >>'), start = _out.length;
    _out.add(latin1.encode('xref\n0 ${_places.length + 1}\n0000000000 65535 f \n${_places.map((p) => '${'$p'.padLeft(10, '0')} 00000 n \n').join()}trailer\n<< /Size ${_places.length + 1} /Root $top 0 R /Info $about 0 R >>\nstartxref\n$start\n%%EOF\n'));
    return _out.takeBytes();
  }
}

class Rect4 {
  const Rect4(this.left, this.top, this.right, this.bottom);
  final double left, top, right, bottom;
}
