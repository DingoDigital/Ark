import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' hide Rule, Line, Leaf, Block;

import 'ark.dart';
import 'bubble.dart' show insertBubbles, plain, refAt;
import 'go.dart';
import 'jw/place.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart';
import 'reader/article.dart';
import 'reader/quote.dart';
import 'reader/seek.dart';
import 'reader/shelf.dart';
import 'rich.dart' show Bubble;
import 'scripture.dart';
import 'find_page.dart' show marked, spotsOf;
import 'reader/bible.dart' show Verse;
import 'search.dart';
import 'topics.dart';
import 'study.dart';
import 'writing.dart';

/// What was found: how it's written, and its own words if they come along. [to]
/// is the place itself when it goes in as a bubble.
typedef Found = ({String name, List<String> words, Object? to});

/// Asks for a scripture or a place in a publication, and writes it where the
/// cursor is. It's plain text, so JW Library shows it too; Ark makes it
/// something to tap.
Future<void> putLink(BuildContext context, Sheet sheet) async {
  final ark = Go.of(context).ark, c = sheet.control, plain = c.document.toPlainText();
  var had = c.selection;
  // On a reference that's written already: then it's about that one.
  if (sheet.home.isNotEmpty && had.isValid && had.isCollapsed) had = refAt(ark, plain, had.start) ?? had;
  final chosen = had.isValid && !had.isCollapsed ? plain.substring(had.start, min(had.end, plain.length)).trim() : '';
  final got = await lift<Found>(context: context, width: 600, builder: (context) => LinkFinder(ark: ark, bubbles: sheet.home.isNotEmpty, words: chosen.length < 80 && !chosen.contains('\n') ? chosen : ''));
  if (!context.mounted) return;
  if (got != null) writeLink(c, had, got);
  sheet.focus.requestFocus();
}

/// Puts [got] behind [at]: the name in the line, its words as a quote under it.
void writeLink(QuillController c, TextSelection at, Found got) {
  final all = c.document.toPlainText(), end = c.document.length - 1, to = at.isValid ? at.end.clamp(0, end) : end;
  // Chosen words that already say it stay as they are.
  final said = at.isValid && !at.isCollapsed && all.substring(at.start.clamp(0, end), to).trim() == got.name;
  final before = !said && to > 0 && !RegExp(r'[\s(\[“"]').hasMatch(all[to - 1]) ? ' ' : '', next = to < all.length ? all[to] : '\n';
  if (got.to case final place?) {
    if (at.isValid && !at.isCollapsed && (said || all.substring(at.start.clamp(0, end), to).trim().length == to - at.start)) c.document.delete(at.start, to - at.start);
    final from = at.isValid ? at.start.clamp(0, c.document.length - 1) : c.document.length - 1;
    c.updateSelection(TextSelection.collapsed(offset: from), ChangeSource.local);
    insertBubbles(c, [Bubble(plain(place))]);
    return got.words.isEmpty ? null : _quote(c, c.selection.end, got.words);
  }
  final name = said ? '' : '$before${got.name}${got.words.isEmpty && next == '\n' ? ' ' : ''}';
  if (name.isNotEmpty) c.replaceText(to, 0, name, TextSelection.collapsed(offset: to + name.length));
  if (got.words.isEmpty) return;
  _quote(c, to + name.length, got.words);
}

/// Puts [words] as a quote under the line that [at] is in.
void _quote(QuillController c, int at, List<String> words) {
  final line = c.document.toPlainText().indexOf('\n', at), quote = words.join('\n'), from = line + 1;
  c.replaceText(line, 0, '\n$quote\n', TextSelection.collapsed(offset: from + quote.length + 1));
  // Whatever its line was, a heading or a list, the quote is only a quote.
  void plain(int at, int length) {
    for (final a in <Attribute<Object?>>[Attribute.header, Attribute.list, Attribute.align, Attribute.indent]) {
      c.formatText(at, length, Attribute.clone(a, null));
    }
  }

  plain(from, quote.length + 1);
  c
    ..formatText(from, quote.length, Attribute.blockQuote)
    ..formatText(from + quote.length + 1, 0, Attribute.clone(Attribute.blockQuote, null))
    ..updateSelection(TextSelection.collapsed(offset: from + quote.length + 1), ChangeSource.local);
}

