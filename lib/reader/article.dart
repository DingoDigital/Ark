import 'dart:ui' show Rect;

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import 'quote.dart';

import 'words.dart' show Apart;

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

enum BlockKind { heading, subheading, small, question, text, item, caption, picture, answer }

class Block {
  const Block(this.kind, {this.pid, this.runs = const [], this.number, this.picture, this.about = '', this.boxed = false, this.aside = false, this.box = '', this.count, this.step = 0});
  final BlockKind kind;

  /// Its number in a numbered list; the page shows it, its words don't have it.
  final int? count;

  /// How many lists its own is in.
  final int step;

  /// The paragraph's number in JW Library's own count.
  final int? pid;
  final List<Run> runs;
  final String? number, picture;
  final String about;
  final bool boxed;

  /// In a box that the page sets apart from its text.
  final bool aside;

  /// Of an answer: what JW Library calls the box, such as `tt14`.
  final String box;

  /// The number people see: older issues have it as the first of the words.
  int? get printed => int.tryParse(number ?? (runs.isNotEmpty && runs.first.raised ? runs.first.text.trim() : ''));

  String get text => runs.map((r) => r.text).join();

  /// Tells which letters of [text] are not counted as words, and which are links
  /// of the page's own, not ones that Ark found.
  Apart get skip {
    final off = <(int, int)>[], links = <(int, int)>[];
    var at = 0;
    for (final r in runs) {
      if (r.link case final l? when !l.startsWith('ref-')) (r.star ? off : links).add((at, at + r.text.length));
      at += r.text.length;
    }
    return Apart(off, links);
  }
}

/// A page of a PDF: how big it is, and where each letter of each piece of text
/// is on it. A space between two lines is nowhere.
class PagePlan {
  const PagePlan(this.width, this.height, this.letters);
  final double width, height;
  final Map<int, List<Rect?>> letters;
}

/// One article or chapter, read from a page of a jw.org EPUB.
class Article {
  const Article(this.id, this.blocks, this.asides, {this.plan, this.refs = const {}, this.pages = const {}});
  final int id;
  final List<Block> blocks;
  final Map<String, String> asides;

  /// For a page that's shown just as it looks, where its words are.
  final PagePlan? plan;

  /// Which of [asides] are a place in another publication.
  final Map<String, PubCite> refs;

  /// The paragraph each printed page starts in, or just before.
  final Map<int, int> pages;

  /// The paragraphs from [from] on in the order they're counted where none has
  /// a number: what's in a box set apart comes after all the others, so that it
  /// never changes the count of the text.
  List<Block> counted([int from = 0]) {
    final all = [for (final b in blocks.skip(from)) if (b.kind == BlockKind.text || b.kind == BlockKind.item) b];
    return [...all.where((b) => !b.aside), ...all.where((b) => b.aside)];
  }

  String get title => blocks.where((b) => b.kind == BlockKind.heading).firstOrNull?.text ?? '';

  static final _spaces = RegExp(r'[ \t\r\n]+');

