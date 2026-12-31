import 'dart:typed_data';

/// A TrueType font, as far as a PDF needs it: how wide the letters are, and a
/// smaller copy with only those that were used.
class Font {
  Font(this.bytes) : _d = ByteData.sublistView(bytes) {
    for (var i = 0; i < _d.getUint16(4); i++) {
      final at = 12 + i * 16;
      _tables[String.fromCharCodes(bytes, at, at + 4)] = (_d.getUint32(at + 8), _d.getUint32(at + 12));
    }
    final head = _tables['head']!.$1, hhea = _tables['hhea']!.$1;
    _unit = _d.getUint16(head + 18);
    _long = _d.getInt16(head + 50) == 1;
    ascent = _d.getInt16(hhea + 4) / _unit;
    descent = _d.getInt16(hhea + 6) / _unit;
    box = [for (var i = 0; i < 4; i++) _d.getInt16(head + 36 + i * 2) * 1000 ~/ _unit];
    _wide = _d.getUint16(hhea + 34);
    _count = _d.getUint16(_tables['maxp']!.$1 + 4);
    _readMap();
  }
  final Uint8List bytes;
  final ByteData _d;
  final _tables = <String, (int, int)>{};
  late final int _unit, _wide, _count;
  late final bool _long;
  late final double ascent, descent;
  late final List<int> box;
  final _glyphs = <int, int>{};

  /// The glyphs that were asked for, and the letter each stands for.
  final used = <int, int>{};

  void _readMap() {
    final at = _tables['cmap']!.$1;
    var best = -1, kind = 0;
    for (var i = 0; i < _d.getUint16(at + 2); i++) {
      final sub = at + _d.getUint32(at + 8 + i * 8), f = _d.getUint16(sub);
      if (f == 12 || f == 4 && kind != 12) (best, kind) = (sub, f);
    }
    if (kind == 12) {
      for (var i = 0; i < _d.getUint32(best + 12); i++) {
        final g = best + 16 + i * 12, from = _d.getUint32(g), to = _d.getUint32(g + 4), first = _d.getUint32(g + 8);
        for (var c = from; c <= to; c++) {
          _glyphs[c] = first + c - from;
        }
      }
    } else if (kind == 4) {
      final n = _d.getUint16(best + 6) ~/ 2, ends = best + 14, starts = ends + n * 2 + 2, deltas = starts + n * 2, offsets = deltas + n * 2;
      for (var i = 0; i < n; i++) {
        final from = _d.getUint16(starts + i * 2), to = _d.getUint16(ends + i * 2), delta = _d.getUint16(deltas + i * 2), off = _d.getUint16(offsets + i * 2);
        for (var c = from; c <= to && c != 0xffff; c++) {
          var g = c;
          if (off != 0) {
            g = _d.getUint16(offsets + i * 2 + off + (c - from) * 2);
            if (g == 0) continue;
          }
          _glyphs[c] = (g + delta) & 0xffff;
        }
      }
    }
  }

  bool has(int letter) => (_glyphs[letter] ?? 0) != 0;
  int glyph(int letter) {
    final g = _glyphs[letter] ?? 0;
    used[g] ??= letter;
    return g;
  }

  double _glyphWidth(int g) => _d.getUint16(_tables['hmtx']!.$1 + (g < _wide ? g : _wide - 1) * 4) / _unit;

  /// For letters of one point.
  double width(int letter) => _glyphWidth(_glyphs[letter] ?? 0);

  /// Widths as a PDF lists them.
  String get widths => ([for (final g in used.keys) g]..sort()).map((g) => '$g [${(_glyphWidth(g) * 1000).round()}]').join(' ');

  /// The font again with the shapes of the used letters only. The numbers of
  /// the glyphs stay the same.
  Uint8List small() {
    final loca = _tables['loca']!.$1, glyf = _tables['glyf']!.$1, keep = <int>{0, ...used.keys}, look = [...keep];
    int at(int g) => _long ? _d.getUint32(loca + g * 4) : _d.getUint16(loca + g * 2) * 2;
    // A letter may be put together from others.
    while (look.isNotEmpty) {
      final g = look.removeLast(), from = glyf + at(g);
      if (g >= _count || at(g + 1) == at(g) || _d.getInt16(from) >= 0) continue;
      for (var p = from + 10, flags = 0x20; flags & 0x20 != 0;) {
        flags = _d.getUint16(p);
        final part = _d.getUint16(p + 2);
        if (keep.add(part)) look.add(part);
        p += 4 + (flags & 1 != 0 ? 4 : 2) + (flags & 8 != 0 ? 2 : flags & 0x40 != 0 ? 4 : flags & 0x80 != 0 ? 8 : 0);
      }
    }
    final shapes = BytesBuilder(), places = ByteData((_count + 1) * 4);
    for (var g = 0; g < _count; g++) {
      places.setUint32(g * 4, shapes.length);
      if (keep.contains(g) && at(g + 1) > at(g)) {
        shapes.add(Uint8List.sublistView(bytes, glyf + at(g), glyf + at(g + 1)));
        while (shapes.length % 4 != 0) {
          shapes.addByte(0);
        }
      }
    }
    places.setUint32(_count * 4, shapes.length);
    final out = <String, Uint8List>{
      for (final t in const ['cvt ', 'fpgm', 'glyf', 'head', 'hhea', 'hmtx', 'loca', 'maxp', 'prep'])
        if (_tables[t] case (final int from, final int size)) t: t == 'glyf' ? shapes.takeBytes() : t == 'loca' ? places.buffer.asUint8List() : Uint8List.fromList(Uint8List.sublistView(bytes, from, from + size)),
    };
    ByteData.sublistView(out['head']!).setInt16(50, 1);
    ByteData.sublistView(out['head']!).setUint32(8, 0);
    final head = ByteData(12 + out.length * 16), all = BytesBuilder();
    var search = 1, power = 0;
    while (search * 2 <= out.length) {
      search *= 2;
      power++;
    }
    head
      ..setUint32(0, 0x10000)
      ..setUint16(4, out.length)
      ..setUint16(6, search * 16)
      ..setUint16(8, power)
      ..setUint16(10, (out.length - search) * 16);
    for (final (i, e) in out.entries.indexed) {
      final row = 12 + i * 16, whole = Uint8List((e.value.length + 3) ~/ 4 * 4)..setAll(0, e.value), d = ByteData.sublistView(whole);
      var sum = 0;
      for (var p = 0; p < whole.length; p += 4) {
        sum = (sum + d.getUint32(p)) & 0xffffffff;
      }
      for (var k = 0; k < 4; k++) {
        head.setUint8(row + k, e.key.codeUnitAt(k));
      }
      head
        ..setUint32(row + 4, sum)
        ..setUint32(row + 8, head.lengthInBytes + all.length)
        ..setUint32(row + 12, e.value.length);
      all.add(whole);
    }
    return (BytesBuilder()..add(head.buffer.asUint8List())..add(all.takeBytes())).takeBytes();
  }
}
