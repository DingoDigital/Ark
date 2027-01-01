import 'dart:async';
import 'dart:math';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' hide Rule, Line, Leaf, Block;

import 'ark.dart';
import 'bubble.dart' show insertBubbles, partAt, plain, refOn;
import 'inside.dart' show blockOf;
import 'cover.dart';
import 'go.dart';
import 'jw/place.dart';
import 'look.dart';
import 'loose.dart' show PageControl;
import 'marking.dart' show Words;
import 'motion.dart';
import 'parts.dart';
import 'delve_view.dart';
import 'reader/article.dart';
import 'reader/jwpub.dart';
import 'reader/quote.dart';
import 'reader/seek.dart';
import 'reader/shelf.dart';
import 'rich.dart' show Bubble, Placed;
import 'scripture.dart';
import 'find_page.dart' show marked, spotsOf;
import 'reader/bible.dart' show Verse;
import 'search.dart';
import 'topics.dart';
import 'study.dart';
import 'writing.dart';
import 'wrong.dart';

/// What was found: how it's written, and its own words if they come along. [to]
/// is the place itself when it goes in as a bubble.
typedef Found = ({String name, List<String> words, Object? to});

/// Where a note goes, and the words there it hangs on, if any were chosen.
typedef Spot = ({Put put, List<Words> words, Map<int, List<bool>> solid, String quote});

/// Asks where a note goes: a verse, an article, a paragraph or words in it, in
/// the window that finds things to link to. Chosen words get a highlight in the
/// note's [colour], as they do on the page itself.
Future<({Put put, String quote})?> placeNote(BuildContext context, Ark ark, {int colour = 0, String about = ''}) async {
  final got = await lift<Spot>(context: context, width: 600, builder: (context) => LinkFinder(ark: ark, placing: true, about: about));
  if (got == null) return null;
  if (got.words.isEmpty) return (put: got.put, quote: '');
  final c = colour > 0 ? colour : ark.ink;
  return (put: got.put.on(await ark.highlight(got.put, got.words, c, solid: got.solid, keep: false), c), quote: got.quote);
}

/// Asks for a scripture or a place in a publication, and writes it where the
/// cursor is. It's plain text, so JW Library shows it too; Ark makes it
/// something to tap.
Future<void> putLink(BuildContext context, Sheet sheet) async {
  final ark = Go.of(context).ark, c = sheet.control, plain = c.document.toPlainText();
  final had = c.selection;
  // On a reference that's written already: then it's about that one.
  if (had.isValid) {
    final on = refOn(ark, plain, had.isCollapsed ? had.start : (had.start + had.end) ~/ 2);
    if (on != null && (had.isCollapsed || had.start == on.at.start && had.end == on.at.end)) return editRef(context, sheet, on.at.start, on.at.end - on.at.start, on.to);
  }
  final chosen = had.isValid && !had.isCollapsed ? plain.substring(had.start, min(had.end, plain.length)).trim() : '';
  final got = await lift<Found>(context: context, width: 600, builder: (context) => LinkFinder(ark: ark, bubbles: sheet.home.isNotEmpty, words: chosen.length < 80 && !chosen.contains('\n') ? chosen : ''));
  if (!context.mounted) return;
  if (got != null) writeLink(c, had, got);
  sheet.focus.requestFocus();
}

/// Opens the window at the reference that's written at [from], to make it more
/// exact or lead it somewhere else. Everything around it stays.
Future<void> editRef(BuildContext context, Sheet sheet, int from, int length, Object to) async {
  final ark = Go.of(context).ark, c = sheet.control, was = c.document.toPlainText().substring(from, from + length), bubble = switch (partAt(c, from)) { Bubble() || Placed() => true, _ => false }, name = bubble ? Bubble(to).name : was;
  final got = await lift<Found>(context: context, width: 600, builder: (context) => LinkFinder(ark: ark, bubbles: sheet.home.isNotEmpty || bubble, start: to, name: name, round: bubble));
  if (!context.mounted) return;
  if (got != null) {
    // Something may have come from another device meanwhile.
    final now = c.document.toPlainText();
    var at = from;
    if (at + length > now.length || now.substring(at, at + length) != was) at = now.indexOf(was);
    if (at < 0) return say(context, 'The text changed meanwhile, so the reference stays as it is.');
    rewriteRef(c, at, length, got, name: name, bubble: bubble);
  }
  sheet.quiet.value++;
  if (!sheet.reading.value) sheet.focus.requestFocus();
}

