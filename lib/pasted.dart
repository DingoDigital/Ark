// The editor calls its clipboard an experiment; it's in packages/flutter_quill, and only changes when Ark does.
// ignore_for_file: experimental_member_use
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' hide Block, Node;
import 'package:flutter_quill/internal.dart' show ClipboardServiceProvider;
import 'package:flutter_quill/quill_delta.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import 'reader/article.dart' show Block, BlockKind;
import 'rich.dart';
import 'times.dart';

// What's pasted from elsewhere, as Ark writes it: headings, lists, tables, and
// what's bold, italic, underlined or marked. Not the letters, sizes and colours
// it had there, which don't suit Ark and can't be read on a dark page.

/// What a page on the web, Word, Google Docs or a mail put on the clipboard.
/// Without [parts] a table becomes lines. Null if there's nothing in it.
Rich? pastedHtml(String source, {bool parts = true}) {
  final body = html.parse(source).body;
  if (body == null) return null;
  final w = _Walk(parts)..children(body, const {}, null);
  w.end(null);
  final out = countedRight(w.out, w.want);
  while (out.isNotEmpty && _bare(out.last)) {
    out.removeLast();
  }
  while (out.isNotEmpty && _bare(out.first)) {
    out.removeAt(0);
  }
  return out.isEmpty ? null : Rich(out);
}

/// A list that doesn't count as it did where it came from ("4." first, or words
/// between "1." and "2.") keeps its numbers as they were written. [want] says
/// of a line which list it's in and its number there.
List<RichLine> countedRight(List<RichLine> all, Map<RichLine, (Object, int)> want) {
  final out = [...all], asWords = <Object>{};
  for (var again = want.isNotEmpty; again;) {
    again = false;
    final count = Numbers();
    for (final (i, l) in all.indexed) {
      final w = want[l], n = count.next(w != null && asWords.contains(w.$1) ? const {} : l.block);
      if (w != null && !asWords.contains(w.$1) && n != w.$2) {
        asWords.add(w.$1);
        again = true;
        break;
      }
      if (w != null && asWords.contains(w.$1)) out[i] = RichLine([Piece('${w.$2}. ', const {}), ...l.pieces], {...l.block}..remove('list'));
    }
  }
  return out;
}

bool _bare(RichLine l) => l.part == null && l.words.trim().isEmpty;

const _blocks = {'p', 'div', 'section', 'article', 'header', 'footer', 'main', 'aside', 'figure', 'figcaption', 'address', 'dl', 'dt', 'dd', 'pre', 'center', 'fieldset', 'form', 'nav', 'hr', 'table', 'tbody', 'tr', 'td', 'th', 'thead', 'caption'};
const _skipped = {'style', 'script', 'head', 'title', 'meta', 'link', 'xml', 'template', 'noscript', 'svg', 'img', 'button', 'select', 'textarea', 'input', 'audio', 'video', 'iframe'};

class _Walk {
  _Walk(this.parts);
  final bool parts;
  final out = <RichLine>[];

  /// The list a numbered line is in, and its number in it.
  final want = Map<RichLine, (Object, int)>.identity();
  Object _list = Object();
  var _now = <Piece>[];
  bool _space = false;

  /// Closes the line that's being made. Nothing in it: no line, unless [empty].
  void end(Map<String, Object?>? block, {bool empty = false}) {
    _space = false;
    if (_now.isEmpty) {
      // One empty line says as much as three.
      if (empty && out.isNotEmpty && !_bare(out.last)) out.add(RichLine([], const {}));
      return;
    }
    if (_now.last.text.endsWith(' ')) {
      final t = _now.last.text.trimRight(), style = _now.last.style;
      _now.removeLast();
      if (t.isNotEmpty) _now.add(Piece(t, style));
    }
    final head = block?['header'] != null;
    if (_now.isNotEmpty) out.add(RichLine([for (final p in _now) head ? Piece(p.text, {...p.style}..remove('bold')) : p], block ?? const {}));
    _now = [];
  }

