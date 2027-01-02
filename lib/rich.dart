import 'dart:convert';
import 'dart:math';

import 'reader/quote.dart';
import 'scripture.dart';

final _odd = RegExp('[\u0000-\u0008\u000b-\u001f\u007f-\u009f\u00ad\u034f\u061c\u180e\u2000-\u200f\u2028-\u202f\u205f-\u206f\ue000-\uf8ff\ufeff\ufff0-\ufffc]');
final _gone = RegExp('[\u0000-\u0008\u000e-\u001f\u007f-\u009f\u00ad\u034f\u061c\u180e\u200b\u200e\u200f\u202a-\u202e\u2060-\u206f\ue000-\uf8ff\ufeff\ufff0-\ufffc]');
// Emoji and some scripts are joined with these; after a Latin letter they do nothing.
final _joins = RegExp('(?<![^\u0000-\u024f])[\u200c\u200d]');

/// The first words, for a list. The signs of a tick list aren't in every font.
String glance(String t) => t.replaceAll(RegExp('[☐☑] '), '').replaceAll('\n', '  ').trim();

/// [t] without what no font can draw: text from JW Library carries invisible
/// signs, which otherwise show as little boxes.
String drawn(String t) => !_odd.hasMatch(t)
    ? t
    : t
        .replaceAll('\r\n', '\n')
        .replaceAll(RegExp('[\r\u000b\u000c\u0085\u2028\u2029]'), '\n')
        .replaceAll(RegExp('[\u202f]'), '\u00a0')
        .replaceAll(RegExp('[\u2000-\u200a\u205f]'), ' ')
        .replaceAll(_gone, '')
        .replaceAll(_joins, '');

/// The formatting Ark keeps beside a note's plain words.
///
/// The plain words are the note: JW Library has them, syncs them and may
/// change them. The rich version is stored next to them, and is only trusted
/// as far as it says the same words. If the words were changed somewhere
/// else, [Rich.on] carries the formatting over to the new words, so nothing
/// has to be decided when a backup comes in, and every device gets the same.
class Rich {
  Rich(this.lines);
  final List<RichLine> lines;

  /// From the editor's own list of operations.
  factory Rich.ops(List<Object?> ops) {
    final lines = <RichLine>[];
    var now = <Piece>[];
    Part? part;
    // A picture, table or scroll always has a line to itself.
    void own() {
      if (part != null) lines.add(RichLine([], const {}, part: part));
      part = null;
    }

    for (final o in ops) {
      if (o is! Map) continue;
      final got = Part.from(o['insert']);
      if (got is Small) {
        own();
        now.add(Piece(got.words, const {}, part: got));
        continue;
      }
      if (got case final Part p) {
        own();
        if (now.isNotEmpty) lines.add(RichLine(now, const {}));
        now = [];
        part = p;
        continue;
      }
      if (o['insert'] is! String) continue;
      final a = {...?(o['attributes'] as Map?)?.cast<String, Object?>()}, parts = drawn(o['insert']! as String).split('\n');
      for (final (i, t) in parts.indexed) {
        if (t.isNotEmpty) {
          own();
          now.add(Piece(t, {for (final e in a.entries) if (!_block.contains(e.key)) e.key: e.value}));
        }
        if (i < parts.length - 1) {
          part != null ? own() : lines.add(RichLine(now, {for (final e in a.entries) if (_block.contains(e.key)) e.key: e.value}));
          now = [];
        }
      }
    }
    own();
    if (now.isNotEmpty || lines.isEmpty) lines.add(RichLine(now, const {}));
    return Rich(lines);
  }

  static const _block = {'header', 'list', 'blockquote', 'code-block', 'align', 'indent', 'direction', 'line-height'};

  static Rich? parse(Object? kept) {
    if (kept is! String || kept.isEmpty) return null;
    try {
      return Rich.ops(jsonDecode(kept) as List);
    } catch (_) {
      return null; // the plain words are always there
    }
  }

  /// Plain words, with "# ", "- " and "[ ] " at the start of a line read as
  /// what they mean when [signs] is on (Ark's first pages were kept so).
  factory Rich.plain(String text, {bool signs = false}) => Rich([
        for (final l in drawn(text).split('\n'))
          if (signs) _signed(l) else RichLine(l.isEmpty ? [] : [Piece(l, const {})], const {}),
      ]);