/// Puts [got] in place of the reference at [from]. One that stays what it was
/// isn't touched, also when its words go under it.
void rewriteRef(QuillController c, int from, int length, Found got, {required String name, required bool bubble}) {
  var end = from + length;
  if (got.name != name || (got.to != null) != bubble) {
    final put = got.to == null ? got.name : blockOf(Bubble(plain(got.to!)));
    end = from + (put is String ? put.length : 1);
    // One that lies free on the page stays where it lies.
    if (partAt(c, from) case final Placed p when c is PageControl) {
      put is String ? c.unplace(from) : c.place(Placed(p.id, Bubble(plain(got.to!)), x: p.x, y: p.y, w: p.w), had: from, count: 1, to: from);
      if (put is String) c.replaceText(from, 0, put, null);
    } else {
      c.replaceText(from, length, put, TextSelection.collapsed(offset: end));
    }
  }
  if (got.words.isNotEmpty) _quote(c, end, got.words);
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

/// A word that was chosen: its line, its number there and its letters.
typedef _Word = ({int line, int n, int from, int to});

/// One step into it: what an issue has in it, or a text to choose from.
sealed class _Step {
  const _Step(this.title, this.under);
  final String title, under;
}

class _Verses extends _Step {
  const _Verses(this.book, this.chapter, this.from, this.to, String title) : super(title, 'Tap a verse, or several');
  final int book, chapter;
  final int? from, to;
}

class _Inside extends _Step {
  const _Inside(this.volume, String title, {this.now}) : super(title, 'Choose an article');
  final Volume volume;

  /// The article it was opened from.
  final int? now;
}

/// The books of the Bible, and the chapters of one.
class _Books extends _Step {
  const _Books() : super('The Bible', 'Choose a book');
}

class _Chapters extends _Step {
  const _Chapters(this.book, String title) : super(title, 'Choose a chapter');
  final int book;
}

/// A magazine, year by year.
class _Years extends _Step {
  const _Years(this.symbol, String title) : super(title, 'Choose a year');
  final String symbol;
}

/// Publications to choose from: of a kind, or of a year.
class _Some extends _Step {
  const _Some(this.all, String title) : super(title, 'Choose one');
  final List<String> all;
}

/// What can be looked into for its words.
class _Deep extends _Step {
  const _Deep() : super('Find a sentence', 'Choose where Ark should look');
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
  const LinkFinder({super.key, required this.ark, this.words = '', this.bubbles = false, this.placing = false, this.about = '', this.start, this.name = '', this.round = false});

  /// The reference that's being changed: where it leads, how it's written, and
  /// whether it's a bubble.
  final Object? start;
  final String name;
  final bool round;

  /// Whether it's to say where a note goes, and what's said about that.
  final bool placing;
  final String about;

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
  late bool _with = !_edits && ark.choice('link words', true);
  late bool _round = _edits ? widget.round : widget.bubbles && ark.choice('link bubble', false);
  Timer? _soon;
  String _asked = '', _wrong = '', _busy = '';
  List<Hit<Verse>> _verses = const [];
  List<Titled> _titles = const [];
  List<Hit<Titled>> _found = const [];
  Index<Titled>? _index; // of the titles, and the years' lists
  Map<String, List<Titled>> _years = const {};
  bool _closed = false, _all = false;
  int _done = 0;

  /// The words of what was read here, and this week's two meetings.
  Index<Para>? _read;

  /// Where it says what was typed, and whether it's still looking.
  List<Told> _told = const [];
  String _tellingOf = '';
  StreamSubscription<List<Told>>? _telling;

  /// The same in the one publication that's open.
  List<Told> _inside = const [];
  int _insides = 0;
  List<Meeting> _week = const [];

  /// What's typed to find something in the publication that's open.
  final _within = TextEditingController();

  /// Of the text that's open: the first and last line taken.
  (int, int)? _took;

  /// And the first and last word, when it isn't all of them.
  (_Word, _Word)? _part;
  Future<String>? _name;
  String _shown = '';

  Ark get ark => widget.ark;
  Shelf get shelf => ark.shelf;

  /// Whether it changes a reference that's there: then it opens right at it,
  /// and as long as that's what's taken, it keeps the way it's written.
  bool get _edits => widget.start != null;
  _Step? _was;
  (int, int)? _wasTook;
  bool _opening = false;

  Future<void> _reopen() async {
    final to = widget.start;
    if (to is Cite) {
      final (a, z) = to.verses.isEmpty ? (1, 1) : to.verses.first;
      final all = ark.bible?.chapter(to.book, to.chapter).keys.lastOrNull;
      final s = _Verses(to.book, to.chapter, to.verses.isEmpty ? null : a, z >= 999 ? all ?? a : z, '${books[to.book - 1].name} ${to.chapter}');
      _was = s;
      _steps.add(s);
      _begin();
      _wasTook = _took;
      _halves(s, to);
      _call();
    } else if (to is PubCite) {
      _opening = true;
      await WidgetsBinding.instance.endOfFrame;
      if (_closed) return;
      await _openCite(to);
      if (_closed) return;
      if (_steps.lastOrNull case final _Reading s) {
        _was = s;
        _wasTook = _took;
        _call();
      } else {
        // Not found there any more: what it's in helps more than nothing.
        final why = _wrong;
        await _openIssue(to.publication);
        if (!_closed) _wrong = why;
      }
      if (!_closed) setState(() => _opening = false);
    }
  }

  /// Takes the a or b that a reference says.
  void _halves(_Verses s, Cite c) {
    final t = _took;
    if (t == null || c.letters.isEmpty) return;
    final all = _numbers(s), a = c.part(all[t.$1], _raw(s, t.$1)), z = c.part(all[t.$2], _raw(s, t.$2));
    if (a == null && z == null) return;
    final from = _wordBy(s, t.$1, a?.$1 ?? 0), to = _wordBy(s, t.$2, (z?.$2 ?? _raw(s, t.$2).length) - 1);
    if (from != null && to != null) _part = (from, to);
  }

  @override
  void initState() {
    super.initState();
    _edits ? _reopen().ignore() : _focus.requestFocus();
    _load().then((_) => _look());
    ark.bible?.prepare().then((_) => _look()).ignore();
    shelf.week(DateTime.now()).then((w) => _closed ? null : setState(() => _week = w)).ignore();
    shelf.passages().then((p) {
      _read = p;
      _look();
    }).ignore();
    ark.delve.addListener(_dug);
  }

  @override
  void dispose() {
    _closed = true;
    _soon?.cancel();
    _telling?.cancel().ignore();
    ark.delve.removeListener(_dug);
    _words.dispose();
    _within.dispose();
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

  /// His own files are searched by their names and what's in them, here only.
  Future<void> _sort() async => _index = await titleIndexSoon([
        for (final f in ark.own) for (final p in f.parts) Titled(f.key, p.title, p.document),
        for (final t in _titles) if (!ark.isOwn(t.publication)) t,
        for (final y in _years.values) ...y,
      ]);

  void _typed() {
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 130), _look);
  }

  void _look() {
    if (_closed) return;
    final q = _words.text.trim();
    setState(() {
      if (q != _asked) _wrong = '';
      _retry = null;
      _asked = q;
      _verses = _in == _In.pubs || q.length < 3 || ark.bible == null ? const [] : ark.bible!.search(_words.text, most: 60);
      _found = _in == _In.bible ? const [] : _titled(q);
    });
    _tell();
    // A year's own list is small, and kept from then on.
    final a = Asked.read(q);
    if (_in != _In.bible && a.year != null && a.words.length > 2 && a.magazine) {
      for (final s in {for (final s in a.symbols.isEmpty ? const ['w', 'g'] : a.symbols) s == 'wp' ? 'w' : s}) {
        if ((s == 'w' || s == 'g') && !_years.containsKey('$s|${a.year}') && a.year! > (s == 'w' ? 1949 : 1969) && a.year! <= DateTime.now().year) unawaited(_year(s, a.year!));
      }
    }
  }

  /// More was looked into: it may be in there.
  int _dugAt = 0;
  void _dug() {
    final d = ark.delve;
    // Less and less often: each time everything is looked through.
    if (_closed || d.done == _dugAt || d.busy && d.done < _dugAt * 2 + 12 && d.done > _dugAt) return;
    _dugAt = d.done;
    _tell(again: true);
  }

  /// Looks for the words themselves, a sentence somebody remembers.
  void _tell({bool again = false}) {
    final q = _asked, a = Asked.read(q);
    if (_tellingOf == '$q $_in' && !again) return;
    _tellingOf = '$q $_in';
    _telling?.cancel().ignore();
    _telling = null;
    if (_in == _In.bible || _wordsOf(q) < Telling.fewest) {
      _told = const [];
      return;
    }
    if (!again) _told = const [];
    Stream<List<Told>> both() async* {
      // As it stands: a sentence may have a year or the name of a magazine in it.
      var any = false;
      await for (final t in shelf.told(q)) {
        any = any || t.isNotEmpty;
        if (any) yield t;
      }
      if (!any && a.words != q && _wordsOf(a.words) >= Telling.fewest) yield* shelf.told(a.words, where: (k) => a.fits(Titled(k, '', null)));
    }

    _telling = both().listen((t) => _closed ? null : setState(() => _told = t), onError: (Object _) {}, onDone: () {
      _telling = null;
      if (!_closed) setState(() {});
    });
    ark.sayings.then((_) => !_closed && !_caughtUp ? _tell(again: _caughtUp = true) : null).ignore();
  }

  static bool _caughtUp = false;
  static int _wordsOf(String s) => wordsIn(s).length;

  /// Where the publication that's open says it.
  Future<void> _tellInside(String publication, String q) async {
    final n = ++_insides;
    if (_wordsOf(q) < Telling.fewest) {
      if (_inside.isNotEmpty) setState(() => _inside = const []);
      return;
    }
    try {
      await shelf.lookInto(publication, now: true);
      await for (final t in shelf.told(q, where: (k) => k == catalogued(publication), most: 12)) {
        if (_closed || n != _insides) return;
        setState(() => _inside = t);
      }
    } catch (_) {} // its titles can be searched all the same
  }

  List<Hit<Titled>> _titled(String q) {
    final a = Asked.read(q);
    if (a.words.length < 2) return const [];
    // One that's here says where it is; the same from a list says it again.
    return _index == null ? const [] : bestIn(_index!, a.words, most: 40, where: a.fits);
  }

  final _asking = <String>{}, _failed = <String, DateTime>{};
  Future<void> _year(String s, int y) async {
    // Not again and again without a connection.
    if (DateTime.now().difference(_failed['$s|$y'] ?? DateTime(2000)).inSeconds < 20) return;
    if (!_asking.add('$s|$y')) return;
    setState(() => _busy = 'Looking through $y');
    try {
      final got = await shelf.year(s, y);
      if (_closed) return;
      _years['$s|$y'] = got;
      await _sort();
    } on ShelfError catch (e) {
      _failed['$s|$y'] = DateTime.now();
      if (!_closed) _wrong = e.message;
      _retry = null;
    } catch (_) {
      _failed['$s|$y'] = DateTime.now();
    }
    _asking.remove('$s|$y');
    if (_closed) return;
    _busy = '';
    _look();
  }

  /// What's in the magazines, year by year, and in every book that says so
  /// without being fetched whole. Those that turned out not to are left alone.
  static final _bare = <String>{};
  List<(String, int)> get _left {
    final here = {for (final t in _titles) t.publication, for (final f in ark.own) f.key};
    return [
      for (final p in publications.values)
        if (p.text && p.sort != Sort.bible && !Asked.inIssues(p.symbol) && !here.contains('${p.symbol}|0') && !_bare.contains(p.symbol)) (p.symbol, 0),
      for (var y = DateTime.now().year; y > 1949; y--) ...[for (final s in [if (y > 1979) 'g', 'w']) if (!_years.containsKey('$s|$y')) (s, y)],
    ];
  }

  /// All of them, two at a time: jw.org slows down for more.
  Future<void> _every() async {
    final left = _left, all = left.length;
    var i = 0;
    setState(() {
      _all = true;
      _done = 0;
      _wrong = '';
      _retry = null;
    });
    final since = Stopwatch()..start();
    Future<void> worker() async {
      while (i < all && !_closed && _all) {
        final (s, y) = left[i++];
        try {
          if (y == 0) {
            await shelf.hands.take(() => shelf.full('$s|0'));
          } else {
            _years['$s|$y'] = await shelf.hands.take(() => shelf.year(s, y));
          }
          if (_closed) return;
        } on NotOffered {
          y == 0 ? _bare.add(s) : _years['$s|$y'] = const [];
        } on ShelfError catch (e) {
          if (!_closed) {
            setState(() {
              _wrong = e.message;
              _retry = null;
            });
          }
          _all = false;
          return;
        } catch (_) {
          _bare.add(s); // one that can't be read is tried again next time
        }
        if (_closed) return;
        _done++;
        // Not after each: it's a lot to sort by the end.
        if (i >= all || since.elapsedMilliseconds > 3000) {
          since.reset();
          _titles = await shelf.titles();
          await _sort();
          _look();
        } else {
          setState(() {});
        }
      }
    }

    await Future.wait([worker(), worker()]);
    _titles = await shelf.titles();
    if (!_closed) setState(() => _all = false);
  }

  /// Does what takes a moment, and says so.
  /// What didn't work, to try it again.
  VoidCallback? _retry;

  Future<void> _wait(String what, Future<void> Function() f) async {
    if (_busy.isNotEmpty && !_busy.startsWith('Looking')) return;
    setState(() {
      _busy = what;
      _retry = null;
      _wrong = '';
      _retry = null;
    });
    try {
      await f();
    } on ShelfError catch (e) {
      _wrong = e is NotOffered ? 'jw.org has no file of that one that Ark can read. If you have one, add it in the Library: then it\'s found here too.' : e.message;
      if (e is! NotOffered) _retry = () => _wait(what, f);
    } catch (e) {
      _wrong = 'That couldn\'t be opened. ${plainly(e)}';
      _retry = () => _wait(what, f);
    }
    if (!_closed) setState(() => _busy = '');
  }

  void _go(_Step to) {
    _focus.unfocus();
    _within.clear();
    setState(() {
      _wrong = '';
      _retry = null;
      _steps.add(to);
      _begin();
    });
  }

  /// In place of what's open: the chapter or article beside it.
  void _swap(_Step to) {
    _steps.removeLast();
    _go(to);
  }

  /// Back to where everything starts.
  void _home() => setState(() {
        _steps.clear();
        _within.clear();
        _wrong = '';
        _retry = null;
        _begin();
      });

  /// What stands above a step, from the top down, wherever it was come from:
  /// the kind of publication, the year, the issue.
  List<(String, VoidCallback)> _above(_Step s) {
    (String, VoidCallback) kind(String publication) {
      final symbol = publication.split('|').first, sort = sortOf(publication), of = symbol == 'wp' ? 'w' : symbol;
      if (Asked.inIssues(symbol)) return (publicationName('$of|0'), () => _go(_Years(of, publicationName('$of|0'))));
      final all = sort == Sort.own ? [for (final f in ark.own) f.key] : _ofKind(sort), name = sort == Sort.other ? 'Others' : sort.label;
      return (name, () => _go(_Some(all, name)));
    }

    List<(String, VoidCallback)> year(String publication) {
      final [symbol, issue] = publication.split('|');
      final y = (int.tryParse(issue) ?? 0) ~/ 10000;
      return y == 0 ? const [] : [('$y', () => _openYear(symbol == 'wp' ? 'w' : symbol, y))];
    }

    return [
      ('All', _home),
      ...switch (s) {
        _Chapters() => [('Bible', () => _go(const _Books()))],
        _Verses(:final book) => [('Bible', () => _go(const _Books())), (books[book - 1].name, () => _go(_Chapters(book, books[book - 1].name)))],
        _Inside(:final volume) => [kind(volume.key), ...year(volume.key)],
        _Reading(:final publication, :final document) => [kind(publication), ...year(publication), (year(publication).isEmpty ? publicationName(publication) : _issueName(publication), () => _openIssue(publication, now: document))],
        _Some(:final all) when all.isNotEmpty && Asked.inIssues(all.first.split('|').first) => [kind(all.last)],
        _ => const [],
      },
    ];
  }

  /// "December 15" of 1991: the year stands before it.
  static String _issueName(String publication) {
    final i = int.parse(publication.split('|').last), m = i ~/ 100 % 100, d = i % 100;
    return m < 1 || m > 12 ? publicationName(publication) : '${const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][m - 1]}${d > 0 ? ' $d' : ''}';
  }

  void _openYear(String symbol, int y) {
    // The public ones came out beside those for study.
    final now = DateTime.now(), all = [for (final k in [symbol, if (symbol == 'w') 'wp']) ...issuesIn(k, y, now)]..sort((a, b) => int.parse(b.split('|')[1]).compareTo(int.parse(a.split('|')[1])));
    _go(_Some(all, '${publicationName('$symbol|0')}, $y'));
  }

  /// The chapter or article before or after.
  void _beside(int by) {
    final s = _steps.last;
    if (s is _Verses) {
      var b = s.book, c = s.chapter + by;
      if (c < 1) {
        if (--b < 1) return;
        c = books[b - 1].chapters;
      } else if (c > books[b - 1].chapters) {
        if (++b > 66) return;
        c = 1;
      }
      return _swap(_Verses(b, c, null, null, '${books[b - 1].name} $c'));
    }
    if (s is! _Reading) return;
    _wait('Opening', () async {
      final v = await shelf.full(s.publication), i = v.contents.indexWhere((c) => c.document == s.document) + by;
      if (i < 0 || i >= v.contents.length) throw ShelfError(by < 0 ? 'That\'s the first one in it.' : 'That\'s the last one in it.');
      final c = v.contents[i], a = await shelf.article(v, c.document);
      if (!_closed) _swap(_Reading(s.publication, c.document, a, c.title, const [], s.under));
    }).ignore();
  }

  void _back() => setState(() {
        _steps.removeLast();
        _within.clear();
        _wrong = '';
        _retry = null;
        _begin();
      });

  /// What's taken when a text opens, and how it's called.
  /// Whether what's taken is still what it opened with.
  bool _came = false;

  void _begin() {
    final s = _steps.lastOrNull;
    _part = null;
    _came = true;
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
      // The one that's being changed keeps how it was written.
      _ when _same => Future.value(widget.name),
      final _Verses v => Future.value(_cited(v)),
      final _Reading r => Written.of(shelf, r.publication, r.document, r.article, r.name, _chosen(r)).onError((_, _) => null).then((n) => n ?? Written.all(r.publication, r.article, r.name, _chosen(r)).firstOrNull ?? publicationName(r.publication)),
      _ => null,
    };
    final asked = _name;
    if (asked == null) return;
    asked.then((n) => mounted && _name == asked ? setState(() => _shown = n) : null, onError: (Object _) {});
  }

  /// Whether what's taken is what the reference said already.
  bool get _same {
    final s = _steps.lastOrNull, to = widget.start;
    if (s == null || !identical(s, _was) || _took != _wasTook) return false;
    return s is! _Verses || (_letters(s) ?? ('', '')) == ((to! as Cite).letters.firstOrNull ?? ('', '')) || _part != null && _letters(s) == null && (to as Cite).letters.isEmpty;
  }

  /// The a, b or c that chosen words of a verse belong to, where that's sure.
  (String, String)? _letters(_Verses s) {
    final p = _part;
    if (p == null) return null;
    (int, int)? at(_Word w) {
      final parts = verseParts(_raw(s, w.line));
      return parts == null ? null : (parts.lastIndexWhere((x) => x <= w.to - 1), parts.length);
    }

    final a = at(p.$1), z = at(p.$2);
    if (p.$1.line == p.$2.line) return a == null || z == null || a.$1 != z.$1 ? null : (String.fromCharCode(97 + a.$1), '');
    final from = a == null || a.$1 == 0 ? '' : String.fromCharCode(97 + a.$1), to = z == null || z.$1 == z.$2 - 1 ? '' : String.fromCharCode(97 + z.$1);
    return from.isEmpty && to.isEmpty ? null : (from, to);
  }

  String _cited(_Verses s) {
    final all = _numbers(s), t = _took;
    if (all.isEmpty) return Cite(s.book, s.chapter, [(s.from ?? 1, s.to ?? s.from ?? 1)], 0, 0).name;
    return Cite(s.book, s.chapter, [t == null ? (all.first, all.last) : (all[t.$1], all[t.$2])], 0, 0, [?_letters(s)]).name;
  }

  void _take(int i) {
    HapticFeedback.selectionClick();
    setState(() {
      _part = null;
      _took = switch (_took) {
        null => (i, i),
        // A whole page was meant, or several verses: now it's this one.
        (final a, final b) when _came && a < b && i >= a && i <= b => (i, i),
        // A note is on one of them.
        _ when widget.placing => (i, i),
        (final a, final b) => (min(a, i), max(b, i)),
      };
      _came = false;
      _call();
    });
  }

  /// A tap: first on a line, then on a word in it, then on where that ends.
  void _tap(int i, Offset? at) {
    final w = at == null || !_byWord ? null : _wordAt(at), t = _took, p = _part;
    if (w == null || t == null || p == null && (i < t.$1 || i > t.$2 || _came && t.$1 < t.$2)) return _take(i);
    if (p == null) return _choose(w, w);
    if (_before(w, p.$1)) return _choose(w, p.$2);
    if (_before(p.$2, w)) return _choose(p.$1, w);
    // The only one again: all of them.
    p.$1 == p.$2 ? _whole() : _choose(w, w);
  }

  static bool _before(_Word a, _Word b) => a.line < b.line || a.line == b.line && a.n < b.n;

  void _choose(_Word a, _Word b) {
    if (_part == (a, b)) return;
    HapticFeedback.selectionClick();
    setState(() {
      _part = (a, b);
      _took = (a.line, b.line);
      // Whoever chooses words wants them.
      _with = true;
      _call();
    });
  }

  void _whole() => setState(() {
        _part = null;
        _call();
      });
  void _none() => setState(() {
        _took = _part = null;
        _call();
      });

  /// Holding and drawing over words takes them all.
  _Word? _held;
  void _hold(Offset at) {
    _held = _byWord ? _wordAt(at) : null;
    final w = _held;
    if (w != null) _choose(w, w);
  }

  void _draw(Offset at) {
    final h = _held, w = h == null ? null : _wordAt(at);
    if (w != null) _before(w, h!) ? _choose(w, h) : _choose(h, w);
  }

  /// Whether single words can be chosen. For a note they must be counted as JW
  /// Library counts them.
  bool get _byWord => !widget.placing || switch (_steps.lastOrNull) { _Verses() => ark.bible?.marks ?? false, _Reading(:final document) => document != 0, _ => false };

  final _lineKeys = Expando<Map<int, GlobalKey>>();
  GlobalKey _keyOf(_Step s, int i) => (_lineKeys[s] ??= {})[i] ??= GlobalKey();

  /// The word at a place on the screen.
  _Word? _wordAt(Offset at) {
    final s = _steps.lastOrNull;
    if (s == null) return null;
    for (final MapEntry(key: i, value: k) in (_lineKeys[s] ?? const <int, GlobalKey>{}).entries) {
      RenderParagraph? line;
      void look(RenderObject o) => o is RenderParagraph ? line = o : o.visitChildren(look);
      if (k.currentContext?.findRenderObject() case final o?) look(o);
      final l = line;
      if (l == null || !l.attached || !l.hasSize) continue;
      final p = l.globalToLocal(at);
      if (p.dy < -7 || p.dy > l.size.height + 7) continue;
      if (_wordBy(s, i, l.getPositionForOffset(p).offset - _head(s, i).length) case final w?) return w;
    }
    return null;
  }

  /// The word at a letter of a line; on a space it's the one before it.
  _Word? _wordBy(_Step s, int i, int at) {
    final text = _raw(s, i), found = ark.counting.count, skip = s is _Reading ? _lines(s)[i].skip : null;
    for (var q = at.clamp(0, max(0, text.length - 1)).toInt(); q >= 0; q--) {
      final w = found.touched(text, q, q + 1, skip: skip);
      if (w != null) return (line: i, n: w.first, from: w.from, to: w.to);
    }
    return null;
  }

  /// The letters of a line as they're shown, one for one, and what's before them.
  String _raw(_Step s, int i) => switch (s) {
        final _Verses v => ark.bible!.chapter(v.book, v.chapter)[_numbers(v)[i]]!,
        final _Reading r => _lines(r)[i].text,
        _ => '',
      }
          .replaceAll(RegExp(r'\s'), ' ');
  String _head(_Step s, int i) => switch (s) { final _Verses v => '${_numbers(v)[i]}  ', final _Reading r => switch (_lines(r)[i].number) { final n? => '$n  ', _ => '' }, _ => '' };

  /// Which letters of a line are taken: all of them, or up to the chosen words.
  (int, int) _cut(_Step s, int i) {
    final p = _part;
    return (p != null && i == p.$1.line ? p.$1.from : 0, p != null && i == p.$2.line ? p.$2.to : _raw(s, i).length);
  }

  String _said(_Step s, int i) {
    // Without the star of a footnote.
    final (from, to) = _cut(s, i);
    final text = _raw(s, i), star = s is _Reading ? _lines(s)[i].skip : null;
    return _tidy([for (var k = from; k < to; k++) if (!(star?.call(k) ?? false)) text[k]].join());
  }

  static String _tidy(String s) => s.replaceAll(RegExp('[\u200b\u2060\ufeff]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

  List<String> _quoted(_Step s, {bool always = false}) {
    if (!_with && !always || _took == null) return const [];
    final (a, b) = _took!;
    if (s is _Reading) return [for (var i = a; i <= b; i++) _said(s, i)];
    if (s is! _Verses) return const [];
    return [[for (var i = a; i <= b; i++) a == b ? _said(s, i) : '${_numbers(s)[i]} ${_said(s, i)}'].join(' ')];
  }

  /// The words go under the reference, and it stays what it is.
  void _only() {
    final s = _steps.lastOrNull;
    if (s != null) Navigator.pop<Found>(context, (name: widget.name, words: _quoted(s, always: true), to: widget.round ? widget.start : null));
  }

  Future<void> _put() async {
    final s = _steps.lastOrNull, name = _name;
    if (s == null || name == null) return;
    if (widget.placing) return _settle(s);
    final words = _quoted(s), to = _place(s);
    await _wait('Working out how to write it', () async {
      final n = await name;
      _remember(s, n);
      if (mounted) Navigator.pop<Found>(context, (name: n, words: words, to: _same && _round ? widget.start : _round ? _aim(_round && s is _Reading && isOwnPlace(s.publication) ? 'From a file of mine' : n, to) : null));
    });
  }

  /// So that it's offered first the next time.
  void _remember(_Step s, String name) => switch (s) {
        _Verses() => ark.links(Place.verse(s.book, s.chapter), s.title, name),
        _Reading() when s.document != 0 => ark.links(ark.study.article(s.publication, s.document, 0), s.name, name),
        _ => null,
      };

  /// Says where the note goes.
  void _settle(_Step s) {
    final t = _took, p = _part;
    int? id(int i) => s is _Verses ? _numbers(s)[i] : _lines(s as _Reading)[i].pid;
    final kind = s is _Verses ? 2 : 1, first = t == null ? null : id(t.$1);
    if (s is _Reading && s.document == 0) return setState(() => _wrong = 'JW Library has no number for this one, so a note can\'t be put there.');
    final at = s is _Verses ? Place.verse(s.book, s.chapter) : ark.study.article((s as _Reading).publication, s.document, 0);
    final words = <Words>[], solid = <int, List<bool>>{};
    if (p != null) {
      for (var i = t!.$1; i <= t.$2; i++) {
        final n = id(i), text = _raw(s, i), skip = s is _Reading ? _lines(s)[i].skip : null, cut = _cut(s, i), w = ark.counting.count.touched(text, cut.$1, cut.$2, skip: skip);
        if (n == null || w == null) continue;
        words.add([kind, n, w.first, w.last]);
        solid[n] = ark.counting.count.solid(text, skip: skip);
      }
    }
    Navigator.pop<Spot>(context, (put: Put(at, block: words.isNotEmpty ? words.first.take(2).toList().cast<int>() : first == null ? null : [kind, first], title: s is _Reading && !isOwnPlace(s.publication) ? s.name : ''), words: words, solid: solid, quote: words.isEmpty ? '' : [for (var i = t!.$1; i <= t.$2; i++) _said(s, i)].join('\n')));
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
  void _now(String name, List<String> words) {
    if (citesIn(name).firstOrNull case final c?) ark.links(Place.verse(c.book, c.chapter), '${books[c.book - 1].name} ${c.chapter}', name);
    Navigator.pop<Found>(context, (name: name, words: _with ? words : const [], to: _round ? _aim(name, null) : null));
  }

  /// A whole article, without looking into it first.
  Future<void> _nowArticle(Titled t) => _wait('Working out how to write it', () async {
        final v = await shelf.full(t.publication), d = t.document ?? best(v.contents.map((c) => Titled(t.publication, c.title, c.document)), t.title, most: 1).firstOrNull?.document;
        if (d == null) throw const ShelfError('Ark couldn\'t find that place in it.');
        final a = await shelf.article(v, d), s = _Reading(t.publication, d, a, v.contents.where((c) => c.document == d).firstOrNull?.title ?? t.title, const [], ''), own = isOwnPlace(t.publication);
        final n = await Written.of(shelf, t.publication, d, a, s.name, const []) ?? Written.all(t.publication, a, s.name, const []).firstOrNull ?? publicationName(t.publication);
        _remember(s, n);
        if (mounted) Navigator.pop<Found>(context, (name: n, words: const [], to: _round ? PubCite(t.publication, own ? 'From a file of mine' : n, document: d) : null));
      });

  /// A paragraph that was found by its words.
  Future<void> _openPara(Para p) => _wait('Opening', () async {
        final a = await shelf.article(await shelf.full(p.publication), p.document), at = a.blocks.where((b) => p.paragraph == null ? b.text == p.text : b.pid == p.paragraph).take(1).toList();
        if (!_closed) _go(_Reading(p.publication, p.document, a, p.title.isEmpty ? a.title : p.title, at, publicationName(p.publication)));
      });

  /// The paragraph that says what was typed, if the article has it.
  List<Block> _saying(Article a) => [?Telling.where(a, _within.text.trim().isEmpty ? _asked : _within.text)];

  void _openVerses(int book, int chapter, [int? from, int? to]) => _go(_Verses(book, chapter, from, to, '${books[book - 1].name} $chapter'));

  Future<void> _openArticle(String publication, int document, String title) => _wait('Opening', () async {
        final v = await shelf.full(publication), a = await shelf.article(v, document);
        if (!_closed) _go(_Reading(publication, document, a, title, _saying(a), publicationName(publication)));
      });

  Future<void> _openIssue(String publication, {int? now}) => _wait('Opening ${publicationName(publication)}', () async {
        final v = await shelf.full(publication);
        if (_closed) return;
        _go(_Inside(v, publicationName(publication), now: now));
        _inside = const [];
        _tellInside(publication, Asked.read(_asked).words).ignore();
      });

  Future<void> _openTitled(Titled t) {
    if (t.document case final d?) return _openArticle(t.publication, d, t.title);
    return _wait('Opening ${publicationName(t.publication)}', () async {
      final v = await shelf.full(t.publication), at = best(v.contents.map((c) => Titled(t.publication, c.title, c.document)), t.title, most: 1).firstOrNull;
      if (_closed) return;
      if (at == null) {
        _go(_Inside(v, publicationName(t.publication)));
        _inside = const [];
        return _tellInside(t.publication, Asked.read(_asked).words).ignore();
      }
      final a = await shelf.article(v, at.document!);
      if (!_closed) _go(_Reading(t.publication, at.document!, a, at.title, _saying(a), publicationName(t.publication)));
    });
  }

  Future<void> _openCite(PubCite c) => _wait('Opening ${publicationName(c.publication)}', () async {
        final q = await shelf.find(c);
        if (!_closed) _go(_Reading(catalogued(c.publication), q.document, q.article, q.title.isEmpty ? publicationName(c.publication) : q.title, q.blocks.length == q.article.blocks.length ? const [] : q.blocks, publicationName(c.publication)));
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
      // Where an edited reference opened, going back closes it again.
      canPop: step == null || _edits && _steps.length == 1 && step == _was,
      onPopInvokedWithResult: (went, _) => went ? null : _back(),
      child: CallbackShortcuts(
        bindings: {if (step is _Verses || step is _Reading) const SingleActivator(LogicalKeyboardKey.enter): _put},
        child: SizedBox(
          height: min(700, MediaQuery.sizeOf(context).height * .84),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_edits)
              Padding(
                padding: EdgeInsets.fromLTRB(20, MediaQuery.sizeOf(context).width < 700 ? 0 : 12, 12, step == null ? 8 : 0),
                // As high with the button as without.
                child: SizedBox(height: 42, child: Row(children: [
                  Expanded(child: Text(_opening ? 'Opening ${widget.name}' : 'Editing ${widget.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: look.ink))),
                  if (_was case final s? when !_opening && step != s) Pill('Back to it', icon: Icons.undo_rounded, onTap: () => _go(s)),
                ])),
              ),
            _top(look, step),
            // What's drawn under a finger or the mouse stays in here too, and never
            // comes over the buttons below.
            Expanded(
              child: Material(type: MaterialType.transparency, clipBehavior: Clip.hardEdge, child: Swap(
                from: .985,
                ms: 220,
                align: Alignment.topCenter,
                child: KeyedSubtree(
                  key: ValueKey(step),
                  child: switch (step) {
                    null when _opening => const SizedBox.expand(),
                    null => _results(look),
                    final _Inside s => _contents(look, s),
                    final _Years s => _yearly(look, s),
                    _Books() => _shelfOfBooks(look),
                    final _Chapters s => _chapters(look, s),
                    _Deep() => DelveList(ark: ark),
                    final _Some s => ListView.builder(padding: const EdgeInsets.only(bottom: 12), itemCount: s.all.length, itemBuilder: (_, i) => _book(s.all[i])),
                    final _Verses s => _text(look, _numbers(s).length, (i) => _lineText(s, i, look)),
                    final _Reading s => _text(look, _lines(s).length, (i) => _lineText(s, i, look)),
                  },
                ),
              )),
            ),
            AnimatedSize(duration: grows(context, 200), curve: Curves.easeOutCubic, alignment: Alignment.topCenter, child: _foot(look, step)),
          ]),
        ),
      ),
    );
  }

  /// Where this is, from the top down. Each of them opens, so there's always a
  /// way up, however it was come to.
  Widget _path(Look look, _Step step) {
    final all = _above(step);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true, // the nearest one is always in sight
      child: Row(children: [
        for (final (name, open) in all) ...[
          Semantics(
            button: true,
            label: 'Up to $name',
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: open,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: Padding(padding: const EdgeInsets.fromLTRB(0, 9, 6, 9), child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: look.accent))),
              ),
            ),
          ),
          Padding(padding: const EdgeInsets.only(right: 6), child: Icon(Icons.chevron_right_rounded, size: 16, color: look.quiet)),
        ],
      ]),
    );
  }

  Widget _shelfOfBooks(Look look) {
    Widget some(String title, int from, int to) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(2, 12, 2, 6), child: Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: look.quiet))),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final b in books.sublist(from, to)) Pill(b.name, onTap: () => b.chapters == 1 ? _openVerses(b.number, 1) : _go(_Chapters(b.number, b.name))),
          ]),
        ]);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [some('Hebrew-Aramaic Scriptures', 0, 39), some('Christian Greek Scriptures', 39, 66)]);
  }

  Widget _chapters(Look look, _Chapters s) => ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 16), children: [
        Wrap(spacing: 8, runSpacing: 8, children: [for (var c = 1; c <= books[s.book - 1].chapters; c++) Pill('$c', onTap: () => _openVerses(s.book, c))]),
      ]);

  Widget _top(Look look, _Step? step) {
    if (step != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(6, 0, 18, 8),
        child: Row(children: [
          IconButton(tooltip: _steps.length > 1 ? 'Back' : 'Back to the results', icon: const Icon(Icons.arrow_back_rounded), onPressed: _back),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _path(look, step),
              Text(step.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink)),
              Text(widget.placing && step is _Verses ? 'Tap the verse it goes to' : step is _Reading ? 'Tap a paragraph, or several' : step.under, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: look.quiet)),
            ]),
          ),
          if (step is _Verses || step is _Reading && step.document != 0) ...[
            IconButton(tooltip: step is _Verses ? 'The chapter before' : 'The article before', icon: const Icon(Icons.chevron_left_rounded), onPressed: () => _beside(-1)),
            IconButton(tooltip: step is _Verses ? 'The next chapter' : 'The next article', icon: const Icon(Icons.chevron_right_rounded), onPressed: () => _beside(1)),
          ],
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
    void row(IconData icon, int tone, String title, String under, VoidCallback tap, {VoidCallback? now, bool words = false, Set<String> mark = const {}, String? cover}) {
      _first ??= tap;
      rows.add(() => _Row(shelf: shelf, cover: cover, icon: icon, tone: tone, title: title, under: under, onTap: tap, onNow: widget.placing ? null : now, words: words, mark: mark));
    }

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

    // A sentence comes before everything that only sounds like it.
    final told = aimed ? const <Told>[] : _told, sentence = _wordsOf(q) > 4, here = {for (final t in told) '${t.para.publication} ${t.para.document}'};
    void says() {
      if (told.isNotEmpty) heading('Where it says that');
      for (final t in told.take(_in == _In.all ? 6 : 40)) {
        final p = t.para;
        row(Icons.format_quote_rounded, 2, '${p.title.isEmpty ? '' : '${p.title}, '}${publicationName(p.publication)}', glimpse(p.text, t.words), () => _openPara(p), words: true, mark: t.words);
      }
      if (_telling != null && sentence && !aimed) rows.add(() => Padding(padding: const EdgeInsets.fromLTRB(22, 6, 22, 6), child: Text('Looking for the sentence…', style: TextStyle(fontSize: 14, color: look.quiet))));
    }

    if (sentence) says();
    if (_in != _In.bible) _places(q, a, row);
    final some = aimed ? const <Hit<Titled>>[] : _found.where((h) => !here.contains('${h.item.publication} ${h.item.document}')).take(_in == _In.all ? 6 : 40).toList();
    if (some.isNotEmpty) heading('Articles');
    for (final Hit(item: t, :words) in some) {
      final it = t.publication.startsWith('it');
      row(it ? Icons.travel_explore_rounded : _icon(t.publication), it ? 3 : _tone(t.publication), t.title, publicationName(t.publication), () => _openTitled(t), now: () => _nowArticle(t), mark: words);
    }
    if (!sentence) says();
    if (!aimed && _in != _In.bible && a.words.length > 2) {
      final seen = {...here, for (final h in some) if (h.item.document case final d?) '${h.item.publication} $d'}, paras = [
        for (final h in _read?.find(a.words, most: 40) ?? const <Hit<Para>>[])
          if (h.all && a.fits(Titled(h.item.publication, '', null)) && seen.add('${h.item.publication} ${h.item.document}')) h,
      ];
      if (paras.isNotEmpty) heading(told.isEmpty ? 'In what you\'ve read' : 'Much like it');
      for (final Hit(item: p, words: found) in paras.take(_in == _In.all ? 4 : 20)) {
        row(Icons.format_quote_rounded, 2, '${p.title.isEmpty ? '' : '${p.title}, '}${publicationName(p.publication)}', glimpse(p.text, found), () => _openPara(p), words: true, mark: found);
      }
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
  void _places(String q, Asked a, void Function(IconData, int, String, String, VoidCallback, {VoidCallback? now, String? cover}) row) {
    final seen = <String>{}, exact = pubsIn(q).where((c) => c.end - c.start > q.length * .6).take(2);
    for (final c in exact) {
      seen.add(c.publication);
      row(_icon(c.publication), _tone(c.publication), c.name, publicationName(c.publication), () => _openCite(c), now: () => _now(c.name, const []), cover: c.publication);
    }
    final at = [if (a.page != null) 'page ${a.page}', if (a.part != null && !a.magazine) 'chapter ${a.part}', if (a.from != null) 'paragraph ${a.from}${a.to == a.from ? '' : '-${a.to}'}'].join(', ');
    void place(String key, {int? part, int? page}) {
      if (!seen.add('$key $part')) return;
      final said = part != null ? '${const {'lff', 'lfb', 'lmd'}.contains(key.split('|').first) ? 'Lesson' : key == 'th|0' ? 'Study' : 'Chapter'} $part' : at.isEmpty ? 'See what\'s in it' : '${at[0].toUpperCase()}${at.substring(1)}';
      final to = PubCite(key, publicationName(key), page: part != null ? null : a.page, pageTo: part != null ? null : a.pageTo, part: part ?? (a.magazine ? null : a.part), from: a.from, to: a.to);
      row(_icon(key), _tone(key), publicationName(key), said, to.page == null && to.part == null ? () => _openIssue(key) : () => _openCite(to), cover: key);
    }

    // His own first: nobody adds one without wanting it.
    if (a.words.length > 1) {
      for (final t in best([for (final f in ark.own) Titled(f.key, f.name, null)], q, most: 4)) {
        place(t.publication);
      }
    }
    // Words as well: then it's an article that's asked for, not all the issues.
    if (a.words.length < 2 || a.month != null) a.issues(DateTime.now()).take(26).forEach(place);
    for (final s in a.symbols) {
      if (Asked.inIssues(s)) {
        if (!a.dated && a.words.length < 2) row(_icon('$s|0'), _tone('$s|0'), publicationName('$s|0'), 'Choose a year', () => _go(_Years(s, publicationName('$s|0'))), cover: issuesIn(s, yearsOf(s, DateTime.now()).first, DateTime.now()).first);
        continue;
      }
      if (a.words.length > 1 && s.startsWith('it')) continue;
      // "lff 5" is a lesson to most people, and a page to some.
      if (a.loose && a.page! < 200) place('$s|0', part: a.page);
      place('$s|0');
    }
    if (a.words.length > 2 && a.symbols.isEmpty) {
      for (final s in pubsNamed(a.words, most: _in == _In.all ? 4 : 12)) {
        place('$s|0');
      }
    }
  }

  Widget _note(Look look, String t) => Padding(padding: const EdgeInsets.fromLTRB(24, 18, 24, 12), child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet)));

  /// Where else it can be looked for.
  Widget _further(Look look, Asked a) {
    final left = _left.length, insight = !_titles.any((t) => t.publication.startsWith('it|')) && (a.symbols.isEmpty || a.symbols.any((s) => s.startsWith('it')));
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (insight) Padding(padding: const EdgeInsets.only(bottom: 8), child: Align(alignment: Alignment.centerLeft, child: Pill('Also look in Insight (23 MB, once)', icon: Icons.travel_explore_rounded, onTap: () => _fetch('it|0')))),
        if (_wordsOf(_asked) >= Telling.fewest) ...[
          Align(alignment: Alignment.centerLeft, child: Pill(_told.isEmpty ? 'Look for this sentence in more' : 'Look in more for it', icon: Icons.format_quote_rounded, onTap: () => _go(const _Deep()))),
          const SizedBox(height: 10),
        ],
        if (_all)
          Row(children: [
            Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(minHeight: 6, value: _done / max(1, _done + left), color: look.accent, backgroundColor: look.some))),
            TextButton(onPressed: () => setState(() => _all = false), child: const Text('Stop')),
          ])
        else if (left > 0)
          Align(alignment: Alignment.centerLeft, child: Pill('Also look through all titles', icon: Icons.manage_search_rounded, onTap: _every)),
        if (left > 0) Padding(padding: const EdgeInsets.fromLTRB(4, 6, 4, 0), child: Text('It fetches the lists of what\'s in the books, and in the magazines back to 1950. That takes a few minutes the first time; after that they\'re here.', style: TextStyle(fontSize: 13, height: 1.4, color: look.quiet))),
      ]),
    );
  }

  /// Before anything is typed: what was linked to and read last, what's on this
  /// week, and everything there is.
  Widget _start(Look look) {
    final linked = ark.linked, reading = ark.reading, now = DateTime.now();
    Widget heading(String t) => Padding(padding: const EdgeInsets.fromLTRB(22, 14, 22, 4), child: Semantics(header: true, child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: look.quiet))));
    Widget pills(Iterable<Widget> all) => Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 6), child: Wrap(spacing: 8, runSpacing: 8, children: [...all]));
    void type(String t) {
      _words.text = t;
      _words.selection = TextSelection.collapsed(offset: t.length);
      _look();
    }

    // The scriptures linked to last, and the chapters read last.
    final verses = <String, VoidCallback>{};
    if (_in != _In.pubs) {
      for (final l in linked.where((l) => l.at.isBible && l.at.chapter != null).take(4)) {
        final c = citesIn(l.name).firstOrNull;
        verses[l.name] = c == null || c.verses.isEmpty ? () => type(l.name) : () => _openVerses(c.book, c.chapter, c.verses.first.$1, c.verses.first.$2);
      }
      for (final r in reading.where((r) => r.at.isBible && r.at.chapter != null).take(4)) {
        final name = '${books[r.at.book! - 1].name} ${r.at.chapter}';
        verses.putIfAbsent(name, () => () => _openVerses(r.at.book!, r.at.chapter!));
      }
    }

    // Each publication once, the one that was last used first, with what was
    // opened in it or linked to.
    final pubs = <String, List<Read>>{};
    if (_in != _In.bible) {
      final all = [for (final r in [...linked, ...reading]) if (!r.at.isBible && r.at.document != null && (!isOwnPlace(r.at.publication) || ark.own.any((f) => f.key == r.at.publication))) r];
      // Of a time when Ark didn't keep when: in the order they were read.
      for (final (_, r) in all.indexed.toList()..sort((a, b) => a.$2.when != b.$2.when ? b.$2.when.compareTo(a.$2.when) : a.$1.compareTo(b.$1))) {
        final had = pubs[r.at.publication] ??= [];
        final i = had.indexWhere((h) => h.at.document == r.at.document);
        if (i < 0) {
          had.add(r);
        } else if (had[i].name.isEmpty && r.name.isNotEmpty) {
          had[i] = r;
        }
      }
    }
    final kinds = [for (final k in const [Sort.own, Sort.watchtower, Sort.awake, Sort.workbook, Sort.other, Sort.book, Sort.brochure, Sort.daily, Sort.yearbook, Sort.tract, Sort.programme, Sort.series]) if (k != Sort.own || ark.own.isNotEmpty) k];
    return ListView(padding: const EdgeInsets.only(bottom: 12), children: [
      if (widget.placing) ...[
        if (widget.about.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(22, 2, 22, 6), child: Text(widget.about, style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet))),
        _Row(icon: Icons.sticky_note_2_outlined, tone: 0, title: 'On its own', under: 'At no place at all', onTap: () => Navigator.pop<Spot>(context, (put: const Put(null), words: const [], solid: const {}, quote: ''))),
      ],
      if (verses.isNotEmpty) ...[heading('Scriptures lately'), pills([for (final v in verses.entries.take(6)) Pill(v.key, onTap: v.value)])],
      if (pubs.isNotEmpty) ...[heading('Publications lately'), for (final e in pubs.entries.take(_in == _In.all ? 4 : 8)) _Lately(ark: ark, publication: e.key, all: e.value.take(3).toList(), onAll: () => _openIssue(e.key), onOne: (r) => _openArticle(e.key, r.at.document!, r.title))],
      if (_in != _In.bible && _week.isNotEmpty) ...[
        heading('This week'),
        for (final m in _week) _Row(icon: _icon(m.publication), tone: _tone(m.publication), shelf: shelf, cover: m.publication, title: m.title, under: m.name, onTap: () => _openArticle(m.publication, m.document, m.title)),
      ],
      if (_in != _In.pubs) ...[heading('The whole Bible'), pills([Pill('Choose a book and chapter', icon: Icons.menu_book_rounded, onTap: () => _go(const _Books()))])],
      if (_in != _In.bible) ...[
        heading('All publications'),
        pills([
          for (final k in kinds) Pill(k == Sort.other ? 'Kingdom Ministry' : k.label, onTap: () => _go(switch (k) {
                Sort.watchtower => _Years('w', 'The Watchtower'),
                Sort.awake => _Years('g', 'Awake!'),
                Sort.workbook => _Years('mwb', 'Meeting workbook'),
                Sort.other => _Years('km', 'Kingdom Ministry'),
                Sort.own => _Some([for (final f in ark.own) f.key], k.label),
                _ => _Some(_ofKind(k), k.label),
              })),
        ]),
      ],
      if (verses.isEmpty && pubs.isEmpty || _in == _In.bible && verses.length < 3) ...[
        heading('You can type'),
        pills([
          for (final t in switch (_in) {
            _In.bible => const ['Romans 12:2', 'Ps 83:18', 'love never fails'],
            _In.pubs => ['w17.02 p. 14 ¶2', 'Watchtower December 15 1991', 'Insight Faith', 'Awake 1995'],
            _In.all => ['Romans 12:2', 'love never fails', 'Watchtower ${now.year - 1}', 'Insight Faith'],
          })
            Pill(t, onTap: () => type(t)),
        ]),
      ],
    ]);
  }

  /// The newest first. Those without readable text come as JW Library's own file.
  static List<String> _ofKind(Sort kind) => [for (final p in publications.values.where((p) => p.sort == kind && (p.text || JwPub.can)).toList()..sort((a, b) => a.year != b.year ? b.year.compareTo(a.year) : a.name.compareTo(b.name))) '${p.symbol}|0'];

  Widget _book(String key, {String? title}) => _Row(icon: _icon(key), tone: _tone(key), shelf: shelf, cover: key, title: title ?? publicationName(key), under: switch (publications[key.split('|').first]?.year ?? 0) { > 0 && final y when key.endsWith('|0') && !ark.isOwn(key) => '$y', _ => '' }, onTap: () => _openIssue(key));

  Widget _yearly(Look look, _Years s) {
    final now = DateTime.now(), ten = <int, List<int>>{};
    for (final y in yearsOf(s.symbol, now)) {
      (ten[y ~/ 10] ??= []).add(y);
    }
    return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
      for (final e in ten.entries) ...[
        Padding(padding: const EdgeInsets.fromLTRB(2, 12, 2, 6), child: Text('${e.key}0s', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: look.quiet))),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final y in e.value)
            Pill('$y', onTap: () => _openYear(s.symbol, y)),
        ]),
      ],
    ]);
  }

  /// What's in one, with a field to find something in a long one.
  Widget _contents(Look look, _Inside s) {
    final every = s.volume.contents;
    if (every.isEmpty) return _note(look, 'It doesn\'t say what\'s in it. Add a page number to what you typed.');
    final q = _within.text.trim(), all = q.isEmpty ? every : [for (final t in best([for (final c in every) Titled(s.volume.key, c.title, c.document)], q, most: 60)) (document: t.document!, title: t.title)];
    return Column(children: [
      if (every.length > 14) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 6), child: SearchPill(inset: true, hint: 'Title or words in it', controller: _within, onChanged: (_) {
        setState(() {});
        _soon?.cancel();
        _soon = Timer(const Duration(milliseconds: 220), () => _tellInside(s.volume.key, _within.text.trim().isEmpty ? Asked.read(_asked).words : _within.text));
      })),
      Expanded(
        child: all.isEmpty && _inside.isEmpty
            ? _note(look, 'Nothing in it is called that.')
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 12),
                // About where the article stands that it was opened from.
                controller: s.now == null ? null : _rolls[s] ??= ScrollController(initialScrollOffset: max(0, (every.indexWhere((c) => c.document == s.now) - 2) * 54.0)),
                itemCount: _inside.length + all.length,
                itemBuilder: (_, n) => n < _inside.length ? _sayingRow(_inside[n]) : switch (n - _inside.length) { final i => _Row(icon: _icon(s.volume.key), tone: _tone(s.volume.key), title: all[i].title, under: '', on: all[i].document == s.now, onTap: () => _openArticle(s.volume.key, all[i].document, all[i].title), onNow: widget.placing ? null : () => _nowArticle(Titled(s.volume.key, all[i].title, all[i].document))) },
              ),
      ),
    ]);
  }

  final _rolls = Expando<ScrollController>();

  Widget _sayingRow(Told t) => _Row(icon: Icons.format_quote_rounded, tone: 2, title: t.para.title.isEmpty ? publicationName(t.para.publication) : t.para.title, under: glimpse(t.para.text, t.words), onTap: () => _openPara(t.para), words: true, mark: t.words);

  TextStyle _style(Look look) => TextStyle(fontFamily: ark.face, fontSize: min(ark.letters, 20) * .92, height: 1.45, color: look.ink, letterSpacing: 0);

  Widget _lineText(_Step s, int i, Look look) {
    final own = _style(look), head = _head(s, i), text = _raw(s, i), t = _took, p = _part, on = t != null && i >= t.$1 && i <= t.$2;
    final style = s is! _Reading ? own : switch (_lines(s)[i].kind) {
      BlockKind.heading => own.copyWith(fontSize: own.fontSize! * 1.25, fontWeight: FontWeight.w700),
      BlockKind.subheading => own.copyWith(fontWeight: FontWeight.w700, color: look.accent),
      BlockKind.small || BlockKind.caption || BlockKind.question => own.copyWith(fontSize: own.fontSize! * .86, color: look.quiet),
      _ => own,
    };
    final (from, to) = _cut(s, i);
    return Text.rich(
      key: _keyOf(s, i),
      TextSpan(children: [
        if (head.isNotEmpty) TextSpan(text: head, style: s is _Verses ? TextStyle(fontFamily: round, fontSize: style.fontSize! * .8, fontWeight: FontWeight.w800, color: look.accent) : null),
        if (p == null || !on) TextSpan(text: text) else ...[
          TextSpan(text: text.substring(0, from)),
          TextSpan(text: text.substring(from, to), style: TextStyle(backgroundColor: look.dark ? look.accent.withValues(alpha: .42) : look.much)),
          TextSpan(text: text.substring(to)),
        ],
      ]),
      style: style,
    );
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
            onTapUp: (d) => _at = d.globalPosition,
            onTap: () {
              final at = _at;
              _at = null;
              _tap(i, at);
            },
            child: AnimatedContainer(
              duration: takes(context, 170),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: on ? look.much.withValues(alpha: _part != null ? .22 : look.dark ? .55 : .6) : look.much.withValues(alpha: 0), borderRadius: BorderRadius.vertical(top: Radius.circular(first ? 14 : 0), bottom: Radius.circular(last ? 14 : 0))),
              child: line(i),
            ),
          ),
        ),
      );
    }

    final page = CustomScrollView(center: _here, slivers: [
      SliverList.builder(itemCount: start, itemBuilder: (_, i) => at(start - 1 - i)),
      SliverList.builder(key: _here, itemCount: count - start, itemBuilder: (_, i) => at(start + i)),
      const SliverToBoxAdapter(child: SizedBox(height: 14)),
    ]);
    if (!_byWord) return page;
    // Held with a finger, or drawn with the mouse.
    return GestureDetector(
      onLongPressStart: (d) => _hold(d.globalPosition),
      onLongPressMoveUpdate: (d) => _draw(d.globalPosition),
      child: GestureDetector(supportedDevices: const {PointerDeviceKind.mouse}, dragStartBehavior: DragStartBehavior.down, onPanStart: (d) => _hold(d.globalPosition), onPanUpdate: (d) => _draw(d.globalPosition), child: page),
    );
  }

  Offset? _at;

  final _starts = Expando<int>();

  Widget _foot(Look look, _Step? step) {
    final ready = step is _Verses || step is _Reading, busy = _busy.isNotEmpty;
    return Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: look.line.withValues(alpha: .7)))),
      padding: const EdgeInsets.fromLTRB(20, 8, 14, 12),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DelveBar(ark: ark),
        if (busy) Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(children: [SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2.4, color: look.accent)), const SizedBox(width: 10), Expanded(child: Text(_busy, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: look.quiet)))])),
        if (_wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(children: [Expanded(child: Text(_wrong, style: TextStyle(fontSize: 14, color: look.ink))), if (_retry case final again?) Padding(padding: const EdgeInsets.only(left: 8), child: Pill('Try again', icon: Icons.refresh_rounded, onTap: again))])),
        if (ready && _took != null)
          Padding(
            padding: const EdgeInsets.only(right: 6, bottom: 2),
            child: Row(children: [
              Expanded(child: Text(_part != null ? 'Tap where the words end.' : _came && _took!.$1 < _took!.$2 ? 'Tap the one that\'s meant to take only that.' : _byWord ? 'Tap a word to take only some.' : 'It goes on all of it: this Bible doesn\'t mark single words.', style: TextStyle(fontSize: 13.5, height: 1.35, color: look.quiet))),
              const SizedBox(width: 8),
              _part != null ? Pill('All its words', onTap: _whole) : Pill('Take nothing', onTap: _none),
            ]),
          ),
        if (widget.bubbles)
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 2, right: 6),
            child: Segments<bool>(
              all: const [(false, 'As words', Icons.link_rounded), (true, 'As a bubble', Icons.bubble_chart_outlined)],
              chosen: _round,
              onPick: (v) {
                setState(() => _round = v);
                if (!_edits) ark.choose('link bubble', v);
              },
            ),
          ),
        if (!widget.placing) MergeSemantics(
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
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_shown, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: look.accent)),
                  if (_edits && _shown != widget.name) Text('It was ${widget.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: look.quiet)),
                ]),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _put,
                icon: Icon(widget.placing ? Icons.place_outlined : _edits ? Icons.check_rounded : Icons.add_link_rounded, size: 20),
                label: Text(widget.placing ? 'Put it here' : !_edits ? 'Insert' : _shown != widget.name || _round != widget.round ? 'Change it' : _with && _took != null ? 'Add the quote' : 'Done'),
              ),
            ]),
          ),
        // The words can go under a link that stays what it is.
        if (_edits && ready && _took != null && _shown != widget.name)
          Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: _only, icon: const Icon(Icons.format_quote_rounded, size: 20), label: const Text('Leave the link, only add the words'))),
      ]),
    );
  }

  void _turn() {
    setState(() => _with = !_with);
    if (!_edits) ark.choose('link words', _with);
  }
}