  void _say(String text, Map<String, Object?> style) {
    for (final m in RegExp(r'\s+|\S+').allMatches(drawn(text).replaceAll('\u00a0', ' '))) {
      if (m[0]!.trim().isEmpty) {
        _space = _now.isNotEmpty;
        continue;
      }
      final t = _space ? ' ${m[0]}' : m[0]!;
      _space = false;
      final had = _now.lastOrNull;
      if (had != null && had.style.length == style.length && style.entries.every((e) => had.style[e.key] == e.value)) {
        _now.last = Piece(had.text + t, had.style);
      } else {
        _now.add(Piece(t, style));
      }
    }
  }

  void children(Node n, Map<String, Object?> style, Map<String, Object?>? block, {int deep = 0}) {
    for (final c in n.nodes) {
      if (c is Text) _say(c.data, style);
      if (c is Element) _element(c, style, block, deep);
    }
  }

  void _element(Element e, Map<String, Object?> style, Map<String, Object?>? block, int deep) {
    final tag = e.localName ?? '', css = _css(e.attributes['style']);
    if (_skipped.contains(tag) || css['display'] == 'none' || (css['mso-list'] ?? '').contains('ignore')) return;
    // Word has an empty one in each empty paragraph.
    if (tag == 'o:p' && e.text.trim().isEmpty) return;
    if (tag == 'br') return e.className == 'Apple-interchange-newline' ? null : end(block, empty: true);
    style = _styled(e, tag, css, style);
    final head = _head(e, tag);
    if (head != null) {
      end(block);
      // Word writes the number of a heading beside it.
      if (RegExp(r'^\(?[0-9A-Za-z.]{1,8}[.)]?$').hasMatch(_wordSign(e)) && _wordSign(e).isNotEmpty) _say('${_wordSign(e)} ', style);
      children(e, style, {'header': head}, deep: deep);
      return end({'header': head});
    }
    if (tag == 'ul' || tag == 'ol') {
      end(block);
      children(e, style, block, deep: deep + 1);
      return end(block);
    }
    if (tag == 'li') {
      end(block);
      final ordered = e.parent?.localName == 'ol', said = int.tryParse(e.attributes['aria-level'] ?? ''), to = max(0, (said ?? deep) - 1);
      final on = switch ((e.attributes['role'], e.attributes['aria-checked'])) { ('checkbox', 'true') => 'checked', ('checkbox', _) => 'unchecked', _ => ordered ? 'ordered' : 'bullet' };
      final sign = {'list': on, if (to > 0) 'indent': min(to, 8)}, from = out.length;
      children(e, style, sign, deep: deep);
      end(sign);
      if (ordered && out.length > from && out[from].block['list'] == 'ordered') want[out[from]] = (e.parent!, numberOf(e));
      // Only its first paragraph has the sign.
      for (var i = from + 1; i < out.length; i++) {
        if (identical(out[i].block, sign)) out[i] = RichLine(out[i].pieces, {'indent': min(to + 1, 8)}, part: out[i].part);
      }
      return;
    }
    if (tag == 'blockquote') {
      end(block);
      children(e, style, const {'blockquote': true}, deep: deep);
      return end(const {'blockquote': true});
    }
    if (tag == 'table') {
      end(block);
      return _table(e, style, block, deep);
    }
    if (!_blocks.contains(tag)) return children(e, style, block, deep: deep);
    end(block);
    final listed = _wordList(e, css), own = listed ?? block, from = out.length;
    children(e, style, own, deep: deep);
    end(own);
    if (listed?['list'] == 'ordered' && out.length > from) {
      if (int.tryParse(_wordSign(e).replaceAll(RegExp(r'[().]'), '')) case final n?) {
        // Each that begins at one is a list of its own.
        if (n == 1) _list = Object();
        want[out[from]] = ((_list, listed!['indent'] ?? 0), n);
      }
    }
    // An empty paragraph is an empty line.
    if (tag == 'p' && out.length == from && block == null) end(null, empty: true);
  }