  static RichLine _signed(String l) {
    final m = RegExp(r'^(#{1,3} |- |\[[ x]\] )').firstMatch(l)?[0] ?? '', pieces = <Piece>[];
    var at = m.length;
    void add(String t, [Map<String, Object?> a = const {}]) => t.isEmpty ? null : pieces.add(Piece(t, a));
    for (final b in RegExp(r'\*\*(.+?)\*\*|\*(.+?)\*').allMatches(l, at)) {
      add(l.substring(at, b.start));
      add(b[1] ?? b[2]!, {b[1] != null ? 'bold' : 'italic': true});
      at = b.end;
    }
    add(l.substring(at));
    return RichLine(pieces, switch (m) { '' => const {}, '- ' => const {'list': 'bullet'}, '[ ] ' => const {'list': 'unchecked'}, '[x] ' => const {'list': 'checked'}, _ => {'header': m.length - 1} });
  }

  /// What the note shows: [kept] if it still says [text], else [kept] with
  /// its formatting carried over to [text].
  static ({Rich rich, bool changed}) on(String text, Object? kept, {bool signs = false}) {
    final r = parse(kept);
    if (r == null) return (rich: Rich.plain(text, signs: signs), changed: false);
    // Before 0.15 lines further in were counted on with the others, and before
    // 0.15.6 dots under a number ended the count: still the same words, so
    // nothing changes by itself.
    if ([Numbers(), Numbers(short: true), Numbers(flat: true, short: true)].any((n) => _same(r._signs(n).join('\n'), text))) return (rich: r, changed: false);
    return (rich: r._carried(text), changed: true);
  }

  static String _tidy(String t) => drawn(t).trimRight();
  static String tidy(String t) => _tidy(t);
  static bool _same(String a, String b) => _tidy(a) == _tidy(b);

  bool get isPlain => lines.every((l) => l.part == null && l.block.isEmpty && l.pieces.every((p) => p.style.isEmpty && p.part == null));

  /// The words JW Library gets.
  String get text => _tidy(_signs(Numbers()).join('\n'));

  List<String> _signs(Numbers numbers) => [for (final l in lines) '${l.sign(numbers.next(l.block))}${l.words}'];

  List<Map<String, Object?>> get ops => [
        for (final l in lines) ...[
          if (l.part case final p?) {'insert': p.op},
          for (final p in l.pieces) p.part != null ? {'insert': p.part!.op} : {'insert': p.text, if (p.style.isNotEmpty) 'attributes': p.style},
          {'insert': '\n', if (l.block.isNotEmpty) 'attributes': l.block},
        ],
      ];
  String get kept => jsonEncode(ops);

  /// Everything in it besides words, wherever it stands.
  Iterable<Part> get parts => [for (final l in lines) ...[?l.part, for (final p in l.pieces) ?p.part]].map((p) => p is Placed ? p.part : p);

  /// What the pieces that lie free on the page say.
  String get laid => [for (final l in lines) for (final p in l.pieces) if (p.part case Placed(:final part)) part.words].join('\n');

  /// The words that are written, without the bubbles between them.
  String get written => [for (final l in lines) l.part?.words ?? [for (final p in l.pieces) if (p.part == null) p.text else ' '].join()].join('\n');

  Rich _carried(String text) {
    final now = _tidy(text).split('\n'), was = _signs(Numbers());
    final out = <RichLine>[], same = _common(was, now);
    var i = 0, j = 0;
    void between(int toI, int toJ) {
      // Lines that differ are paired by likeness, in order; the rest is new.
      while (j < toJ) {
        var best = -1, top = .4;
        for (var k = i; k < toI; k++) {
          final s = _alike(was[k], now[j]);
          if (s > top) (best, top) = (k, s);
        }
        // Written all over again, but it holds something without words: with as
        // many lines as before it's still that one.
        if (best < 0 && toI - i == toJ - j && lines[i].pieces.any((p) => p.part != null && p.text.isEmpty)) best = i;
        if (best >= 0) {
          out.add(_line(lines[best], now[j]));
          i = best + 1;
        } else {
          out.add(_fresh(now[j]));
        }
        j++;
      }
      i = toI;
    }

    for (final (a, b) in same) {
      between(a, b);
      out.add(lines[a]);
      i = a + 1;
      j = b + 1;
    }
    between(was.length, now.length);
    return Rich(out);
  }

  static final _sign = RegExp(r'^(• |- |☐ |☑ |\d{1,3}\. )');

  static RichLine _fresh(String t) {
    final s = _sign.firstMatch(t)?[0];
    return RichLine([if (t.length > (s?.length ?? 0)) Piece(t.substring(s?.length ?? 0), const {})], s == null ? const {} : {'list': _kind(s)});
  }

