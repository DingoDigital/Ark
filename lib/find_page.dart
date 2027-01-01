import 'dart:async';

import 'package:flutter/material.dart' hide Tab;

import 'ark.dart';
import 'follow.dart';
import 'go.dart';
import 'jw/place.dart';
import 'look.dart';
import 'bubble.dart' show noteName;
import 'delve_view.dart';
import 'options.dart';
import 'parts.dart';
import 'reader/bible.dart' show Verse;
import 'reader/quote.dart';
import 'reader/seek.dart';
import 'reader/shelf.dart';
import 'search.dart';
import 'recording.dart';
import 'scripture.dart';
import 'study.dart';
import 'topics.dart';
import 'writing.dart' show folderName;

/// [text] with the words that were found standing out.
TextSpan marked(String text, Set<String> words, TextStyle style, Look look) {
  if (words.isEmpty) return TextSpan(text: text, style: style);
  final out = <TextSpan>[];
  var at = 0;
  for (final w in wordsIn(text)) {
    if (!words.contains(w.word)) continue;
    out
      ..add(TextSpan(text: text.substring(at, w.start)))
      ..add(TextSpan(text: text.substring(w.start, w.end), style: TextStyle(fontWeight: FontWeight.w800, color: look.accent)));
    at = w.end;
  }
  return TextSpan(style: style, children: [...out, TextSpan(text: text.substring(at))]);
}

/// What was typed as a scripture, also written wrongly or without its signs.
List<Aim> spotsOf(Ark ark, String typed) {
  final cited = ark.cites(typed);
  if (cited.isNotEmpty) return [for (final c in cited.take(3)) (book: c.book, chapter: c.chapter, verse: c.first, to: c.verses.first.$2 > c.first && c.verses.first.$2 < 999 ? c.verses.first.$2 : null)];
  final s = spotIn(typed, last: ark.bible == null ? null : (b, c) => ark.bible!.chapter(b, c).keys.lastOrNull ?? 176);
  return [?s];
}

enum Among { notes, bible, pubs }

/// Looks through everything at once: what he wrote, the Bible and publications,
/// or only some of them.
class FindPage extends StatefulWidget {
  const FindPage({super.key, required this.ark, this.words = '', this.only = const {}});
  final Ark ark;
  final String words;

  /// Empty is everything.
  final Set<Among> only;
  @override
  State<FindPage> createState() => _FindPageState();
}

class _FindPageState extends State<FindPage> {
  late final _words = TextEditingController(text: widget.words);
  final _focus = FocusNode();
  late Set<Among> _only = widget.only;
  late String _asked = widget.words.trim();
  Timer? _soon;

  /// How many of each are shown.
  final _shown = <Among, int>{};
  (Object?, List<Widget Function()>) _rows = (null, const []);
  Index<Titled>? _titles;
  Index<Para>? _read;

  /// Where a sentence somebody remembers stands.
  List<Told> _told = const [];
  StreamSubscription<List<Told>>? _telling;
  String _tellingOf = '';
  static bool _caughtUp = false;
  int _dugAt = 0;
  String _busy = '';
  Ark get ark => widget.ark;
  bool _on(Among p) => _only.isEmpty || _only.contains(p);

  @override
  void initState() {
    super.initState();
    if (widget.words.isEmpty) _focus.requestFocus();
    ark.bible?.prepare().then((_) => _tell()).ignore();
    () async {
      final here = await ark.shelf.titles(), years = await ark.shelf.years();
      _titles = await titleIndexSoon([...here, for (final y in years.values) ...y]);
      _tell();
      _read = await ark.shelf.passages();
      _tell();
    }().ignore();
    ark.delve.addListener(_dug);
    if (_asked.isNotEmpty) _sayings();
  }

  void _tell() => mounted ? setState(() {}) : null;