  /// The number a page shows before [li].
  static int numberOf(Element li) {
    var n = (int.tryParse(li.parent?.attributes['start'] ?? '') ?? 1) - 1;
    for (final c in li.parent?.children ?? [li]) {
      if (c.localName == 'li') n = int.tryParse(c.attributes['value'] ?? '') ?? n + 1;
      if (identical(c, li)) break;
    }
    return n;
  }

  static String _wordSign(Element e) => e.querySelectorAll('span').where((s) => RegExp(r'mso-list:\s*ignore', caseSensitive: false).hasMatch(s.attributes['style'] ?? '')).firstOrNull?.text.replaceAll('\u00a0', ' ').trim() ?? '';

  static int? _head(Element e, String tag) {
    if (RegExp(r'^h[1-6]$').hasMatch(tag)) return min(3, int.parse(tag[1]));
    if (e.className == 'MsoTitle') return 1;
    return e.attributes['role'] == 'heading' ? (int.tryParse(e.attributes['aria-level'] ?? '') ?? 2).clamp(1, 3) : null;
  }

  /// Word's lists are paragraphs, with the sign written in them.
  static Map<String, Object?>? _wordList(Element e, Map<String, String> css) {
    final m = RegExp(r'level(\d)').firstMatch(css['mso-list'] ?? '');
    if (m == null) return null;
    final sign = _wordSign(e), to = int.parse(m[1]!) - 1;
    return {'list': RegExp(r'^\(?[0-9A-Za-z]{1,4}[.)]').hasMatch(sign) ? 'ordered' : 'bullet', if (to > 0) 'indent': to};
  }

  void _table(Element e, Map<String, Object?> style, Map<String, Object?>? block, int deep) {
    final rows = [for (final r in e.querySelectorAll('tr')) [for (final c in r.children) if (c.localName == 'td' || c.localName == 'th') c]]..removeWhere((r) => r.isEmpty);
    // One that only holds other things in their place isn't meant as a table.
    if (rows.isEmpty || rows.every((r) => r.length == 1) || e.querySelector('table') != null) return children(e, style, block, deep: deep);
    final wide = rows.map((r) => r.length).reduce(max);
    String words(Element c) => (_Walk(false)..children(c, const {}, null)..end(null)).out.map((l) => l.words).join('\n').trim();
    final all = [for (final r in rows) [for (var i = 0; i < wide; i++) i < r.length ? words(r[i]) : '']];
    if (parts) return out.add(RichLine([], const {}, part: TablePart(all, head: rows.first.every((c) => c.localName == 'th' || c.querySelector('b, strong') != null))));
    for (final r in all) {
      _say(r.where((c) => c.isNotEmpty).join(', '), const {});
      end(null);
    }
  }

  static Map<String, String> _css(String? s) => {
        for (final d in (s ?? '').split(';'))
          if (d.indexOf(':') case final i when i > 0) d.substring(0, i).trim().toLowerCase(): d.substring(i + 1).trim().toLowerCase(),
      };