  static String _kind(String sign) => switch (sign) { '☐ ' => 'unchecked', '☑ ' => 'checked', '• ' || '- ' => 'bullet', _ => 'ordered' };

  /// [was] with its words changed to [text]: letters that stayed keep their
  /// style, and new ones take the style they were typed into.
  static RichLine _line(RichLine was, String text) {
    final listed = was.block.containsKey('list'), s = _sign.firstMatch(text)?[0];
    // A question has no sign among the words, so it isn't gone without one.
    final block = {...was.block}..removeWhere((k, v) => k == 'list' && s == null && v != 'ask' && v != 'asked');
    if (s != null && (listed || was.block.isEmpty)) block['list'] = _kind(s);
    final words = s != null && block.containsKey('list') ? text.substring(s.length) : text;
    final styles = [for (final p in was.pieces) for (var i = 0; i < p.text.length; i++) p.style], old = was.words;
    var head = 0, tail = 0;
    while (head < min(old.length, words.length) && old[head] == words[head]) {
      head++;
    }
    while (tail < min(old.length, words.length) - head && old[old.length - 1 - tail] == words[words.length - 1 - tail]) {
      tail++;
    }
    final keep = <int, int>{for (var i = 0; i < head; i++) i: i, for (var i = 1; i <= tail; i++) words.length - i: old.length - i};
    // In between, whole words that stayed.
    final a = _split(old, head, old.length - tail), b = _split(words, head, words.length - tail);
    for (final (x, y) in _common([for (final w in a) w.$2], [for (final w in b) w.$2])) {
      for (var i = 0; i < a[x].$2.length; i++) {
        keep[b[y].$1 + i] = a[x].$1 + i;
      }
    }
    // What has no words of its own, such as a pin, stays between the same ones.
    final mute = <(int, Piece)>[];
    var at = 0;
    for (final p in was.pieces) {
      if (p.part != null && p.text.isEmpty) mute.add((at, p));
      at += p.text.length;
    }
    final pieces = <Piece>[];
    for (var i = 0; i < words.length; i++) {
      while (mute.isNotEmpty && keep[i] != null && keep[i]! >= mute.first.$1) {
        pieces.add(mute.removeAt(0).$2);
      }
      // New letters are only styled inside a styled stretch, not at its edge.
      var l = i, r = i;
      while (l >= 0 && keep[l] == null) {
        l--;
      }
      while (r < words.length && keep[r] == null) {
        r++;
      }
      final inside = l >= 0 && r < words.length && jsonEncode(styles[keep[l]!]) == jsonEncode(styles[keep[r]!]);
      final style = l >= 0 && (l == i || inside) ? styles[keep[l]!] : const <String, Object?>{};
      if (pieces.isNotEmpty && pieces.last.part == null && jsonEncode(pieces.last.style) == jsonEncode(style)) {
        pieces.last = Piece(pieces.last.text + words[i], pieces.last.style);
      } else {
        pieces.add(Piece(words[i], style));
      }
    }
    return RichLine([...pieces, for (final m in mute) m.$2], block);
  }

  static List<(int, String)> _split(String t, int from, int to) => [
        for (final m in RegExp(r'\s+|[^\s]+').allMatches(t.substring(from, max(from, to)))) (from + m.start, m[0]!),
      ];

  static double _alike(String a, String b) {
    if (a.isEmpty || b.isEmpty) return 0;
    final x = _split(a.toLowerCase(), 0, a.length).where((w) => w.$2.trim().isNotEmpty).map((w) => w.$2).toList();
    final y = _split(b.toLowerCase(), 0, b.length).where((w) => w.$2.trim().isNotEmpty).map((w) => w.$2).toList();
    return x.isEmpty || y.isEmpty ? 0 : 2 * _common(x, y).length / (x.length + y.length);
  }

  /// The longest run of things both have, in order.
  static List<(int, int)> _common(List<String> a, List<String> b) {
    var from = 0, ea = a.length, eb = b.length;
    final out = <(int, int)>[], end = <(int, int)>[];
    while (from < ea && from < eb && a[from] == b[from]) {
      out.add((from, from));
      from++;
    }
    while (ea > from && eb > from && a[ea - 1] == b[eb - 1]) {
      end.add((--ea, --eb));
    }
    final h = ea - from, w = eb - from;
    if (h > 0 && w > 0 && h * w <= 4000000) {
      final t = List.generate(h + 1, (_) => List.filled(w + 1, 0));
      for (var i = h - 1; i >= 0; i--) {
        for (var j = w - 1; j >= 0; j--) {
          t[i][j] = a[from + i] == b[from + j] ? t[i + 1][j + 1] + 1 : max(t[i + 1][j], t[i][j + 1]);
        }
      }
      for (var i = 0, j = 0; i < h && j < w;) {
        if (a[from + i] == b[from + j]) {
          out.add((from + i++, from + j++));
        } else if (t[i + 1][j] >= t[i][j + 1]) {
          i++;
        } else {
          j++;
        }
      }
    }
    return out..addAll(end.reversed);
  }
}