/// One publication that was used lately, and what was used in it.
class _Lately extends StatelessWidget {
  const _Lately({required this.ark, required this.publication, required this.all, required this.onAll, required this.onOne});
  final Ark ark;
  final String publication;
  final List<Read> all;
  final VoidCallback onAll;
  final ValueChanged<Read> onOne;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        colour: look.soft,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 4), child: GestureDetector(onTap: onAll, child: Cover(shelf: ark.shelf, publication: publication, width: 44))),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onAll,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 2, 6),
                  child: Row(children: [
                    Expanded(child: Text(publicationName(publication), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15.5, height: 1.25, fontWeight: FontWeight.w800, color: look.ink))),
                    Icon(Icons.chevron_right_rounded, size: 22, color: look.quiet),
                  ]),
                ),
              ),
              for (final r in all)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onOne(r),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    child: Row(children: [
                      Icon(r.name.isEmpty ? Icons.article_outlined : Icons.link_rounded, size: 17, color: r.name.isEmpty ? look.quiet : look.accent, semanticLabel: r.name.isEmpty ? 'Read' : 'Linked'),
                      const SizedBox(width: 8),
                      Expanded(child: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, height: 1.25, color: look.ink))),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({this.shelf, this.cover, required this.icon, required this.tone, required this.title, required this.under, required this.onTap, this.onNow, this.words = false, this.mark = const {}, this.on = false});

  /// Where it was come from.
  final bool on;
  final IconData icon;
  final int tone;
  final String title, under;
  final Set<String> mark;
  final VoidCallback onTap;
  final VoidCallback? onNow;

  /// Of a whole publication: its cover in place of the sign.
  final Shelf? shelf;
  final String? cover;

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
        child: Ink(
          decoration: on ? BoxDecoration(color: look.much.withValues(alpha: .6), borderRadius: BorderRadius.circular(18)) : null,
          padding: const EdgeInsets.fromLTRB(12, 9, 4, 9),
          child: Row(crossAxisAlignment: words ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
            if (cover case final String c when shelf != null) Cover(shelf: shelf!, publication: c, width: 32) else Sign(icon, tone: tone),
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