  static Map<String, Object?> _styled(Element e, String tag, Map<String, String> css, Map<String, Object?> had) {
    final now = {...had};
    void put(String k, bool? on) => on == null ? null : on ? now[k] = true : now.remove(k);
    put('bold', switch (tag) { 'b' || 'strong' => true, _ => null });
    put('italic', switch (tag) { 'i' || 'em' => true, _ => null });
    put('underline', tag == 'u' ? true : null);
    put('strike', const {'s', 'strike', 'del'}.contains(tag) ? true : null);
    if (css['font-weight'] case final w?) put('bold', w.startsWith('bold') || (int.tryParse(w) ?? 400) >= 600);
    if (css['font-style'] case final s?) put('italic', s.startsWith('italic') || s.startsWith('oblique'));
    if (css['text-decoration'] ?? css['text-decoration-line'] case final d? when tag != 'a') {
      if (d.contains('underline')) now['underline'] = true;
      if (d.contains('line-through')) now['strike'] = true;
    }
    // jw.org's own links are found again from the words.
    final to = tag == 'a' ? e.attributes['href'] : null;
    if (to != null && RegExp(r'^https?://').hasMatch(to) && !to.contains('jw.org')) now['link'] = to;
    final paint = tag == 'mark' ? 'yellow' : css['mso-highlight'] ?? css['background-color'] ?? css['background'];
    if (paint != null) (switch (_marker(paint)) { null => now.remove('background'), final p => now['background'] = p });
    return now;
  }

  static const _names = {'yellow': 60, 'lime': 120, 'green': 120, 'lightgreen': 120, 'aqua': 200, 'cyan': 200, 'lightblue': 200, 'blue': 210, 'fuchsia': 320, 'magenta': 320, 'pink': 340, 'red': 345, 'orange': 32};

  // Ark's markers by where they stand on the wheel of colours.
  static const _hues = {47: '#F4D35E', 103: '#9BCF86', 207: '#8EC1EC', 341: '#F3A3BC', 32: '#F5B673', 264: '#BBA3E6'};

  /// The marker nearest to a colour behind words; null for white and greys.
  static String? _marker(String css) {
    var hue = _names[css.split(' ').first]?.toDouble();
    if (hue == null) {
      final hex = RegExp(r'#([0-9a-f]{6}|[0-9a-f]{3})\b').firstMatch(css)?[1], rgb = RegExp(r'rgba?\(\s*(\d+)[\s,]+(\d+)[\s,]+(\d+)(?:[\s,/]+([\d.]+))?').firstMatch(css);
      final List<int> c;
      if (hex != null) {
        final x = hex.length == 3 ? hex.split('').map((s) => s * 2).join() : hex;
        c = [for (var i = 0; i < 6; i += 2) int.parse(x.substring(i, i + 2), radix: 16)];
      } else if (rgb != null && (double.tryParse(rgb[4] ?? '1') ?? 1) > .1) {
        c = [for (var i = 1; i < 4; i++) min(255, int.parse(rgb[i]!))];
      } else {
        return null;
      }
      final top = c.reduce(max), low = c.reduce(min), by = top - low;
      if (top < 140 || by < 45) return null;
      hue = top == c[0] ? 60 * ((c[1] - c[2]) / by % 6) : top == c[1] ? 60 * ((c[2] - c[0]) / by + 2) : 60 * ((c[0] - c[1]) / by + 4);
    }
    double off(int h) => min((h - hue!).abs(), 360 - (h - hue).abs());
    return _hues.entries.reduce((a, b) => off(a.key) <= off(b.key) ? a : b).value;
  }
}

// Plain words: from a PDF, a message, or an app that gives no more than those.

final _sign = RegExp('^[ \t\u00a0]*(?:([•●▪■◦○‣·∙\uf0b7\uf0a7\uf0d8\u2043])[ \t\u00a0]*|([–—*-]|o(?=\t))[ \t\u00a0]+)(?=\\S)');
final _number = RegExp(r'^\s*(\d{1,2})[.)][ \t\u00a0]+(?=\S)');

// "a.", "b)" or "iv." at the start of a line: a point of its own.
final _letter = RegExp(r'^\s*\(?(?:[a-z]|[ivx]{2,4})[.)][ \t\u00a0]+\S');

// A line that stops here goes on: nobody ends with one of these.
final _goesOn = RegExp(r"(?:,|\(|\b(?:a|an|the|of|and|or|to|in|on|at|for|with|by|from|as|that|is|are|was|were|be|his|her|our|your|their|its|not))$", caseSensitive: false);