enum _In { all, bible, pubs }

/// One step into it: what an issue has in it, or a text to choose from.
sealed class _Step {
  const _Step(this.title, this.under);
  final String title, under;
}

class _Verses extends _Step {
  const _Verses(this.book, this.chapter, this.from, this.to, String title) : super(title, 'Tap a verse. Tap another to take all up to it.');
  final int book, chapter;
  final int? from, to;
}

class _Inside extends _Step {
  const _Inside(this.volume, String title) : super(title, 'Choose an article');
  final Volume volume;
}

class _Reading extends _Step {
  const _Reading(this.publication, this.document, this.article, this.name, this.at, String under) : super(name, under);
  final String publication, name;
  final int document;
  final Article article;
  final List<Block> at;
}

/// The window that finds something to link to.
class LinkFinder extends StatefulWidget {
  const LinkFinder({super.key, required this.ark, this.words = '', this.bubbles = false});

  /// Whether it can go in as a bubble too: in a study.
  final bool bubbles;
  final Ark ark;
  final String words;
  @override
  State<LinkFinder> createState() => _LinkFinderState();
}

class _LinkFinderState extends State<LinkFinder> {
  late final _words = TextEditingController(text: widget.words);
  final _focus = FocusNode(), _steps = <_Step>[];
  late _In _in = _In.values[ark.choice('link in', 0).clamp(0, 2)];
  late bool _with = ark.choice('link words', true);
  late bool _round = widget.bubbles && ark.choice('link bubble', false);
  Timer? _soon;
  String _asked = '', _wrong = '', _busy = '';
  List<Hit<Verse>> _verses = const [];
  List<Titled> _titles = const [];
  List<Hit<Titled>> _found = const [];
  Index<Titled>? _index; // of the titles, and the years' lists
  Map<String, List<Titled>> _years = const {};
  bool _closed = false, _all = false;
  int _done = 0;

  /// Of the text that's open: the first and last line taken.
  (int, int)? _took;
  Future<String>? _name;
  String _shown = '';

  Ark get ark => widget.ark;
  Shelf get shelf => ark.shelf;

  @override
  void initState() {
    super.initState();
    _focus.requestFocus();
    _load().then((_) => _look());
    ark.bible?.prepare().then((_) => _look()).ignore();
  }

  @override
  void dispose() {
    _closed = true;
    _soon?.cancel();
    _words.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final years = await shelf.years(), here = await shelf.titles();
    if (_closed) return;
    _years = {...years};
    _titles = here;
    await _sort();
  }

  Future<void> _sort() async => _index = await titleIndexSoon([..._titles, for (final y in _years.values) ...y]);