  void _dug() {
    final d = ark.delve;
    // Less and less often: each time everything is looked through.
    if (d.done == _dugAt || d.busy && d.done < _dugAt * 2 + 12 && d.done > _dugAt) return;
    _dugAt = d.done;
    _sayings(again: true);
  }

  void _sayings({bool again = false}) {
    final q = _asked.trim(), on = _on(Among.pubs) && wordsIn(q).length >= Telling.fewest;
    if (_tellingOf == '$q $on' && !again) return;
    _tellingOf = '$q $on';
    _telling?.cancel().ignore();
    if (!again || !on) _told = const [];
    if (!on) return;
    _telling = ark.shelf.told(q).listen((t) => mounted ? setState(() => _told = t) : null, onError: (Object _) {});
    ark.sayings.then((_) => mounted && !_caughtUp ? _sayings(again: _caughtUp = true) : null).ignore();
  }

  @override
  void dispose() {
    _soon?.cancel();
    _telling?.cancel().ignore();
    ark.delve.removeListener(_dug);
    _words.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _typed() {
    setState(() {}); // the cross to clear it
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 110), _look);
  }

  void _look() {
    if (!mounted) return;
    setState(() {
      _asked = _words.text; // a space at the end says that a word is whole
      _shown.clear();
    });
    _sayings();
  }

  void _pick(Among? p) => setState(() {
        _shown.clear();
        if (p == null) {
          _only = const {};
          return;
        }
        _only = _only.contains(p) ? ({..._only}..remove(p)) : {..._only, p};
        if (_only.length == Among.values.length) _only = const {};
        _sayings();
      });

  Future<void> _openTitle(Titled t) async {
    final go = Go.of(context);
    void show(int d) => go.document(t.publication, d);
    // With words of it typed, at the paragraph that has them.
    Future<void> at(Volume v, int d) async {
      final a = await ark.shelf.article(v, d);
      if (mounted) go.document(t.publication, d, paragraph: Telling.where(a, _asked)?.pid);
    }

    final words = wordsIn(_asked).length >= Telling.fewest;
    if (t.document case final d? when !words) return show(d);
    if (_busy.isNotEmpty) return;
    setState(() => _busy = 'Opening ${publicationName(t.publication)}');
    String? wrong;
    try {
      final v = await ark.shelf.full(t.publication), d = t.document ?? best(v.contents.map((c) => Titled(t.publication, c.title, c.document)), t.title, most: 1).firstOrNull?.document;
      if (d != null && words) {
        await at(v, d);
      } else if (mounted) {
        d == null ? go.publication(t.publication) : show(d);
      }
    } on ShelfError catch (e) {
      wrong = e.message;
    } catch (_) {
      wrong = 'That couldn\'t be opened.';
    }
    if (!mounted) return;
    setState(() => _busy = '');
    if (wrong != null) say(context, wrong);
  }

  @override
  Widget build(BuildContext context) => Follow(
        to: ark,
        builder: (context, _) {
          final look = Look.of(context), one = _only.length == 1, typed = _asked.trim();
          // Worked out once for the same words and the same things to look in:
          // the page is drawn at every letter, and at every change in Ark.
          final from = (_asked, _only, '$_shown', ark.study, ark.clips.length, ark.study.searchable, ark.bible, ark.bible?.searchable, _titles, _read, _told, look, DateUtils.dateOnly(DateTime.now()));
          if (_rows.$1 != from) {
            _rows = (from, []);
            if (typed.length > 1) _find(look, typed, one, _rows.$2);
          }
          final rows = _rows.$2;
          return Scaffold(
            appBar: AppBar(title: const Whole(Text('Search'))),
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(children: [
                  Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 10), child: SearchPill(hint: 'Words, a scripture, a story, a title', controller: _words, focus: _focus, onChanged: (_) => _typed(), onSubmitted: (_) => _look())),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(spacing: 6, children: [
                      Pill('Everything', on: _only.isEmpty, onTap: () => _pick(null)),
                      Pill('My notes', icon: Icons.sticky_note_2_outlined, on: _only.contains(Among.notes), onTap: () => _pick(Among.notes)),
                      Pill('Bible', icon: Icons.menu_book_rounded, on: _only.contains(Among.bible), onTap: () => _pick(Among.bible)),
                      Pill('Publications', icon: Icons.auto_stories_rounded, on: _only.contains(Among.pubs), onTap: () => _pick(Among.pubs)),
                    ]),
                  ),
                  if (_busy.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(22, 4, 22, 8), child: Row(children: [SizedBox.square(dimension: 15, child: CircularProgressIndicator(strokeWidth: 2.4, color: look.accent)), const SizedBox(width: 10), Expanded(child: Text(_busy, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: look.quiet)))])),
                  Expanded(
                    child: rows.isEmpty
                        ? SingleChildScrollView(padding: const EdgeInsets.fromLTRB(30, 30, 30, 30), child: Column(children: [const Porthole(), const SizedBox(height: 14), Text(_quiet(typed), textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet))]))
                        : ListView.builder(padding: const EdgeInsets.only(bottom: 24), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, itemCount: rows.length, itemBuilder: (_, i) => rows[i]()),
                  ),
                ]),
              ),
            ),
          );
        },
      );

  String _quiet(String typed) {
    if (typed.length < 2) return 'A few words are enough. They can be in any order, and spelling doesn\'t matter much: "nebuchadnezer statue", "jhon 3 16", "good samaritan".';
    if (_on(Among.bible) && ark.bible == null && _only.length == 1) return 'Words can be searched once a Bible is on this device.';
    if (_on(Among.bible) && !(ark.bible?.searchable ?? true) || _on(Among.notes) && !ark.study.searchable) return 'Getting ready…';
    return 'Nothing comes close to that.';
  }

  void _find(Look look, String typed, bool one, List<Widget Function()> rows) {
    final go = Go.of(context), bible = ark.bible, spots = spotsOf(ark, typed);

    /// A few of each kind, and more when they're asked for.
    void part<T>(Among p, String name, List<T> all, Widget Function(T) row) {
      if (all.isEmpty) return;
      final most = _shown[p] ?? (one ? 20 : 4), left = all.length - most;
      if (!one) rows.add(() => Padding(padding: const EdgeInsets.fromLTRB(22, 14, 22, 7), child: Semantics(header: true, child: Text(name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: look.ink)))));
      for (final x in all.take(most)) {
        rows.add(() => row(x));
      }
      if (left > 0) rows.add(() => Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(left: 12), child: TextButton(onPressed: () => setState(() => _shown[p] = most + 20), child: Text('Show more')))));
    }

    for (final s in _on(Among.bible) ? spots : const <Aim>[]) {
      rows.add(() => _Card(icon: Icons.menu_book_rounded, title: 'Open ${spotName(s)}', strong: true, onTap: () => go.verse(s.book, s.chapter, s.verse)));
    }
    if (_on(Among.bible)) {
      for (final t in topicsFor(typed)) {
        rows.add(() => _Topic(topic: t.item, words: t.words, onOpen: (c) => go.verse(c.book, c.chapter, c.first)));
      }
    }
    if (_on(Among.notes)) {
      if (!ark.study.searchable) ark.study.prepare().then((_) => _tell()).ignore();
      // A scripture: the notes that stand there.
      bool there(Object x) => x is Note && (x.at?.isBible ?? false) && spots.any((s) => x.at!.book == s.book && x.at!.chapter == s.chapter && (s.verse == null || x.where == spotName(s)));
      part(Among.notes, 'My notes', spots.isEmpty ? ark.study.find(_asked) : [for (final n in ark.study.notes.where(there)) Hit<Object>(n, 1, const {})], (h) => switch (h.item) {
            final Note n => Held(title: () => noteName(n), all: () => noteOptions(context, ark, n), child: _Card(icon: Icons.sticky_note_2_outlined, dot: n.colour, over: n.where, title: n.title, under: glimpse(n.text, h.words), words: h.words, onTap: () => go.note(n))),
            final Leaf p => Held(title: () => p.name, all: () => leafOptions(context, ark, p), child: _Card(icon: p.sticky ? Icons.push_pin_outlined : Icons.history_edu_rounded, over: p.section.isEmpty ? (p.sticky ? 'Sticky note' : 'Study') : folderName(p.section), title: p.title, under: glimpse(p.plain, h.words), words: h.words, onTap: () => p.sticky ? go.sticky(p) : go.page(p))),
            _ => const SizedBox.shrink(),
          });
    }
    if (_on(Among.notes) && spots.isEmpty) {
      final said = {for (final w in wordsIn(typed)) w.word};
      part(Among.notes, 'In recordings', [for (final c in ark.clips) if (ark.heardIn(c, typed) case final s?) (c, s)], ((Recorded, String) x) => _Card(icon: Icons.graphic_eq_rounded, title: x.$1.title, under: x.$2, words: said, onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => RecordingPage(ark: ark, id: x.$1.id, words: typed))).ignore()));
    }
    // A scripture that's typed whole isn't also a few numbers to look for.
    if (_on(Among.bible) && bible != null && spots.isEmpty) {
      part<Hit<Verse>>(Among.bible, 'In the Bible', bible.search(_asked), (h) {
        final v = h.item;
        return _Card(over: '${bible.name(v.book)} ${v.chapter}${v.verse == 0 ? '' : ':${v.verse}'}', under: v.text.replaceAll('\n', ' '), words: h.words, read: true, onTap: () => go.verse(v.book, v.chapter, v.verse));
      });
    }
    if (_on(Among.pubs) && spots.isEmpty) {
      part(Among.pubs, 'In publications', _pubs(typed), (Widget w) => w);
      if (wordsIn(typed).length >= Telling.fewest) {
        rows.add(() => Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
              child: Align(alignment: Alignment.centerLeft, child: Pill('Look for this sentence in more', icon: Icons.format_quote_rounded, onTap: () => lookInMore(context, ark))),
            ));
      }
    }
  }

  /// Issues, books by name, articles by title, and the words of what was read
  /// here before.
  List<Widget> _pubs(String typed) {
    final go = Go.of(context), a = Asked.read(typed), out = <Widget>[], seen = <String>{};
    for (final c in pubsIn(typed).where((c) => c.end - c.start > typed.length * .6).take(2)) {
      seen.add(c.publication);
      out.add(_Card(icon: Icons.auto_stories_rounded, title: c.name, under: publicationName(c.publication), strong: true, onTap: () => go.quote(c)));
    }
    void place(String key) {
      if (!seen.add(key)) return;
      final to = a.page == null && a.part == null ? null : PubCite(key, publicationName(key), page: a.page, pageTo: a.pageTo, part: a.magazine ? null : a.part, from: a.from, to: a.to);
      out.add(_Card(icon: Icons.auto_stories_rounded, title: publicationName(key), under: to == null ? '' : a.page != null ? 'Page ${a.page}' : 'Chapter ${a.part}', onTap: () => to == null ? go.publication(key) : go.quote(to)));
    }

    if (a.words.length < 2 || a.month != null) a.issues(DateTime.now()).take(26).forEach(place);
    for (final s in a.symbols) {
      if (!const {'w', 'wp', 'g', 'mwb'}.contains(s) && (a.words.length < 2 || !s.startsWith('it'))) place('$s|0');
    }
    if (a.words.length < 2) return out;
    if (a.symbols.isEmpty) {
      for (final s in pubsNamed(a.words, most: 3)) {
        place('$s|0');
      }
    }
    final found = <(double, Widget)>[], articles = <String>{}, long = wordsIn(typed).length > 4, says = <Widget>[];
    for (final t in _told) {
      final p = t.para;
      articles.add('${p.publication} ${p.document}');
      says.add(_Card(icon: Icons.format_quote_rounded, over: '${p.title.isEmpty ? '' : '${p.title}, '}${publicationName(p.publication)}', under: glimpse(p.text, t.words), words: t.words, read: true, onTap: () => go.document(p.publication, p.document, paragraph: p.paragraph)));
    }
    for (final h in _titles == null ? const <Hit<Titled>>[] : bestIn(_titles!, a.words, most: 40, where: a.fits)) {
      final t = h.item;
      if (t.document != null && !articles.add('${t.publication} ${t.document}')) continue;
      found.add((h.score * 1.6, _Card(icon: t.publication.startsWith('it') ? Icons.travel_explore_rounded : Icons.article_outlined, title: t.title, under: publicationName(t.publication), words: h.words, onTap: () => _openTitle(t))));
    }
    for (final h in _read?.find(a.words, most: 60) ?? const <Hit<Para>>[]) {
      final p = h.item;
      if (!a.fits(Titled(p.publication, '', null)) || !articles.add('${p.publication} ${p.document}')) continue;
      found.add((h.score, _Card(icon: Icons.format_quote_rounded, over: '${p.title.isEmpty ? '' : '${p.title}, '}${publicationName(p.publication)}', under: glimpse(p.text, h.words), words: h.words, read: true, onTap: () => go.document(p.publication, p.document, paragraph: p.paragraph))));
    }
    found.sort((x, y) => y.$1.compareTo(x.$1));
    final top = found.firstOrNull?.$1 ?? 0;
    final rest = [for (final (n, w) in found) if (n > top * .3) w];
    return [if (long) ...says, ...out, if (!long) ...says, ...rest];
  }
}

