import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

/// A stretch of one paragraph in one style.
class Run {
  const Run(this.text, {this.bold = false, this.italic = false, this.raised = false, this.link});
  final String text;
  final bool bold, italic, raised;

  /// The id of a scripture or footnote in [Article.asides].
  final String? link;

  /// A footnote's star is shown, but isn't one of the paragraph's words.
  bool get star => link != null && link!.startsWith('footnote');
}

enum BlockKind { heading, subheading, small, question, text, item, caption, picture }

class Block {
  const Block(this.kind, {this.pid, this.runs = const [], this.number, this.picture, this.about = '', this.boxed = false});
  final BlockKind kind;

  /// The paragraph's number in JW Library's own count.
  final int? pid;
  final List<Run> runs;
  final String? number, picture;
  final String about;
  final bool boxed;

  String get text => runs.map((r) => r.text).join();

  /// Tells which letters of [text] are not counted as words.
  bool Function(int) get skip {
    final off = <(int, int)>[];
    var at = 0;
    for (final r in runs) {
      if (r.star) off.add((at, at + r.text.length));
      at += r.text.length;
    }
    return (i) => off.any((o) => i >= o.$1 && i < o.$2);
  }
}

/// One article or chapter, read from a page of a jw.org EPUB.
class Article {
  const Article(this.id, this.blocks, this.asides);
  final int id;
  final List<Block> blocks;
  final Map<String, String> asides;

  String get title => blocks.where((b) => b.kind == BlockKind.heading).firstOrNull?.text ?? '';

  static final _spaces = RegExp(r'[ \t\r\n]+');

  static Article read(int id, String page) {
    final body = html.parse(page).body!, asides = <String, String>{}, blocks = <Block>[];
    for (final a in body.querySelectorAll('.extScrpCite, .groupFootnote [id^=footnote]')) {
      asides[a.id] = [
        for (final p in a.querySelectorAll('p')) p.text.replaceAll(_spaces, ' ').replaceFirst(RegExp(r'^\s*\^\s*'), '').trim(),
      ].where((t) => t.isNotEmpty).join('\n');
    }
    void walk(Element e, bool boxed, bool item) {
      final c = e.classes, name = e.localName;
      if (const {'textarea', 'label', 'aside', 'script', 'nav', 'hr'}.contains(name)) return;
      if (c.any(const {'groupExt', 'groupFootnote', 'gen-field', 'dc-screenReaderText', 'pageNum'}.contains)) return;
      if (name == 'img') {
        final src = e.attributes['src'] ?? '';
        if (src.isNotEmpty) blocks.add(Block(BlockKind.picture, picture: src, about: e.attributes['alt'] ?? '', boxed: boxed));
        return;
      }
      final kind = switch (name) {
        'h1' => BlockKind.heading,
        'h2' || 'h3' || 'h4' => BlockKind.subheading,
        'figcaption' => BlockKind.caption,
        'p' when e.parent?.localName == 'figcaption' => BlockKind.caption,
        'p' => c.contains('qu')
            ? BlockKind.question
            : c.contains('contextTtl') || c.contains('pubRefs')
                ? BlockKind.small
                : item
                    ? BlockKind.item
                    : BlockKind.text,
        _ => null,
      };
      final inner = e.children.any((x) => const {'p', 'div', 'ul', 'ol', 'figure'}.contains(x.localName));
      if (kind == null || inner) {
        for (final x in e.children) {
          walk(x, boxed || c.contains('boxContent') || c.contains('blockTeach'), item || name == 'li');
        }
        return;
      }
      for (final i in e.querySelectorAll('img')) {
        walk(i, boxed, item);
      }
      final runs = _runs(e);
      if (runs.isEmpty) return;
      blocks.add(Block(kind, pid: int.tryParse(e.attributes['data-pid'] ?? ''), runs: runs, number: e.querySelector('.parNum')?.attributes['data-pnum'], boxed: boxed));
    }

    walk(body, false, false);
    return Article(id, blocks, asides);
  }

  static List<Run> _runs(Element e) {
    final out = <Run>[];
    void go(Node n, bool bold, bool italic, bool raised, String? link) {
      if (n is Text) {
        // A space at the start, or after one, isn't there on the page either.
        var t = n.data.replaceAll(_spaces, ' ');
        if ((out.isEmpty || out.last.text.endsWith(' ') || out.last.text.endsWith('\n')) && t.startsWith(' ')) t = t.substring(1);
        if (t.isNotEmpty) out.add(Run(t, bold: bold, italic: italic, raised: raised, link: link));
      } else if (n is Element) {
        if (n.classes.contains('parNum') || n.classes.contains('pageNum') || n.classes.contains('dc-screenReaderText') || n.localName == 'textarea') return;
        if (n.localName == 'br') return out.add(const Run('\n'));
        final href = n.localName == 'a' ? n.attributes['href'] ?? '' : '', at = href.indexOf('#');
        for (final x in n.nodes) {
          go(x, bold || n.localName == 'strong' || n.localName == 'b', italic || n.localName == 'em' || n.localName == 'i', raised || n.localName == 'sup',
              at == 0 && (href.startsWith('#citation') || href.startsWith('#footnote')) ? href.substring(1) : link);
        }
      }
    }

    for (final n in e.nodes) {
      go(n, false, false, false, null);
    }
    while (out.isNotEmpty && out.last.text.trim().isEmpty) {
      out.removeLast();
    }
    return out;
  }
}