/// Lines as a PDF breaks them, made whole again.
List<String> wholeLines(List<String> lines) {
  final out = <String>[];
  for (final raw in lines) {
    final l = raw.trimRight(), had = out.lastOrNull, last = had?.split('\n').last ?? '';
    final low = RegExp(r'^\s*[a-z]').hasMatch(l) && !l.startsWith('o\t');
    final goes = had != null &&
        last.length >= 40 &&
        l.trim().isNotEmpty &&
        !_sign.hasMatch(l) &&
        !_number.hasMatch(l) &&
        !_letter.hasMatch(l) &&
        !(timeOf(had)?.last ?? false) &&
        (low && !RegExp(r'[.!?:;]$').hasMatch(last) || _goesOn.hasMatch(last));
    if (!goes) {
      out.add(l);
    } else {
      // How long the last printed line was still counts for the next one.
      out.last = '$had\n$l';
    }
  }
  return [for (final l in out) l.split('\n').map((s) => s.trim()).fold('', (a, b) => a.isEmpty ? b : a.endsWith('-') ? '$a$b' : '$a $b')];
}

/// Plain words with their signs as lists. Null if nothing in them asks for it:
/// then they go in as they are.
Rich? pastedWords(String source) {
  final lines = source.replaceAll('\r\n', '\n').split('\n');
  if (lines.length < 2) return null;
  final all = wholeLines(lines), dashes = all.where((l) => _sign.firstMatch(l)?[2] != null).length, out = <RichLine>[];
  // Numbers only where they count on from one: otherwise they'd change.
  final count = <int>{};
  for (var i = 0; i < all.length; i++) {
    if (_number.firstMatch(all[i])?[1] != '1') continue;
    var n = 1;
    while (i + n < all.length && _number.firstMatch(all[i + n])?[1] == '${n + 1}') {
      n++;
    }
    if (n > 1) count.addAll([for (var k = 0; k < n; k++) i + k]);
  }
  final signs = <String>[];
  for (final (i, l) in all.indexed) {
    final s = _sign.firstMatch(l), dot = s?[1] ?? s?[2];
    if (dot != null && (s![1] != null || dashes > 1)) {
      // Another sign is a step further in, until an earlier one comes back.
      final at = signs.indexOf(dot);
      at < 0 ? signs.add(dot) : signs.length = at + 1;
      final to = signs.length - 1;
      out.add(RichLine([Piece(drawn(l.substring(s.end)), const {})], {'list': 'bullet', if (to > 0) 'indent': min(to, 8)}));
      continue;
    }
    signs.clear();
    final words = drawn(count.contains(i) ? l.substring(_number.firstMatch(l)!.end) : l);
    out.add(RichLine([if (words.isNotEmpty) Piece(words, const {})], count.contains(i) ? const {'list': 'ordered'} : const {}));
  }
  if (all.length == lines.length && out.every((l) => l.block.isEmpty)) return null;
  return Rich(out);
}