class _Card extends StatelessWidget {
  const _Card({this.icon, this.over = '', this.title = '', this.under = '', this.words = const {}, this.dot = 0, this.strong = false, this.read = false, required this.onTap});
  final IconData? icon;
  final String over, title, under;
  final Set<String> words;
  final int dot;

  /// Just what was asked for; [read]: it's text, not a name.
  final bool strong, read;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), small = TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: look.accent);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        colour: strong ? look.some : null,
        onTap: onTap,
        child: Row(crossAxisAlignment: over.isEmpty && under.isEmpty ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
          if (icon != null && over.isEmpty) Padding(padding: const EdgeInsets.only(right: 12, top: 1), child: Icon(icon, size: 20, color: look.accent)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (over.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(children: [
                    if (dot > 0) Container(width: 11, height: 11, margin: const EdgeInsets.only(right: 8), decoration: BoxDecoration(color: look.dot(dot), shape: BoxShape.circle)) else if (icon != null) Padding(padding: const EdgeInsets.only(right: 7), child: Icon(icon, size: 16, color: look.accent)),
                    Expanded(child: Text(over, maxLines: 1, overflow: TextOverflow.ellipsis, style: small)),
                  ]),
                ),
              if (title.isNotEmpty) Text.rich(marked(title, words, TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w700, color: look.ink), look), maxLines: 2, overflow: TextOverflow.ellipsis),
              if (under.isNotEmpty) Text.rich(marked(under, words, read ? TextStyle(fontFamily: serif, fontSize: 17, height: 1.4, color: look.ink) : TextStyle(fontSize: 15, height: 1.4, color: look.quiet), look), maxLines: read ? 7 : 3, overflow: TextOverflow.ellipsis),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A story or subject with a name of its own, and where it is.
class _Topic extends StatelessWidget {
  const _Topic({required this.topic, required this.words, required this.onOpen});
  final Topic topic;
  final Set<String> words;
  final ValueChanged<Cite> onOpen;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        colour: look.some,
        onTap: () => onOpen(topic.at.first),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(topic.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: look.ink)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final c in topic.at) Pill(c.name, onTap: () => onOpen(c))]),
        ]),
      ),
    );
  }
}