  void _typed() {
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 130), _look);
  }

  void _look() {
    if (_closed) return;
    final q = _words.text.trim();
    setState(() {
      if (q != _asked) _wrong = '';
      _asked = q;
      _verses = _in == _In.pubs || q.length < 3 || ark.bible == null ? const [] : ark.bible!.search(_words.text, most: 60);
      _found = _in == _In.bible ? const [] : _titled(q);
    });
    // A year's own list is small, and kept from then on.
    final a = Asked.read(q);
    if (_in != _In.bible && a.year != null && a.words.length > 2 && a.magazine) {
      for (final s in {for (final s in a.symbols.isEmpty ? const ['w', 'g'] : a.symbols) s == 'wp' ? 'w' : s}) {
        if ((s == 'w' || s == 'g') && !_years.containsKey('$s|${a.year}') && a.year! > 1969 && a.year! <= DateTime.now().year) unawaited(_year(s, a.year!));
      }
    }
  }

  List<Hit<Titled>> _titled(String q) {
    final a = Asked.read(q);
    if (a.words.length < 2) return const [];
    // One that's here says where it is; the same from a list says it again.
    return _index == null ? const [] : bestIn(_index!, a.words, most: 40, where: a.fits);
  }

  final _asking = <String>{};
  Future<void> _year(String s, int y) async {
    if (!_asking.add('$s|$y')) return;
    setState(() => _busy = 'Looking through $y');
    try {
      final got = await shelf.year(s, y);
      if (_closed) return;
      _years['$s|$y'] = got;
      await _sort();
    } on ShelfError catch (e) {
      _asking.remove('$s|$y');
      if (!_closed) _wrong = e.message;
    } catch (_) {
      _asking.remove('$s|$y');
    }
    if (_closed) return;
    _busy = '';
    _look();
  }

  static List<(String, int)> _lists() => [for (var y = DateTime.now().year; y > 1969; y--) ...[('w', y), if (y > 1979) ('g', y)]];
  List<(String, int)> get _left => [for (final l in _lists()) if (!_years.containsKey('${l.$1}|${l.$2}')) l];

  /// All the years, the newest first, two at a time: jw.org slows down for more.
  Future<void> _every() async {
    final left = _left, all = left.length;
    var i = 0;
    setState(() {
      _all = true;
      _done = 0;
      _wrong = '';
    });
    Future<void> worker() async {
      while (i < all && !_closed && _all) {
        final (s, y) = left[i++];
        try {
          final got = await shelf.year(s, y);
          if (_closed) return;
          _years['$s|$y'] = got;
        } on NotOffered {
          _years['$s|$y'] = const [];
        } on ShelfError catch (e) {
          if (!_closed) setState(() => _wrong = e.message);
          _all = false;
          return;
        } catch (_) {} // one that can't be read is tried again next time
        if (_closed) return;
        _done++;
        // Not after each: it's a lot to sort by the end.
        if (_done % 8 == 0 || i >= all) await _sort();
        _look();
      }
    }

    await Future.wait([worker(), worker()]);
    if (!_closed) setState(() => _all = false);
  }

  /// Does what takes a moment, and says so.
  Future<void> _wait(String what, Future<void> Function() f) async {
    if (_busy.isNotEmpty && !_busy.startsWith('Looking')) return;
    setState(() {
      _busy = what;
      _wrong = '';
    });
    try {
      await f();
    } on ShelfError catch (e) {
      _wrong = e is NotOffered ? 'jw.org has no file of that one that Ark can read.' : e.message;
    } catch (_) {
      _wrong = 'That couldn\'t be opened.';
    }
    if (!_closed) setState(() => _busy = '');
  }

  void _go(_Step to) {
    _focus.unfocus();
    setState(() {
      _steps.add(to);
      _begin();
    });
  }

  void _back() => setState(() {
        _steps.removeLast();
        _begin();
      });

  /// What's taken when a text opens, and how it's called.
  void _begin() {
    final s = _steps.lastOrNull;
    _took = switch (s) {
      _Verses(:final from?, :final to) => (_verse(s, from), _verse(s, to ?? from)),
      _Reading(:final at) when at.isNotEmpty => (_lines(s).indexOf(at.first), _lines(s).indexOf(at.last)),
      _ => null,
    };
    if (_took case (final a, final b) when a < 0 || b < a) _took = null;
    _call();
  }

  int _verse(_Verses s, int v) => _numbers(s).indexOf(v);
  List<int> _numbers(_Verses s) => [...?ark.bible?.chapter(s.book, s.chapter).keys.where((v) => v > 0)];
  final _kept = Expando<List<Block>>();
  List<Block> _lines(_Reading s) => _kept[s] ??= [for (final b in s.article.blocks) if (b.kind != BlockKind.picture && b.kind != BlockKind.answer && b.text.trim().isNotEmpty) b];

  List<Block> _chosen(_Reading s) => _took == null ? const [] : _lines(s).sublist(_took!.$1, _took!.$2 + 1);

  void _call() {
    final s = _steps.lastOrNull;
    _name = switch (s) {
      final _Verses v => Future.value(_cited(v)),
      final _Reading r => Written.of(shelf, r.publication, r.document, r.article, r.name, _chosen(r)).onError((_, _) => null).then((n) => n ?? Written.all(r.publication, r.article, r.name, const []).firstOrNull ?? publicationName(r.publication)),
      _ => null,
    };
    final asked = _name;
    if (asked == null) return;
    asked.then((n) => mounted && _name == asked ? setState(() => _shown = n) : null, onError: (Object _) {});
  }

  String _cited(_Verses s) {
    final all = _numbers(s), t = _took;
    if (all.isEmpty) return Cite(s.book, s.chapter, [(s.from ?? 1, s.to ?? s.from ?? 1)], 0, 0).name;
    return Cite(s.book, s.chapter, [t == null ? (all.first, all.last) : (all[t.$1], all[t.$2])], 0, 0).name;
  }

  void _take(int i) {
    HapticFeedback.selectionClick();
    setState(() {
      _took = switch (_took) {
        null => (i, i),
        (final a, final b) when a == b && a == i => null,
        (final a, final b) when i >= a && i <= b => (i, i),
        (final a, final b) => (min(a, i), max(b, i)),
      };
      _call();
    });
  }

  static String _tidy(String s) => s.replaceAll(RegExp('[\u200b\u2060\ufeff]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

  List<String> _quoted(_Step s) {
    if (!_with || _took == null) return const [];
    final (a, b) = _took!;
    if (s is _Reading) return [for (final l in _lines(s).sublist(a, b + 1)) _tidy(l.text)];
    if (s is! _Verses) return const [];
    final text = ark.bible!.chapter(s.book, s.chapter), all = _numbers(s).sublist(a, b + 1);
    return [_tidy([for (final v in all) all.length == 1 ? text[v]! : '$v ${text[v]}'].join(' '))];
  }

  Future<void> _put() async {
    final s = _steps.lastOrNull, name = _name;
    if (s == null || name == null) return;
    final words = _quoted(s), to = _place(s);
    await _wait('Working out how to write it', () async {
      final n = await name;
      if (mounted) Navigator.pop<Found>(context, (name: n, words: words, to: _round ? _aim(n, to) : null));
    });
  }

  /// The place that's open, as far as it's taken.
  Object? _place(_Step s) {
    if (s is _Verses) return citesIn(_cited(s)).firstOrNull;
    if (s is! _Reading) return null;
    final pids = [for (final b in _chosen(s)) ?b.pid];
    return PubCite(s.publication, s.name, document: s.document, first: pids.firstOrNull, last: pids.lastOrNull);
  }

  /// Named as it's written, and to the very place where that's known.
  Object? _aim(String name, Object? to) => to is PubCite ? to.named(name) : to ?? ark.refs(name).firstOrNull?.to;

  /// Straight in, as it's found.
  void _now(String name, List<String> words) => Navigator.pop<Found>(context, (name: name, words: _with ? words : const [], to: _round ? _aim(name, null) : null));

  void _openVerses(int book, int chapter, [int? from, int? to]) => _go(_Verses(book, chapter, from, to, '${books[book - 1].name} $chapter'));

  Future<void> _openArticle(String publication, int document, String title) => _wait('Opening', () async {
        final v = await shelf.full(publication), a = await shelf.article(v, document);
        if (!_closed) _go(_Reading(publication, document, a, title, const [], publicationName(publication)));
      });

  Future<void> _openIssue(String publication) => _wait('Opening ${publicationName(publication)}', () async {
        final v = await shelf.full(publication);
        if (!_closed) _go(_Inside(v, publicationName(publication)));
      });

  Future<void> _openTitled(Titled t) {
    if (t.document case final d?) return _openArticle(t.publication, d, t.title);
    return _wait('Opening ${publicationName(t.publication)}', () async {
      final v = await shelf.full(t.publication), at = best(v.contents.map((c) => Titled(t.publication, c.title, c.document)), t.title, most: 1).firstOrNull;
      if (_closed) return;
      if (at == null) return _go(_Inside(v, publicationName(t.publication)));
      final a = await shelf.article(v, at.document!);
      if (!_closed) _go(_Reading(t.publication, at.document!, a, at.title, const [], publicationName(t.publication)));
    });
  }

  Future<void> _openCite(PubCite c) => _wait('Opening ${publicationName(c.publication)}', () async {
        final q = await shelf.find(c);
        if (!_closed) _go(_Reading(q.publication, q.document, q.article, q.title.isEmpty ? publicationName(q.publication) : q.title, q.blocks, publicationName(q.publication)));
      });

  Future<void> _fetch(String publication) => _wait('Fetching ${publicationName(publication)}', () async {
        await shelf.full(publication);
        _titles = await shelf.titles();
        await _sort();
        if (!_closed) _look();
      });

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), step = _steps.lastOrNull;
    return PopScope(
      canPop: step == null,
      onPopInvokedWithResult: (went, _) => went ? null : _back(),
      child: CallbackShortcuts(
        bindings: {if (step is _Verses || step is _Reading) const SingleActivator(LogicalKeyboardKey.enter): _put},
        child: SizedBox(
          height: min(640, MediaQuery.sizeOf(context).height * .82),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _top(look, step),
            Expanded(
              child: Swap(
                from: .985,
                ms: 220,
                align: Alignment.topCenter,
                child: KeyedSubtree(
                  key: ValueKey(step),
                  child: switch (step) {
                    null => _results(look),
                    final _Inside s => _contents(look, s),
                    final _Verses s => _text(look, _numbers(s).length, (i) => _numbersText(s, i, look)),
                    final _Reading s => _text(look, _lines(s).length, (i) => _blockText(_lines(s)[i], look)),
                  },
                ),
              ),
            ),
            AnimatedSize(duration: takes(context, 200), curve: Curves.easeOutCubic, alignment: Alignment.topCenter, child: _foot(look, step)),
          ]),
        ),
      ),
    );
  }

  Widget _top(Look look, _Step? step) {
    if (step != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(6, 0, 18, 8),
        child: Row(children: [
          IconButton(tooltip: 'Back to the results', icon: const Icon(Icons.arrow_back_rounded), onPressed: _back),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(step.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink)),
              Text(step.under, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: look.quiet)),
            ]),
          ),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SearchPill(inset: true, hint: 'Verse, words, article, date, page', controller: _words, focus: _focus, onChanged: (_) => _typed(), onSubmitted: (_) {
          _soon?.cancel();
          _look();
          _first?.call();
        }),
        const SizedBox(height: 10),
        Segments<_In>(
          all: const [(_In.all, 'Everything', null), (_In.bible, 'Bible', Icons.menu_book_rounded), (_In.pubs, 'Publications', Icons.auto_stories_rounded)],
          chosen: _in,
          onPick: (v) {
            _in = v;
            ark.choose('link in', v.index);
            _look();
          },
        ),
      ]),
    );
  }

  /// What Enter opens.
  VoidCallback? _first;

  Widget _results(Look look) {
    final q = _asked, a = Asked.read(q), rows = <Widget Function()>[], bible = ark.bible;
    _first = null;
    void heading(String t) => rows.add(() => Padding(padding: const EdgeInsets.fromLTRB(22, 12, 22, 4), child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: look.quiet))));
    void row(IconData icon, int tone, String title, String under, VoidCallback tap, {VoidCallback? now, bool words = false, Set<String> mark = const {}}) {
      _first ??= tap;
      rows.add(() => _Row(icon: icon, tone: tone, title: title, under: under, onTap: tap, onNow: now, words: words, mark: mark));
    }

    if (_wrong.isNotEmpty) rows.add(() => _note(look, _wrong));
    if (q.length < 2) return _start(look);

    // What was typed as a scripture, or a chapter of one.
    final cited = _in == _In.pubs ? const <Cite>[] : ark.cites(q).take(4).toList();
    for (final c in cited) {
      final (from, to) = c.verses.first;
      final text = bible?.chapter(c.book, c.chapter), last = to >= 999 ? text?.keys.lastOrNull ?? from : to, all = c.verses.length > 1;
      row(Icons.menu_book_rounded, 4, c.name, _tidy(text?[from] ?? ''), () => _openVerses(c.book, c.chapter, from, last), now: () => _now(c.name, [
            if (text != null) _tidy([for (final v in text.entries) if (c.has(v.key)) all || from != last ? '${v.key} ${v.value}' : v.value].join(' ')),
          ]));
    }
    var aimed = cited.isNotEmpty;
    if (cited.isEmpty && _in != _In.pubs) {
      if (a.symbols.isEmpty) {
        for (final s in spotsOf(ark, q)) {
          aimed = true;
          final v = s.verse, last = s.to ?? v, text = v == null ? null : bible?.chapter(s.book, s.chapter);
          row(Icons.menu_book_rounded, 4, spotName(s), v == null ? 'Choose the verses' : _tidy(text?[v] ?? ''), () => _openVerses(s.book, s.chapter, v, last), now: v == null ? null : () => _now(spotName(s), [
                if (text != null) _tidy([for (final e in text.entries) if (e.key >= v && e.key <= last!) last == v ? e.value : '${e.key} ${e.value}'].join(' ')),
              ]));
        }
      }
      if (!aimed) {
        for (final t in topicsFor(q)) {
          for (final c in t.item.at.take(2)) {
            final (from, to) = c.verses.first;
            row(Icons.menu_book_rounded, 4, t.item.name, c.name, () => _openVerses(c.book, c.chapter, from, to), now: () => _now(c.name, const []));
          }
        }
      }
    }

    if (_in != _In.bible) _places(q, a, row);
    final some = aimed ? const <Hit<Titled>>[] : _found.take(_in == _In.all ? 6 : 40).toList();
    if (some.isNotEmpty) heading('Articles');
    for (final Hit(item: t, :words) in some) {
      final it = t.publication.startsWith('it');
      row(it ? Icons.travel_explore_rounded : _icon(t.publication), it ? 3 : _tone(t.publication), t.title, publicationName(t.publication), () => _openTitled(t), mark: words);
    }
    if (_verses.isNotEmpty && !aimed) {
      heading('In the Bible');
      for (final Hit(item: v, words: found) in _verses.take(_in == _In.all ? 8 : 60)) {
        final name = '${books[v.book - 1].name} ${v.chapter}:${v.verse}';
        if (v.verse == 0) continue;
        row(Icons.menu_book_rounded, 4, name, _tidy(v.text), () => _openVerses(v.book, v.chapter, v.verse), now: () => _now(name, [_tidy(v.text)]), words: true, mark: found);
      }
    }
    if (rows.isEmpty || _first == null) rows.add(() => _note(look, _in == _In.bible && bible == null ? 'Words can be searched once a Bible is on this device. A place such as Romans 12:2 works already.' : 'Nothing found for that yet.'));
    if (_in != _In.bible && a.words.length > 1) rows.add(() => _further(look, a));
    return ListView.builder(padding: const EdgeInsets.only(bottom: 12), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, itemCount: rows.length, itemBuilder: (_, i) => rows[i]());
  }

  static int _tone(String publication) => switch (publication.split('|').first) { 'w' || 'wp' => 1, 'g' => 0, 'mwb' => 5, 'it' => 3, _ => 2 };
  static IconData _icon(String publication) => switch (publication.split('|').first) { 'w' || 'wp' || 'g' => Icons.auto_stories_rounded, 'sjj' => Icons.music_note_rounded, 'mwb' => Icons.event_note_rounded, _ => Icons.book_rounded };

  /// Issues, pages and books: what can be said without a title.
  void _places(String q, Asked a, void Function(IconData, int, String, String, VoidCallback, {VoidCallback? now}) row) {
    final seen = <String>{}, exact = pubsIn(q).where((c) => c.end - c.start > q.length * .6).take(2);
    for (final c in exact) {
      seen.add(c.publication);
      row(_icon(c.publication), _tone(c.publication), c.name, publicationName(c.publication), () => _openCite(c), now: () => _now(c.name, const []));
    }
    final at = [if (a.page != null) 'page ${a.page}', if (a.part != null && !a.magazine) 'chapter ${a.part}', if (a.from != null) 'paragraph ${a.from}${a.to == a.from ? '' : '-${a.to}'}'].join(', ');
    void place(String key) {
      if (!seen.add(key)) return;
      final said = at.isEmpty ? 'See what\'s in it' : '${at[0].toUpperCase()}${at.substring(1)}';
      row(_icon(key), _tone(key), publicationName(key), said, a.page == null && a.part == null ? () => _openIssue(key) : () => _openCite(PubCite(key, publicationName(key), page: a.page, pageTo: a.pageTo, part: a.magazine ? null : a.part, from: a.from, to: a.to)));
    }

    // Words as well: then it's an article that's asked for, not all the issues.
    if (a.words.length < 2 || a.month != null) a.issues(DateTime.now()).take(26).forEach(place);
    for (final s in a.symbols) {
      if (!const {'w', 'wp', 'g', 'mwb'}.contains(s) && (a.words.length < 2 || !s.startsWith('it'))) place('$s|0');
    }
    if (a.words.length > 2 && a.symbols.isEmpty) {
      for (final s in pubsNamed(a.words)) {
        place('$s|0');
      }
    }
  }

  Widget _note(Look look, String t) => Padding(padding: const EdgeInsets.fromLTRB(24, 18, 24, 12), child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet)));

  /// Where else it can be looked for.
  Widget _further(Look look, Asked a) {
    final left = _left.length, magazines = a.symbols.isEmpty || a.symbols.any(const {'w', 'wp', 'g'}.contains), insight = !_titles.any((t) => t.publication.startsWith('it|')) && (a.symbols.isEmpty || a.symbols.any((s) => s.startsWith('it')));
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (insight) Padding(padding: const EdgeInsets.only(bottom: 8), child: Align(alignment: Alignment.centerLeft, child: Pill('Also look in Insight (23 MB, once)', icon: Icons.travel_explore_rounded, onTap: () => _fetch('it|0')))),
        if (magazines && _all)
          Row(children: [
            Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(minHeight: 6, value: _done / max(1, _done + left), color: look.accent, backgroundColor: look.some))),
            TextButton(onPressed: () => setState(() => _all = false), child: const Text('Stop')),
          ])
        else if (magazines && left > 0)
          Align(alignment: Alignment.centerLeft, child: Pill('Also look in every year\'s magazines', icon: Icons.manage_search_rounded, onTap: _every)),
        if (magazines && left > 0) Padding(padding: const EdgeInsets.fromLTRB(4, 6, 4, 0), child: Text('It fetches the lists of articles from jw.org, back to 1970. That takes a few minutes the first time; after that they\'re here.', style: TextStyle(fontSize: 13, height: 1.4, color: look.quiet))),
      ]),
    );
  }

  /// Before anything is typed: what can be, and what was read last.
  Widget _start(Look look) {
    final tries = switch (_in) {
      _In.bible => const ['Romans 12:2', 'Ps 83:18', 'love never fails'],
      _In.pubs => const ['w17.02 p. 14 ¶2', 'Watchtower December 15 1991', 'Insight Faith', 'Awake 1995'],
      _In.all => const ['Romans 12:2', 'love never fails', 'Watchtower 2017 page 14', 'Insight Faith'],
    };
    final read = _in == _In.bible ? const <Widget>[] : [
      for (final r in ark.reading.where((r) => !r.at.isBible && r.at.document != null && !isOwnPlace(r.at.publication)).take(5))
        _Row(icon: _icon(r.at.publication), tone: _tone(r.at.publication), title: r.title, under: publicationNameOf(r.at), onTap: () => _openArticle(r.at.publication, r.at.document!, r.title)),
    ];
    return ListView(padding: const EdgeInsets.only(bottom: 12), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in tries)
            Pill(t, onTap: () {
              _words.text = t;
              _words.selection = TextSelection.collapsed(offset: t.length);
              _look();
            }),
        ]),
      ),
      if (read.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(22, 14, 22, 4), child: Text('Read lately', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: look.quiet))),
      ...read,
    ]);
  }

  Widget _contents(Look look, _Inside s) {
    final all = s.volume.contents;
    if (all.isEmpty) return _note(look, 'It doesn\'t say what\'s in it. Add a page number to what you typed.');
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: all.length,
      itemBuilder: (_, i) => _Row(icon: _icon(s.volume.key), tone: _tone(s.volume.key), title: all[i].title, under: '', onTap: () => _openArticle(s.volume.key, all[i].document, all[i].title)),
    );
  }

  TextStyle _style(Look look) => TextStyle(fontFamily: ark.face, fontSize: min(ark.letters, 20) * .92, height: 1.45, color: look.ink, letterSpacing: 0);

  Widget _numbersText(_Verses s, int i, Look look) {
    final v = _numbers(s)[i], style = _style(look);
    return Text.rich(TextSpan(children: [TextSpan(text: '$v  ', style: TextStyle(fontFamily: round, fontSize: style.fontSize! * .8, fontWeight: FontWeight.w800, color: look.accent)), TextSpan(text: _tidy(ark.bible!.chapter(s.book, s.chapter)[v]!))]), style: style);
  }

  Widget _blockText(Block b, Look look) {
    final style = _style(look), t = _tidy(b.text);
    return Text(b.number == null ? t : '${b.number}  $t', style: switch (b.kind) {
      BlockKind.heading => style.copyWith(fontSize: style.fontSize! * 1.25, fontWeight: FontWeight.w700),
      BlockKind.subheading => style.copyWith(fontWeight: FontWeight.w700, color: look.accent),
      BlockKind.small || BlockKind.caption || BlockKind.question => style.copyWith(fontSize: style.fontSize! * .86, color: look.quiet),
      _ => style,
    });
  }

  final _here = GlobalKey();

  /// Lines to take one or more of, opened at what's taken.
  Widget _text(Look look, int count, Widget Function(int) line) {
    if (count == 0) return _note(look, 'The words can be seen once a Bible is on this device.');
    final start = _starts[_steps.last] ??= max(0, (_took?.$1 ?? 0) - 1);
    Widget at(int i) {
      final on = _took != null && i >= _took!.$1 && i <= _took!.$2, first = on && i == _took!.$1, last = on && i == _took!.$2;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Semantics(
          button: true,
          selected: on,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _take(i),
            child: AnimatedContainer(
              duration: takes(context, 170),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: on ? look.much.withValues(alpha: look.dark ? .55 : .6) : look.much.withValues(alpha: 0), borderRadius: BorderRadius.vertical(top: Radius.circular(first ? 14 : 0), bottom: Radius.circular(last ? 14 : 0))),
              child: line(i),
            ),
          ),
        ),
      );
    }

    return CustomScrollView(center: _here, slivers: [
      SliverList.builder(itemCount: start, itemBuilder: (_, i) => at(start - 1 - i)),
      SliverList.builder(key: _here, itemCount: count - start, itemBuilder: (_, i) => at(start + i)),
      const SliverToBoxAdapter(child: SizedBox(height: 14)),
    ]);
  }

  final _starts = Expando<int>();

  Widget _foot(Look look, _Step? step) {
    final ready = step is _Verses || step is _Reading, busy = _busy.isNotEmpty;
    return Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: look.line.withValues(alpha: .7)))),
      padding: const EdgeInsets.fromLTRB(20, 8, 14, 12),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (busy) Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(children: [SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2.4, color: look.accent)), const SizedBox(width: 10), Expanded(child: Text(_busy, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: look.quiet)))])),
        if (step != null && _wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(_wrong, style: TextStyle(fontSize: 14, color: look.ink))),
        if (widget.bubbles)
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 2, right: 6),
            child: Segments<bool>(
              all: const [(false, 'As words', Icons.link_rounded), (true, 'As a bubble', Icons.bubble_chart_outlined)],
              chosen: _round,
              onPick: (v) {
                setState(() => _round = v);
                ark.choose('link bubble', v);
              },
            ),
          ),
        MergeSemantics(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _turn,
            child: Row(children: [Expanded(child: Text('Put its words below as a quote', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: look.ink))), Switch(value: _with, onChanged: (_) => _turn())]),
          ),
        ),
        if (ready)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              Expanded(child: Text(_shown, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: look.accent))),
              const SizedBox(width: 10),
              FilledButton.icon(onPressed: _put, icon: const Icon(Icons.add_link_rounded, size: 20), label: const Text('Insert')),
            ]),
          ),
      ]),
    );
  }

  void _turn() {
    setState(() => _with = !_with);
    ark.choose('link words', _with);
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.tone, required this.title, required this.under, required this.onTap, this.onNow, this.words = false, this.mark = const {}});
  final IconData icon;
  final int tone;
  final String title, under;
  final Set<String> mark;
  final VoidCallback onTap;
  final VoidCallback? onNow;

  /// Its own words are what was looked for: more of them, in the reading
  /// letters, with [mark] standing out.
  final bool words;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), style = words ? TextStyle(fontFamily: serif, fontSize: 16, height: 1.35, color: look.ink) : TextStyle(fontSize: 14, height: 1.35, color: look.quiet);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 9, 4, 9),
          child: Row(crossAxisAlignment: words ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
            Sign(icon, tone: tone),
            const SizedBox(width: 13),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(marked(title, words ? const {} : mark, TextStyle(fontSize: words ? 14 : 16, height: 1.25, fontWeight: FontWeight.w700, color: words ? look.accent : look.ink), look), maxLines: 2, overflow: TextOverflow.ellipsis),
                if (under.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text.rich(marked(under, words ? mark : const {}, style, look), maxLines: words ? 4 : 2, overflow: TextOverflow.ellipsis)),
              ]),
            ),
            if (onNow != null) IconButton(tooltip: 'Insert $title', icon: Icon(Icons.add_circle_rounded, color: look.accent), onPressed: onNow) else const SizedBox(width: 10),
          ]),
        ),
      ),
    );
  }
}