/// Counts the lines of numbered lists, each depth by itself. What stands further
/// in, such as dots under "1.", doesn't end the count: "2." follows. The editor
/// counts the same way. [flat] and [short] are how older Arks did it.
class Numbers {
  Numbers({this.flat = false, this.short = false});
  final bool flat, short;
  final _at = <int>[];

  /// The number of a line with [block]; 0 if it has none.
  int next(Map<String, Object?> block) {
    if (block['list'] != 'ordered') {
      final under = short ? 0 : (block['indent'] as int?) ?? 0;
      if (_at.length > under) _at.length = under;
      return 0;
    }
    final deep = flat ? 0 : (block['indent'] as int?) ?? 0;
    if (_at.length > deep + 1) _at.length = deep + 1;
    while (_at.length <= deep) {
      _at.add(0);
    }
    return ++_at[deep];
  }
}

/// What a tick or a question becomes when it's tapped; null for what can't be.
String? ticked(Object? list) => const {'checked': 'unchecked', 'unchecked': 'checked', 'ask': 'asked', 'asked': 'ask'}[list];

class RichLine {
  RichLine(this.pieces, this.block, {this.part});
  final List<Piece> pieces;
  final Map<String, Object?> block;

  /// What stands here instead of words.
  final Part? part;
  String get words => part?.words ?? pieces.map((p) => p.text).join();
  String sign(int n) => switch (block['list']) { 'bullet' => '• ', 'ordered' => '$n. ', 'unchecked' => '☐ ', 'checked' => '☑ ', _ => '' };
}

class Piece {
  const Piece(this.text, this.style, {this.part});

  /// A bubble or a pin among the words; [text] is then what it says.
  final Small? part;
  final String text;
  final Map<String, Object?> style;
}

/// What a study holds besides words: a picture, a table, a recording, or
/// another scroll; and, between the words, a bubble.
sealed class Part {
  const Part();

  /// What the editor itself puts in for things pasted from elsewhere.
  static const _foreign = {'image', 'video', 'formula', 'divider', 'custom', ''};

  /// From the editor's own piece; null for what isn't Ark's.
  static Part? from(Object? insert) {
    if (insert is! Map || insert.length != 1) return null;
    try {
      final data = insert.values.first as String, kind = insert.keys.first as String;
      if (_foreign.contains(kind)) return null;
      switch (kind) {
        case 'picture':
          final j = jsonDecode(data) as Map<String, Object?>;
          return Picture(j['file']! as String, (j['w']! as num).toDouble(), (j['h']! as num).toDouble(), size: j['size'] as String? ?? 'full', caption: drawn(j['caption'] as String? ?? '').replaceAll('\n', ' '));
        case 'table':
          final j = jsonDecode(data) as Map<String, Object?>;
          final rows = [for (final r in j['rows']! as List) [for (final c in r as List) drawn('$c')]];
          return rows.isEmpty || rows.first.isEmpty || rows.any((r) => r.length != rows.first.length) ? null : TablePart(rows, head: j['head'] == true);
        case 'scroll':
          return ScrollPart(data);
        case 'clip':
          return ClipPart(data);
        case 'pin':
          return data.isEmpty ? null : Pin(data);
        case 'inside':
          return data.isEmpty ? null : NotePart(data);
        case 'placed':
          final j = jsonDecode(data) as Map<String, Object?>, part = from(j['part']);
          double? n(String k) => switch (j[k]) { final num v when v.isFinite => v.toDouble(), _ => null };
          return part == null || part is Placed ? null : Placed(j['id']! as String, part, x: (n('x') ?? 0).clamp(0, 1), y: max(0, n('y') ?? 0), w: n('w')?.clamp(.02, 1));
        case 'bubble':
          final j = jsonDecode(data) as Map<String, Object?>;
          if (j['pub'] != null) return Bubble(PubCite.fromJson(j));
          return Bubble(Cite(j['book']! as int, j['chapter']! as int, [for (final v in j['verses']! as List) ((v as List)[0] as int, v[1] as int)], 0, 0, [for (final l in j['letters'] as List? ?? const []) ('${(l as List)[0]}', '${l[1]}')]));
        default:
          return Newfangled({kind: data});
      }
    } catch (_) {} // spoiled: left out, the words stay
    return null;
  }