  /// [from] is where the page was in a file of someone's own, which can be laid
  /// out in any way: every piece of text counts, and gets a number if the file
  /// has none.
  static Article read(int id, String page, {String? from}) {
    final body = html.parse(page).body!, asides = <String, String>{}, blocks = <Block>[], refs = <String, PubCite>{}, pages = <int, int>{};
    for (final a in body.querySelectorAll('.extScrpCite, .groupFootnote [id^=footnote]')) {
      asides[a.id] = [
        for (final p in a.querySelectorAll('p')) p.text.replaceAll(_spaces, ' ').replaceFirst(RegExp(r'^\s*\^\s*'), '').trim(),
      ].where((t) => t.isNotEmpty).join('\n');
      if (a.attributes['data-pub'] case final String p) {
        int? n(String at) => int.tryParse(a.attributes['data-$at'] ?? '');
        refs[a.id] = PubCite(p, a.attributes['data-name'] ?? '', document: n('doc'), first: n('first'), last: n('last') ?? n('first'), words: asides[a.id]!);
      }
    }
    // JW Library's numbers are on it: one of theirs, in whatever file it came.
    final theirs = body.querySelector('[data-pid]') != null;
    final waiting = <int>[];
    var inPid = 0;
    void look(Element e) {
      final pid = int.tryParse(e.attributes['data-pid'] ?? ''), was = inPid;
      if (pid != null) {
        inPid = pid;
        for (final w in waiting) {
          pages[w] = pid;
        }
        waiting.clear();
      }
      if (e.classes.contains('pageNum')) {
        final n = int.tryParse(e.attributes['data-no'] ?? '');
        if (n != null) inPid > 0 ? pages[n] = inPid : waiting.add(n);
      }
      e.children.forEach(look);
      inPid = was;
    }

    look(body);
    void walk(Element e, bool boxed, bool item, bool apart) {
      final c = e.classes, name = e.localName;
      // A box to type in. Ticks aren't shown: how JW Library keeps them is
      // not known, so they only travel along.
      void boxes(Element e) => e.querySelectorAll('textarea').where((t) => t.id.isNotEmpty).forEach((t) => blocks.add(Block(BlockKind.answer, box: t.id, boxed: boxed, aside: apart)));
      if (name == 'textarea' && e.id.isNotEmpty) return blocks.add(Block(BlockKind.answer, box: e.id, boxed: boxed, aside: apart));
      if (c.contains('gen-field')) {
        // What a tick stands for is text like any other, but not what only a
        // screen reader says of a box, nor a page of chapter numbers.
        for (final l in theirs ? e.querySelectorAll('label') : const <Element>[]) {
          if (l.classes.contains('dc-screenReaderText') || !l.text.contains(RegExp(r'\p{L}{2}', unicode: true))) continue;
          blocks.add(Block(BlockKind.item, pid: int.tryParse(e.attributes['data-pid'] ?? ''), runs: _runs(l), boxed: boxed, aside: apart));
        }
        return boxes(e);
      }
      if (const {'textarea', 'label', 'script', 'nav', 'hr'}.contains(name)) return;
      // Boxes stand in one, and footnotes do, which are shown when they're asked for.
      if (name == 'aside') {
        if ((e.attributes['epub:type'] ?? '').contains('note')) return;
        boxed = apart = true;
      }
      if (c.any(const {'groupExt', 'groupFootnote', 'dc-screenReaderText', 'pageNum'}.contains)) return;
      if (name == 'img') {
        final src = e.attributes['src'] ?? '';
        final to = from == null ? src : _inside(from, src);
        if (to.isNotEmpty) blocks.add(Block(BlockKind.picture, picture: to, about: e.attributes['alt'] ?? '', boxed: boxed, aside: apart));
        return;
      }
      final kind = switch (name) {
        'h1' => BlockKind.heading,
        'h2' || 'h3' || 'h4' || 'h5' || 'h6' => BlockKind.subheading,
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
      final inner = e.children.any((x) => (from == null ? const {'p', 'div', 'ul', 'ol', 'figure', 'table', 'section', 'fieldset', 'h2', 'h3', 'h4'} : _boxes).contains(x.localName) || theirs && x.localName == 'aside');
      if (from != null && kind == null && !inner && !_boxes.contains(name) && const {'svg', 'style', 'head', 'title', 'math'}.contains(name)) return;
      // jw.org's own pages have loose words too: the heading of a box.
      final titled = theirs && kind == null && c.any((x) => x.endsWith('Ttl')) && e.querySelector('[data-pid], p') == null;
      final loose = titled || kind == null && !inner && (from != null || const {'div', 'li', 'td', 'th', 'legend'}.contains(name)) && name != 'body' && e.text.trim().isNotEmpty;
      if (from != null && (kind == null || inner) && !loose && e.nodes.any((n) => n is Text && n.data.trim().isNotEmpty)) {
        // Words between the paragraphs: each stretch is one of its own.
        // The first of an item has its number.
        var p = Element.tag('p'), n = name == 'li' ? _countOf(e) : null;
        void done() {
          if (p.text.trim().isNotEmpty) {
            if (n != null) p.attributes['ark-n'] = '$n';
            n = null;
            p.attributes['ark-step'] = '${_stepOf(e)}';
            walk(p, boxed, item || name == 'li', apart);
          }
          p = Element.tag('p');
        }

        for (final n in [...e.nodes]) {
          if (n is Element && (_boxes.contains(n.localName) || n.localName == 'img')) {
            done();
            walk(n, boxed, item || name == 'li', apart);
          } else {
            p.append(n.clone(true));
          }
        }
        return done();
      }
      if ((kind == null || inner) && !loose) {
        for (final x in e.children) {
          walk(x, boxed || c.contains('boxContent') || c.contains('blockTeach') || c.contains('boxSupplement'), item || name == 'li', apart);
        }
        return;
      }
      for (final i in e.querySelectorAll('img')) {
        walk(i, boxed, item, apart);
      }
      final runs = _runs(e);
      if (runs.isEmpty) return boxes(e);
      blocks.add(Block(kind ?? (titled || name == 'legend' ? BlockKind.subheading : item || name == 'li' ? BlockKind.item : BlockKind.text), pid: int.tryParse(e.attributes['data-pid'] ?? ''), runs: runs, number: e.querySelector('.parNum')?.attributes['data-pnum'], boxed: boxed, aside: apart, count: _countOf(e), step: _stepOf(e)));
      boxes(e);
    }

    walk(body, false, false, false);
    if (from != null && blocks.every((b) => b.pid == null)) {
      // What stands in a box set apart is counted last: it wasn't shown once,
      // and what's marked in the rest keeps its number.
      bool has(Block b) => b.kind != BlockKind.picture && b.kind != BlockKind.answer;
      var n = 0, late = blocks.where((b) => has(b) && !b.aside).length;
      return Article(id, [for (final b in blocks) has(b) ? Block(b.kind, pid: b.aside ? ++late : ++n, runs: b.runs, number: b.number, boxed: b.boxed, aside: b.aside, count: b.count, step: b.step) : b], asides, refs: refs, pages: pages);
    }
    return Article(id, blocks, asides, refs: refs, pages: pages);
  }

  static const _boxes = {'p', 'div', 'ul', 'ol', 'li', 'figure', 'section', 'article', 'main', 'header', 'footer', 'table', 'thead', 'tbody', 'tr', 'td', 'th', 'blockquote', 'dl', 'dt', 'dd', 'pre', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'center'};

  /// Where a picture is in the same file; nothing outside it is ever fetched.
  static String _inside(String from, String src) {
    final to = Uri.tryParse(src);
    if (to == null || to.hasScheme || to.hasAuthority) return '';
    try {
      return Uri.decodeComponent(Uri(path: from).resolveUri(to).path);
    } catch (_) {
      return '';
    }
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
              at == 0 && (href.startsWith('#citation') || href.startsWith('#footnote') || href.startsWith('#extract')) ? href.substring(1) : link);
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

/// The number a page shows before the first paragraph of a numbered item.
int? _countOf(Element e) {
  if (e.attributes['ark-n'] case final String n) return int.tryParse(n);
  final li = e.localName == 'li' ? e : e.parent?.localName == 'li' && identical(e.parent!.children.first, e) ? e.parent! : null, list = li?.parent;
  if (li?.attributes['ark-n'] case final String n) return int.tryParse(n);
  if (list == null || list.localName != 'ol') return null;
  var n = (int.tryParse(list.attributes['start'] ?? '') ?? 1) - 1;
  for (final c in list.children) {
    if (c.localName == 'li') n = int.tryParse(c.attributes['value'] ?? '') ?? n + 1;
    if (identical(c, li)) break;
  }
  return n;
}

/// How many lists [e]'s own is in: 0 for an item of the outermost.
int _stepOf(Element e) {
  var n = 0;
  for (Element? x = e; x != null; x = x.parent) {
    if (x.attributes['ark-step'] case final String s) return int.tryParse(s) ?? 0;
    if (x.localName == 'ul' || x.localName == 'ol') n++;
  }
  return n > 0 ? n - 1 : 0;
}