/// The words of a file of one's own, to go on with as a study.
Rich studyOf(Iterable<Block> blocks) {
  final want = Map<RichLine, (Object, int)>.identity();
  final lists = <int, Object>{};
  final out = <RichLine>[], signs = <String>[], dashes = blocks.where((b) => _sign.firstMatch(b.text)?[2] != null).length;
  for (final b in blocks) {
    if (const {BlockKind.picture, BlockKind.answer}.contains(b.kind) || b.text.trim().isEmpty) continue;
    final head = switch (b.kind) { BlockKind.heading => 1, BlockKind.subheading => 2, _ => 0 };
    final s = head > 0 ? null : _sign.firstMatch(b.text), dot = s?[1] ?? s?[2], listed = dot != null && (s![1] != null || dashes > 1) || b.kind == BlockKind.item;
    if (dot != null && listed) {
      final at = signs.indexOf(dot);
      at < 0 ? signs.add(dot) : signs.length = at + 1;
    } else {
      signs.clear();
    }
    var skip = listed && dot != null ? s!.end : 0;
    final pieces = <Piece>[];
    for (final r in b.runs) {
      final cut = min(skip, r.text.length), t = drawn(r.text.substring(cut)).replaceAll('\n', ' ');
      skip -= cut;
      if (t.isNotEmpty) pieces.add(Piece(t, {if (r.bold && head == 0) 'bold': true, if (r.italic) 'italic': true}));
    }
    if (b.count case final n? when head == 0 && dot == null) {
      if (n == 1) lists[b.step] = Object();
      final l = RichLine(pieces, {'list': 'ordered', if (b.step > 0) 'indent': min(b.step, 8)});
      want[l] = (lists[b.step] ??= Object(), n);
      out.add(l);
      continue;
    }
    final to = max(signs.length - 1, b.kind == BlockKind.item ? b.step : 0);
    out.add(RichLine(pieces, head > 0 ? {'header': head} : listed ? {'list': 'bullet', if (to > 0) 'indent': min(to, 8)} : const {}));
  }
  return Rich(out.isEmpty ? [RichLine([], const {})] : countedRight(out, want));
}

/// What's on the clipboard, put where the cursor is. False if the editor can
/// do that by itself: words without any shape, and what was copied in Ark.
Future<bool> paste(QuillController c, {bool parts = true}) async {
  final words = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
  if (words.isNotEmpty && words == c.pastePlainText) return false;
  final board = ClipboardServiceProvider.instance, html = await board.getHtmlText() ?? await board.getHtmlFile();
  final page = switch (html) { final h? => pastedHtml(h, parts: parts), null => null };
  final r = page != null && (!page.isPlain || words.isEmpty) ? page : pastedWords(words);
  if (r == null) return false;
  place(c, r);
  return true;
}

/// Puts [r] in the place of what's chosen. Its first line goes on where the
/// cursor is, if it's an ordinary one.
void place(QuillController c, Rich r) {
  final doc = c.document, a = c.selection.start.clamp(0, doc.length - 1), z = c.selection.end.clamp(a, doc.length - 1);
  final text = doc.toPlainText(), begins = a == 0 || text[a - 1] == '\n', ends = text[z] == '\n';
  Map<String, Object?> blockAt(int at) => {for (final e in (doc.queryChild(at).node?.style.attributes ?? const <String, Attribute<Object?>>{}).entries) if (e.value.scope == AttributeScope.block) e.key: e.value.value};
  final here = blockAt(a), lines = r.lines, first = lines.first, last = lines.last, d = Delta()..retain(a);
  var size = 0;
  void add(Object what, [Map<String, Object?>? how]) {
    d.insert(what, how == null || how.isEmpty ? null : how.cast<String, dynamic>());
    size += what is String ? what.length : 1;
  }

  final joins = first.part == null && first.block.isEmpty;
  if (!begins && !joins) add('\n', here);
  // What the last line is, the line that's here becomes: no empty one below.
  final takes = ends && last.part == null;
  for (final (i, l) in lines.indexed) {
    if (l.part case final p?) add(p.op);
    for (final p in l.pieces) {
      add(p.part?.op ?? p.text, p.style);
    }
    if (i < lines.length - 1) add('\n', i == 0 && joins && !begins ? here : l.block);
    if (i == lines.length - 1 && !takes && (l.part != null || l.block.isNotEmpty)) add('\n', l.block);
  }
  if (z > a) d.delete(z - a);
  final was = blockAt(z), now = last.block;
  if (takes && (lines.length > 1 || begins) && (now.isNotEmpty || was.isNotEmpty)) {
    d.retain(1, {for (final k in was.keys) k: null, ...now});
  }
  final to = TextSelection.collapsed(offset: a + size);
  c
    ..compose(d, to, ChangeSource.local)
    ..updateSelection(to, ChangeSource.local);
}