  Map<String, Object?> get op;

  /// What it says, for searching and for the plain text.
  String get words;
}

class Picture extends Part {
  const Picture(this.file, this.w, this.h, {this.size = 'full', this.caption = ''});

  /// Its name in the vault, and how large it is.
  final String file, size, caption;
  final double w, h;
  Picture sized(String size) => Picture(file, w, h, size: size, caption: caption);
  Picture says(String caption) => Picture(file, w, h, size: size, caption: caption);
  @override
  Map<String, Object?> get op => {'picture': jsonEncode({'file': file, 'w': w, 'h': h, if (size != 'full') 'size': size, if (caption.isNotEmpty) 'caption': caption})};
  @override
  String get words => caption;
}

class TablePart extends Part {
  const TablePart(this.rows, {this.head = true});
  final List<List<String>> rows;

  /// Whether the first row names the columns.
  final bool head;
  @override
  Map<String, Object?> get op => {'table': jsonEncode({'rows': rows, 'head': head})};
  @override
  String get words => rows.map((r) => r.map((c) => c.replaceAll('\n', ' ').trim()).where((c) => c.isNotEmpty).join(', ')).where((r) => r.isNotEmpty).join('; ');
}

class ScrollPart extends Part {
  const ScrollPart(this.id);
  final String id;
  @override
  Map<String, Object?> get op => {'scroll': id};
  @override
  String get words => '';
}

/// A recording from the Audio tab.
class ClipPart extends Part {
  const ClipPart(this.id);
  final String id;
  @override
  Map<String, Object?> get op => {'clip': id};
  @override
  String get words => '';
}

/// Something a newer Ark put here. It's shown as that, and stays just as it
/// came, whatever is written around it.
class Newfangled extends Small {
  const Newfangled(this.op);
  @override
  final Map<String, Object?> op;
  @override
  String get words => '';
}

/// A note or sticky note with everything that's in it, as it is now: the other
/// look of a [Pin].
class NotePart extends Part {
  const NotePart(this.id);
  final String id;
  @override
  Map<String, Object?> get op => {'inside': id};
  @override
  String get words => '';
}

/// What stands among the words, not on a line of its own.
sealed class Small extends Part {
  const Small();
}

/// Something that lies free on the page, with the words flowing around it. It
/// belongs to the paragraph whose first letter it stands before, and goes along
/// with that; there it takes no room itself.
///
/// An Ark that doesn't know this yet keeps it as it is (docs/SYNC.md), so its
/// words aren't in the text: [laid] has them, for searching.
class Placed extends Small {
  const Placed(this.id, this.part, {required this.x, required this.y, this.w});
  final String id;
  final Part part;

  /// How far from the left, and how wide, as a share of the column. Without a
  /// width it's as wide as it is.
  final double x;
  final double? w;

  /// How far under the top of its paragraph, in heights of the letters: the
  /// same on every screen.
  final double y;

  static double _short(double v) => (v * 10000).round() / 10000;
  @override
  Map<String, Object?> get op => {'placed': jsonEncode({'id': id, 'x': _short(x), 'y': _short(y), if (w != null) 'w': _short(w!), 'part': part.op})};
  @override
  String get words => '';
}

/// Marks a place in a study with a sticky note, which a tap brings up. The
/// note is a page of its own and is shown as it is now.
class Pin extends Small {
  const Pin(this.id);
  final String id;
  @override
  Map<String, Object?> get op => {'pin': id};
  @override
  String get words => '';
}

/// A scripture or a place in a publication as a thing of its own, which stands
/// among the words and can be dragged about. [to] is a [Cite] or a [PubCite];
/// only the place is kept, never what's written there.
class Bubble extends Small {
  const Bubble(this.to);
  final Object to;
  String get name => switch (to) { final Cite c => c.name, final PubCite p => p.name, _ => '' };
  @override
  Map<String, Object?> get op => {'bubble': jsonEncode(switch (to) { final Cite c => {'book': c.book, 'chapter': c.chapter, 'verses': [for (final v in c.verses) [v.$1, v.$2]], if (c.letters.isNotEmpty) 'letters': [for (final l in c.letters) [l.$1, l.$2]]}, final PubCite p => p.toJson(), _ => const <String, Object?>{} })};
  @override
  String get words => name;
}
