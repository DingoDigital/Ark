import 'dart:typed_data';

import '../ark.dart';
import '../asked.dart';
import '../reader/quote.dart';
import '../reading.dart' show paints;
import '../rich.dart';
import '../scripture.dart';

/// A note or a study on its way out of Ark: the words, how they look, and what
/// stands between them, for whichever kind of file it becomes.
class Given {
  const Given(this.title, this.lines, {this.about = const []});
  final String title;

  /// Small lines under the title, such as where a note belongs.
  final List<String> about;
  final List<GLine> lines;
}

class GLine {
  const GLine(this.bits, {this.head = 0, this.list = '', this.n = 0, this.indent = 0, this.quote = false, this.align = 'left', this.part, this.beside = const []});
  final List<Bit> bits;

  /// 0, or 1 to 3.
  final int head;

  /// '', bullet, ordered, checked or unchecked; [n] is the number it has.
  final String list;
  final int n, indent;
  final bool quote;
  final String align;

  /// What stands here instead of words.
  final GPart? part;

  /// What lies free, and belongs to this paragraph.
  final List<Beside> beside;
  String get words => bits.map((b) => b.text).join();
}

/// Words that all look the same.
class Bit {
  const Bit(this.text, {this.bold = false, this.italic = false, this.under = false, this.strike = false, this.ink, this.paint, this.size = 1, this.link, this.bubble = false});
  final String text;
  final bool bold, italic, under, strike;

  /// Colours, as RRGGBB.
  final String? ink, paint;
  final double size;
  final String? link;

  /// A scripture that stands on its own.
  final bool bubble;
}

class Beside {
  const Beside(this.part, this.x, this.y, this.w);
  final GPart part;

  /// See [Placed].
  final double x, y;
  final double? w;
}

sealed class GPart {
  const GPart();
}

class GPicture extends GPart {
  const GPicture(this.file, this.bytes, this.w, this.h, this.share, this.caption);
  final String file;
  final Uint8List bytes;
  final double w, h;

  /// How much of the width it has.
  final double share;
  final String caption;
  bool get png => bytes.length > 3 && bytes[0] == 0x89 && bytes[1] == 0x50;
  String get kind => png ? 'png' : 'jpeg';
}

class GTable extends GPart {
  const GTable(this.rows, this.head);
  final List<List<String>> rows;
  final bool head;
}

/// A bubble, or the name of a study or recording.
class GWords extends GPart {
  const GWords(this.bit);
  final Bit bit;
}

/// Where jw.org, or JW Library where it's installed, shows a scripture.
String? pageOf(Object to) {
  String three(int n) => '$n'.padLeft(3, '0');
  const at = 'https://www.jw.org/finder?srcid=share&wtlocale=E&';
  return switch (to) {
    final Cite c when c.verses.isNotEmpty => '${at}bible=${'${c.book}'.padLeft(2, '0')}${three(c.chapter)}${three(c.first)}',
    PubCite(:final int document) when document > 0 => '${at}docid=$document',
    _ => null,
  };
}

String? _hex(Object? v) => v is String && RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(v) ? v.substring(1).toUpperCase() : null;

/// [rich] as it goes out. [link] says where a study, sticky note or recording
/// is found; without it those stay behind: they're notes to oneself.
Future<Given> give(Ark ark, String title, Rich rich, {List<String> about = const [], (String, String)? Function(Part)? link}) async {
  Future<GPart?> part(Part p) async {
    switch (p) {
      case Picture():
        try {
          return GPicture(p.file, await ark.picture(p.file), p.w, p.h, const {'small': .34, 'half': .62}[p.size] ?? 1, p.caption);
        } catch (_) {
          // Not come from the other device yet.
          return GWords(Bit(p.caption.isEmpty ? '(A picture that isn\'t on this device yet)' : p.caption, italic: true));
        }
      case TablePart():
        return GTable(p.rows, p.head);
      case Bubble():
        return GWords(Bit(p.name, bold: true, link: pageOf(p.to), bubble: true));
      case ScrollPart() || ClipPart() || Pin() || NotePart():
        final to = link?.call(p);
        return to == null ? null : GWords(Bit(to.$1, link: to.$2, under: true));
      case Newfangled():
        return null;
      case Placed():
        return part(p.part);
    }
  }

  final out = <GLine>[];
  final numbers = Numbers();
  for (final l in rich.lines) {
    final n = numbers.next(l.block);
    if (l.part case final p?) {
      final g = await part(p);
      if (g is GWords) {
        out.add(GLine([g.bit]));
      } else if (g != null) {
        out.add(GLine(const [], part: g));
      }
      continue;
    }
    final bits = <Bit>[], beside = <Beside>[], cites = ark.refs(l.words);
    var at = 0;
    for (final p in l.pieces) {
      if (p.part case Placed(:final x, :final y, :final w, part: final inner)) {
        if (await part(inner) case final g?) beside.add(Beside(g, x, y, w));
        continue;
      }
      if (p.part case final b?) {
        if (await part(b) case GWords(:final bit)) bits.add(bit);
        at += p.text.length;
        continue;
      }
      final s = p.style, end = at + p.text.length;
      for (var i = at; i < end;) {
        final c = cites.where((c) => c.end > i && c.start < end).firstOrNull, to = c == null ? end : c.start > i ? c.start : c.end < end ? c.end : end;
        bits.add(Bit(
          p.text.substring(i - at, to - at),
          bold: s['bold'] == true, italic: s['italic'] == true, under: s['underline'] == true, strike: s['strike'] == true, //
          ink: _hex(s['color']), paint: paints.contains('${s['background']}'.toUpperCase()) ? _pale('${s['background']}'.toUpperCase()) : _hex(s['background']),
          size: const {'small': .82, 'large': 1.25, 'huge': 1.6}[s['size']] ?? 1,
          link: c == null || c.start > i ? (s['link'] is String && RegExp('^https?://').hasMatch(s['link']! as String) ? s['link']! as String : null) : pageOf(c.to),
        ));
        i = to;
      }
      at = end;
    }
    if (Ask.isAsk(l.block['list'])) bits.insert(0, const Bit('?  ', bold: true));
    out.add(GLine(bits,
        head: (l.block['header'] as int? ?? 0).clamp(0, 3), list: Ask.isAsk(l.block['list']) ? '' : l.block['list'] as String? ?? '', n: n, indent: (l.block['indent'] as int? ?? 0).clamp(0, 8), quote: l.block['blockquote'] == true, //
        align: const {'center', 'right', 'justify'}.contains(l.block['align']) ? l.block['align']! as String : 'left', beside: beside));
  }
  while (out.isNotEmpty && out.last.part == null && out.last.beside.isEmpty && out.last.words.trim().isEmpty) {
    out.removeLast();
  }
  return Given(title, out, about: about);
}

/// The marker as it looks on paper: half as strong.
String _pale(String hex) => [for (var i = 1; i < 7; i += 2) ((int.parse(hex.substring(i, i + 2), radix: 16) + 255) ~/ 2).toRadixString(16).padLeft(2, '0')].join().toUpperCase();

/// A name a file can have on any device.
String fileName(String name, {int most = 80}) {
  var s = name.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.length > most) s = String.fromCharCodes(s.runes.take(most)).trim();
  s = s.replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
  if (RegExp(r'^(con|prn|aux|nul|com\d|lpt\d)$', caseSensitive: false).hasMatch(s)) s = '${s}_';
  return s.isEmpty ? 'No title' : s;
}
