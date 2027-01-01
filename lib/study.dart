/// What the screens show. Knows nothing about JW Library's file format: the
/// import fills it (docs/FORMAT.md), and until then `sample.dart` does.
library;

import 'asked.dart';
import 'package:flutter/foundation.dart' show listEquals;

import 'jw/place.dart';
import 'rich.dart';
import 'scripture.dart';
import 'search.dart';
import 'vault/change.dart';

class Book {
  const Book(this.number, this.short, this.name, this.chapters);
  final int number;
  final String short, name;
  final int chapters;
}

/// A highlight: words [start] to [end] of a verse, as JW Library counts them;
/// an [end] of -1 is the end of the verse. In a publication, [verse] is the
/// paragraph and there's no book.
class Mark {
  const Mark(this.colour, this.book, this.chapter, this.verse, this.start, this.end, {this.id = '', this.symbol, this.language});
  final String id;

  /// The Bible it was made in: its words are that Bible's.
  final String? symbol;
  final int? language;

  /// The same colour, but on words that aren't these: shown as a small bar.
  Mark get elsewhere => _elsewhere[this] ??= Mark(colour, book, chapter, verse, -1, -1, id: id, symbol: symbol, language: language);
  static final _elsewhere = Expando<Mark>();
  final int colour, book, chapter, verse, start, end;
}

class Note {
  const Note({this.id = '', this.at, this.article = '', this.mark, this.paragraph, required this.title, required this.text, required this.changed, required this.device, this.colour = 0, this.book, this.chapter, this.verse, this.tags = const [], this.kept, this.before});
  final String id, title, text, device;

  /// The formatted words (rich.dart), and those from before JW Library changed them.
  final String? kept, before;
  ({Rich rich, bool changed}) get rich => Rich.on(text, kept);

  /// The article's own title, where JW Library knows it.
  final String article;

  /// Where JW Library has it, and the highlight it hangs on.
  final Place? at;
  final String? mark;
  final int? paragraph;
  final DateTime changed;

  /// 1 to 6 as in JW Library; 0 is plain. Of its highlight, or without one a
  /// colour only Ark knows.
  final int colour;
  final int? book, chapter, verse;
  final List<String> tags;

  /// The place with everything known about it: an article's title and where
  /// that article is.
  String get where => book != null || at == null || article.isEmpty || !publications.containsKey(at!.symbol) ? place : '$article, ${publicationName(at!.publication)}';

  String get place {
    if (book == null) {
      if (at == null) return 'On its own';
      // An unknown short name says nothing; the article's title does.
      return article.isNotEmpty && !publications.containsKey(at!.symbol) ? article : publicationName(at!.publication);
    }
    final name = books[book! - 1].name;
    if (chapter == null) return name;
    return verse == null ? '$name $chapter' : '$name $chapter:$verse';
  }
}

/// A study: Ark's own, not tied to a note, and never sent to JW Library. In
/// the vault it's a `page`, as it was first called.
class Leaf {
  Leaf({this.under, required this.id, required this.title, required this.text, required this.section, required this.changed, this.kept, this.tags = const [], this.sticky = false, this.colour = 0});
  final String id, title, text;

  /// The study it's in.
  final String? under;

  /// Its folder, "Talks" or "Talks/Public talks"; empty for none.
  final String section;

  /// A small note with ticks, and its colour.
  final bool sticky;
  final int colour;
  final String? kept;
  final List<String> tags;

  /// Ark's first pages had signs in them, such as "# ".
  Rich get rich => Rich.on(text, kept, signs: true).rich;
  late final plain = kept == null ? rich.text : text;

  /// The words of what lies free on the page, such as a table.
  late final laid = kept != null && kept!.contains('"placed"') ? rich.laid : '';

  /// The title, or failing that its first words.
  String get name => title.isNotEmpty ? title : plain.trim().isEmpty ? 'No title' : glance(plain.trim().split('\n').first);
  final DateTime changed;
}

String laidIn(Leaf p) => p.laid.isEmpty ? p.plain : '${p.plain}\n${p.laid}';

/// What was typed in a box of a publication, such as above a paragraph of the
/// Watchtower.
class Answer {
  const Answer(this.id, this.at, this.box, this.text);
  final String id, box, text;
  final Place at;

  /// A box to tick, not one to write in: JW Library keeps 1 or 0 for it. It's
  /// kept, sent and restored like the others, but there's nothing to read in it.
  bool get tick => text == '0' || text == '1';
}

class Bookmark {
  const Bookmark(this.id, this.title, this.snippet, this.at, this.block);

  /// The publication and which of its ten places.
  final String id;
  final String title, snippet;
  final Place at;
  final List<int>? block;
  int? get verse => block?[0] == 2 ? block![1] : null;
  int? get paragraph => block?[0] == 1 ? block![1] : null;
}

/// The verses a text cites, each range by its first.
List<({int book, int chapter, int verse})> versesIn(String text) => [for (final c in citesIn(text)) for (final v in c.verses) (book: c.book, chapter: c.chapter, verse: v.$1)];

/// A note as it was last made, and what it was made from.
class _Seen {
  _Seen(this.turn, this.mark, this.around, this.note);
  final int turn;
  final int? mark;
  final Object around;
  final Note note;

  /// The highlights it was last held against.
  Object? marks;
}

class Study {
  Study({required List<Note> notes, required this.marks, this.pages = const [], this.kept = const [], this.closed = const [], this.bookmarks = const [], this.answers = const {}, this.titles = const {}, this.elsewhere = const {}, this.inDocuments = const {}}) : notes = _newest(notes);

  static List<Note> _newest(List<Note> all) {
    for (var i = 1; i < all.length; i++) {
      if (all[i].changed.isAfter(all[i - 1].changed)) return [...all]..sort((a, b) => b.changed.compareTo(a.changed));
    }
    return all;
  }

  /// Newest first.
  final List<Note> notes;
  final List<Mark> marks;
  final List<Leaf> pages;

  /// What's in a locked folder: in no list, only in the folder itself. [kept]
  /// is open now, [closed] isn't, and is only known to be there.
  final List<Leaf> kept, closed;
  Iterable<Leaf> get every => pages.followedBy(kept).followedBy(closed);

  /// What's marked as a question in any of them.
  late final asks = Ask.of(this);
  final List<Bookmark> bookmarks;

  /// By document, each in the order of its boxes.
  final Map<int, List<Answer>> answers;

  /// What documents are called, by [Place.key].
  final Map<String, String> titles;

  /// Highlights outside the Bible, counted by [Place.key].
  final Map<String, int> elsewhere;

  /// The same highlights, by document.
  final Map<int, List<Mark>> inDocuments;

  /// JW Library's own name for an article where it's known, so notes join.
  Place article(String publication, int document, int language) {
    for (final n in notes) {
      if (n.at?.document == document) return n.at!;
    }
    final known = _part('known', [elsewhere, titles], () {
      final out = <int, Place>{};
      for (final k in elsewhere.keys.followedBy(titles.keys)) {
        final p = Place.parse(k);
        if (p.document case final int d) out[d] ??= p;
      }
      return out;
    });
    if (known[document] case final Place p) return p;
    final bits = publication.split('|');
    return Place(symbol: bits.first, issue: int.tryParse(bits.elementAtOrNull(1) ?? '') ?? 0, language: language, document: document);
  }

  factory Study.from(Records records, {Map<int, String> own = const {}, bool Function(String section)? locked, bool Function(String section)? shut}) {
    final names = <String, String>{
      for (final r in records.of('setting'))
        if (r.id.startsWith('from:')) r.id.substring(5): '${r['name']}',
    };
    final (marks, elsewhere, inDocuments) = _part('marks', [records.stamp('mark')], () {
      final marks = <Mark>[], elsewhere = <String, int>{}, inDocuments = <int, List<Mark>>{};
      for (final r in records.of('mark')) {
        final (at, key, its) = _once(_marked, r, r.turn, () => _marksOf(r));
        if (at == null || (r['words'] as List?)?.isEmpty == true) continue; // only a note's colour
        if (at.isBible && at.chapter != null) {
          marks.addAll(its);
          continue;
        }
        elsewhere[key] = (elsewhere[key] ?? 0) + 1;
        if (its.isNotEmpty) (inDocuments[at.document!] ??= []).addAll(its);
      }
      return (marks, elsewhere, inDocuments);
    });
    final tagged = [records.stamp('tagged'), records.stamp('tag')], tags = _part('tags', tagged, () {
      final tags = <String, List<String>>{};
      for (final r in records.of('tagged')) {
        final i = r.id.indexOf('|'), tag = r.id.substring(i + 1);
        if (!(records['tag/$tag']?.gone ?? false)) (tags[r.id.substring(0, i)] ??= []).add(tag);
      }
      return tags;
    });
    final answers = _part('answers', [records.stamp('answer')], () {
      final answers = <int, List<Answer>>{};
      for (final r in records.of('answer')) {
        if (_place(r['place']) case final Place at when at.document != null) (answers[at.document!] ??= []).add(Answer(r.id, at, r.id.substring(r.id.lastIndexOf(' ') + 1), drawn('${r['text'] ?? ''}')));
      }
      int box(Answer a) => int.tryParse(a.box.replaceAll(RegExp(r'\D'), '')) ?? 0;
      for (final all in answers.values) {
        all.sort((a, b) => box(a).compareTo(box(b)));
      }
      return answers;
    });
    final titles = _part('titles', [records.stamp('place')], () => {for (final r in records.of('place')) r.id: drawn('${r['title']}').trim()});
    // While one note is written nothing around the others changes: then they
    // aren't even looked into, and only the one that did finds a new place.
    // A highlight only touches the note that's on it.
    final around = _part('around', [...tagged, records.stamp('place'), records.stamp('setting'), for (final e in own.entries) ...[e.key, e.value]], Object.new);
    final lit = records.stamp('mark');
    List<Note> notes() {
      final same = <Note>[], other = <Note>[], was = _sorted;
      for (final r in records.of('note')) {
        final had = _seen[r], still = had != null && had.turn == r.turn && identical(had.around, around);
        // No highlight changed since: then its own didn't either.
        if (still && identical(had.marks, lit)) {
          same.add(had.note);
          continue;
        }
        final mark = r['mark'] == null ? null : records['mark/${r['mark']}'];
        if (still && had.mark == mark?.turn) {
          had.marks = lit;
          same.add(had.note);
          continue;
        }
          final at = _place(r['place']), block = r['block'] as List?, title = at == null ? '' : titles[at.key] ?? own[at.document] ?? '', from = names[r.writers.keys.first] ?? 'another device', on = (tags[r.id] ?? [])..sort();
          final n = _once(_noted, r, (r.turn, mark?.turn, title, from, on.join('\n')), () => Note(
            id: r.id, at: at, article: title, mark: mark == null || mark.gone ? null : mark.id, title: drawn('${r['title'] ?? ''}').replaceAll('\n', ' '), text: drawn('${r['text'] ?? ''}'), //
            changed: DateTime.tryParse('${r['modified'] ?? r['created'] ?? ''}') ?? DateTime.fromMillisecondsSinceEpoch(r.writers.values.first),
            device: from,
            colour: (mark == null || mark.gone ? r['tint'] : mark['colour']) as int? ?? 0,
            kept: r['rich'] as String?, before: r['before'] as String?,
            book: at != null && at.isBible ? at.book : null, chapter: at != null && at.isBible ? at.chapter : null,
            verse: block != null && block[0] == 2 ? block[1] as int? : null, paragraph: block != null && block[0] == 1 ? block[1] as int? : null,
            tags: on,
          ));
        _seen[r] = _Seen(r.turn, mark?.turn, around, n)..marks = lit;
        other.add(n);
      }
      int by(Note a, Note b) => b.changed.compareTo(a.changed);
      if (was == null || other.length > 50 || same.length > was.length) return _sorted = [...same, ...other]..sort(by);
      final keep = Set<Note>.identity()..addAll(same), out = [for (final n in was) if (keep.contains(n)) n];
      if (out.length != same.length) return _sorted = [...same, ...other]..sort(by);
      for (final n in other) {
        final i = out.indexWhere((x) => by(n, x) <= 0);
        out.insert(i < 0 ? out.length : i, n);
      }
      return _sorted = out;
    }

    final leaves = [for (final r in records.of('page')) _once(_leaves, r, (r.turn, (tags[r.id] ?? const []).join('\n')), () => Leaf(id: r.id, under: r['under'] as String?, title: drawn('${r['title'] ?? ''}'), text: drawn('${r['text'] ?? ''}'), section: '${r['section'] ?? ''}', sticky: r['sticky'] == true, colour: r['tint'] as int? ?? 0, kept: r['rich'] as String?, tags: (tags[r.id] ?? [])..sort(), changed: DateTime.tryParse('${r['modified']}') ?? DateTime(2027)))]
      ..sort((a, b) => b.changed.compareTo(a.changed));
    bool hidden(Leaf p) => p.section.isNotEmpty && (locked?.call(p.section) ?? false);
    return Study(
      marks: marks,
      elsewhere: elsewhere,
      inDocuments: inDocuments,
      answers: answers,
      titles: titles,
      notes: _part('notes', [records.stamp('note'), records.stamp('mark'), around], notes),
      pages: [for (final p in leaves) if (!hidden(p)) p],
      kept: [for (final p in leaves) if (hidden(p) && !(shut?.call(p.section) ?? false)) p],
      closed: [for (final p in leaves) if (hidden(p) && (shut?.call(p.section) ?? false)) p],
      bookmarks: [
        for (final r in records.of('bookmark'))
          if (_place(r['place']) case final Place at)
            Bookmark(r.id, drawn('${r['title'] ?? ''}'), drawn('${r['snippet'] ?? ''}'), at, switch (r['block']) { [final int a, final int b] => [a, b], _ => null }),
      ],
    );
  }

  late final Map<String, Leaf> _pages = {for (final p in pages.followedBy(kept)) p.id: p};
  Leaf? page(String? id) => _pages[id];

  /// The study [p] is in. A deleted one holds nothing, and two that were put
  /// into each other on two devices both stay in sight.
  Leaf? above(Leaf p) {
    final up = _pages[p.under], seen = {p.id};
    for (Leaf? at = up; at != null; at = _pages[at.under]) {
      if (!seen.add(at.id)) return null;
    }
    return up;
  }

  late final Map<String, List<Leaf>> _within = () {
    final out = <String, List<Leaf>>{};
    for (final p in pages.followedBy(kept)) {
      if (above(p) case final Leaf up) (out[up.id] ??= []).add(p);
    }
    return out;
  }();

  /// The studies in one, newest first.
  List<Leaf> within(String id) => _within[id] ?? const [];

  // Thousands of notes and highlights, of which a tap changes one: the others
  // are kept as they were made.
  static final _parts = <String, (List<Object?>, Object)>{};
  static T _part<T extends Object>(String name, List<Object?> from, T Function() make) {
    if (_parts[name] case (final was, final T it) when listEquals(was, from)) return it;
    final it = make();
    _parts[name] = (from, it);
    return it;
  }

  static List<Note>? _sorted;
  static final _seen = Expando<_Seen>(), _leaves = Expando<(Object, Leaf)>();
  static final _noted = Expando<(Object, Note)>(), _marked = Expando<(Object, (Place?, String, List<Mark>))>();
  static T _once<T>(Expando<(Object, T)> had, Record r, Object now, T Function() make) {
    if (had[r] case (final was, final it) when was == now) return it;
    final it = make();
    had[r] = (now, it);
    return it;
  }

  static (Place?, String, List<Mark>) _marksOf(Record r) {
    final at = _place(r['place']), colour = r['colour'] as int? ?? 0, words = (r['words'] as List?) ?? const [];
    if (at == null) return (null, '', const []);
    return (at, at.key, [
      for (final w in words)
        if (at.isBible && at.chapter != null) ...[
          if (w case [2, final int verse, final int? start, final int? end]) Mark(colour, at.book!, at.chapter!, verse, start ?? 0, end ?? -1, id: r.id, symbol: at.symbol, language: at.language),
        ] else if (w case [1, final int pid, final int? start, final int? end] when at.document != null)
          Mark(colour, 0, 0, pid, start ?? 0, end ?? -1, id: r.id),
    ]);
  }

  static final _places = <String, Place?>{};
  static Place? _place(Object? key) {
    if (key is! String) return null;
    if (_places.length > 20000) _places.clear();
    return _places.putIfAbsent(key, () {
      try {
        return Place.parse(key);
      } on FormatException {
        return null;
      }
    });
  }

  /// Publications that something was written in or marked, also only a box or a
  /// bookmark.
  late final Set<String> used = {
    for (final p in publications) p.key,
    for (final all in answers.values) for (final a in all) if (!a.tick) a.at.publication,
    for (final b in bookmarks) if (!b.at.isBible) b.at.publication,
  };

  /// Publications that hold something, by name.
  late final List<({String key, int notes, int marks})> publications = () {
    final n = <String, int>{}, m = <String, int>{};
    for (final x in notes) {
      if (x.book == null && x.at != null) n[x.at!.publication] = (n[x.at!.publication] ?? 0) + 1;
    }
    for (final e in elsewhere.entries) {
      final p = Place.parse(e.key).publication;
      m[p] = (m[p] ?? 0) + e.value;
    }
    return [for (final k in {...n.keys, ...m.keys}) (key: k, notes: n[k] ?? 0, marks: m[k] ?? 0)]..sort((a, b) => publicationName(a.key).compareTo(publicationName(b.key)));
  }();
  late final Map<int, List<Note>> _onDocument = () {
    final out = <int, List<Note>>{};
    for (final n in notes) {
      if (n.at?.document case final d?) (out[d] ??= []).add(n);
    }
    return out;
  }();
  List<Note> onDocument(int id) => [...?_onDocument[id]];
  late final List<Note> loose = notes.where((n) => n.at == null && n.book == null).toList();

  /// What each [Note], [Leaf] and [Answer] cites, once it's been read for it.
  static final _cited = Expando<List<Cite>>();
  static final _digit = RegExp(r'\d');

  /// Those that weren't read for that yet, and their words.
  late final Map<Object, String> uncited = () {
    final out = <Object, String>{};
    for (final o in <Object>[...notes, ...pages, for (final all in answers.values) ...all]) {
      if (_cited[o] != null) continue;
      final t = wordsOf(o);
      // Nothing without a number refers to anything.
      _digit.hasMatch(t) ? out[o] = t : _cited[o] = const [];
    }
    return out;
  }();

  static void learn(Object o, List<Cite> cites) => _cited[o] = cites;

  /// Everything there is to read in one of them.
  static String wordsOf(Object o) => switch (o) { final Note n => '${n.title}\n${n.text}', final Leaf p => '${p.title}\n${p.plain}\n${p.laid}', final Answer a => a.text, _ => '' };

  late final Map<(int, int), List<(Cite, Object)>> _citing = () {
    final out = <(int, int), List<(Cite, Object)>>{};
    void take(Object o) {
      for (final c in _cited[o] ?? const <Cite>[]) {
        if (c.verses.isNotEmpty) (out[(c.book, c.chapter)] ??= []).add((c, o));
      }
    }

    notes.forEach(take);
    pages.forEach(take);
    for (final a in answers.values) {
      a.forEach(take);
    }
    return out;
  }();

  /// What says something about a verse without being attached to it.
  List<Object> elsewhereOn(int book, int chapter, int verse) => {
        for (final (c, o) in _citing[(book, chapter)] ?? const <(Cite, Object)>[])
          if (c.has(verse) && !(o is Note && o.book == book && o.chapter == chapter && o.verse == verse)) o,
      }.toList();

  /// The verses to show that at. A long passage, such as a whole chapter, is
  /// only shown at its first verse, though the others know of it too.
  Map<int, List<Object>> mentions(int book, int chapter) {
    final at = <int>{
      for (final (c, _) in _citing[(book, chapter)] ?? const <(Cite, Object)>[])
        for (final (a, b) in c.verses) ...[a, if (b - a < 5) for (var v = a + 1; v <= b; v++) v],
    };
    return {
      for (final v in at)
        if (elsewhereOn(book, chapter, v) case final all when all.isNotEmpty) v: all,
    };
  }

  late final Map<int, int> _notesIn = _count(notes.map((n) => n.book));
  late final Map<int, int> _marksIn = _count(marks.map((m) => m.book));

  /// The tags in use, most used first.
  late final List<String> tags = () {
    final n = <String, int>{};
    for (final t in [for (final x in notes) ...x.tags, for (final x in pages) ...x.tags]) {
      n[t] = (n[t] ?? 0) + 1;
    }
    return n.keys.toList()..sort((a, b) => n[a] != n[b] ? n[b]!.compareTo(n[a]!) : a.toLowerCase().compareTo(b.toLowerCase()));
  }();
  late final List<int> colours = ({for (final n in notes) if (n.colour > 0) n.colour}.toList())..sort();

  static Map<int, int> _count(Iterable<int?> all) {
    final out = <int, int>{};
    for (final b in all) {
      if (b != null) out[b] = (out[b] ?? 0) + 1;
    }
    return out;
  }

  int notesIn(int book) => _notesIn[book] ?? 0;
  int marksIn(int book) => _marksIn[book] ?? 0;

  /// How many highlights of each colour a book has, in JW Library's order.
  Map<int, int> coloursIn(int book) => _coloursIn[book] ?? const {};
  late final Map<int, Map<int, int>> _coloursIn = () {
    final by = <int, List<int>>{};
    for (final m in marks) {
      (by[m.book] ??= []).add(m.colour);
    }
    return by.map((book, all) {
      final c = _count(all);
      return MapEntry(book, {for (final k in c.keys.toList()..sort()) k: c[k]!});
    });
  }();

  /// The same of one chapter.
  Map<int, int> chapterColours(int book, int chapter) => _chapterColours[book * 1000 + chapter] ?? const {};
  late final Map<int, Map<int, int>> _chapterColours = () {
    final by = <int, List<int>>{};
    for (final m in marks) {
      (by[m.book * 1000 + m.chapter] ??= []).add(m.colour);
    }
    return by.map((at, all) {
      final c = _count(all);
      return MapEntry(at, {for (final k in c.keys.toList()..sort()) k: c[k]!});
    });
  }();
  int chapterNotes(int book, int chapter) => _chapterNotes[book * 1000 + chapter] ?? 0;
  late final Map<int, int> _chapterNotes = _count([for (final n in notes) if (n.book != null && n.chapter != null) n.book! * 1000 + n.chapter!]);

  Set<int> chaptersIn(int book) => {
        for (final n in notes)
          if (n.book == book && n.chapter != null) n.chapter!,
        for (final m in marks)
          if (m.book == book) m.chapter,
      };

  /// Where a book opens: its newest note, else its first highlight, else 1.
  int opensAt(int book) {
    for (final n in notes) {
      if (n.book == book && n.chapter != null) return n.chapter!;
    }
    final c = chaptersIn(book);
    return c.isEmpty ? 1 : c.reduce((a, b) => a < b ? a : b);
  }

  /// One chapter, verse by verse; only verses that hold something. Notes on
  /// the whole chapter come first, as verse 0.
  List<({int verse, List<Mark> marks, List<Note> notes})> chapter(int book, int chapter) {
    final m = marks.where((x) => x.book == book && x.chapter == chapter).toList();
    final n = notes.where((x) => x.book == book && x.chapter == chapter).toList();
    final verses = {for (final x in m) x.verse, for (final x in n) x.verse ?? 0}.toList()..sort();
    return [
      for (final v in verses)
        (
          verse: v,
          marks: m.where((x) => x.verse == v).toList()..sort((a, b) => a.start.compareTo(b.start)),
          notes: n.where((x) => (x.verse ?? 0) == v).toList(),
        ),
    ];
  }

  Index<Object>? _index;
  Future<void>? _making;

  /// What was ready to be searched before this: while he writes beside the
  /// list, each pause is another Study, and what was found stays in sight.
  static Index<Object>? _before;
  static Study? _wanted;
  static List<(String, double)> _says(Object x) => switch (x) {
        final Note n => [(n.title, 2.5), (n.tags.join(' '), 2), ('${n.place} ${n.article}', 1.4), (n.text, 1)],
        final Leaf p => [(p.title, 2.5), (p.tags.join(' '), 2), (p.section, 1.4), (laidIn(p), 1)],
        _ => const [],
      };

  /// Gets everything written ready to be searched. A few notes need no wait.
  bool get searchable => _index != null || notes.length + pages.length < 150;
  Future<void> prepare() {
    _wanted = this;
    return _making ??= () async {
      // Not at every pause: once it has been still for a moment.
      if (_before != null) {
        await Future<void>.delayed(const Duration(seconds: 3));
        if (!identical(_wanted, this)) {
          _making = null;
          return;
        }
      }
      _before = _index ??= await Index.made<Object>([...notes, ...pages], _says);
    }();
  }

  late final Map<String, Object> _now = {for (final n in notes) 'note ${n.id}': n, for (final p in pages) 'page ${p.id}': p};

  /// The notes and studies that are meant, the best first.
  List<Hit<Object>> find(String words, {int most = 300, bool Function(Object)? where}) {
    if (!searchable) {
      final had = _before;
      if (had == null) return const [];
      Object? now(Object x) => _now[x is Note ? 'note ${x.id}' : 'page ${(x as Leaf).id}'];
      return [
        for (final h in had.find(words, most: most, where: (x) => switch (now(x)) { final Object n => where == null || where(n), _ => false })) Hit(now(h.item)!, h.score, h.words, all: h.all),
      ];
    }
    return (_index ??= Index<Object>([...notes, ...pages], _says)).find(words, most: most, where: where);
  }
}

/// The 39 books of the Hebrew-Aramaic Scriptures come first.
const hebrewBooks = 39;

/// "Romans 12:2" as "Ro 12:2".
String brief(String place) => switch (books.where((b) => place.startsWith('${b.name} ')).firstOrNull) { final Book b => '${b.short}${place.substring(b.name.length)}', _ => place };

int chaptersOf(int book) => books[book - 1].chapters;

final List<Book> books = [
  for (final (i, b) in _books.indexed) Book(i + 1, b.$1, b.$2, b.$3),
];

const _books = [
  ('Ge', 'Genesis', 50), ('Ex', 'Exodus', 40), ('Le', 'Leviticus', 27), ('Nu', 'Numbers', 36),
  ('De', 'Deuteronomy', 34), ('Jos', 'Joshua', 24), ('Jg', 'Judges', 21), ('Ru', 'Ruth', 4),
  ('1Sa', '1 Samuel', 31), ('2Sa', '2 Samuel', 24), ('1Ki', '1 Kings', 22), ('2Ki', '2 Kings', 25),
  ('1Ch', '1 Chronicles', 29), ('2Ch', '2 Chronicles', 36), ('Ezr', 'Ezra', 10), ('Ne', 'Nehemiah', 13),
  ('Es', 'Esther', 10), ('Job', 'Job', 42), ('Ps', 'Psalms', 150), ('Pr', 'Proverbs', 31),
  ('Ec', 'Ecclesiastes', 12), ('Ca', 'Song of Solomon', 8), ('Isa', 'Isaiah', 66), ('Jer', 'Jeremiah', 52),
  ('La', 'Lamentations', 5), ('Eze', 'Ezekiel', 48), ('Da', 'Daniel', 12), ('Ho', 'Hosea', 14),
  ('Joe', 'Joel', 3), ('Am', 'Amos', 9), ('Ob', 'Obadiah', 1), ('Jon', 'Jonah', 4),
  ('Mic', 'Micah', 7), ('Na', 'Nahum', 3), ('Hab', 'Habakkuk', 3), ('Zep', 'Zephaniah', 3),
  ('Hag', 'Haggai', 2), ('Zec', 'Zechariah', 14), ('Mal', 'Malachi', 4),
  ('Mt', 'Matthew', 28), ('Mr', 'Mark', 16), ('Lu', 'Luke', 24), ('Joh', 'John', 21),
  ('Ac', 'Acts', 28), ('Ro', 'Romans', 16), ('1Co', '1 Corinthians', 16), ('2Co', '2 Corinthians', 13),
  ('Ga', 'Galatians', 6), ('Eph', 'Ephesians', 6), ('Php', 'Philippians', 4), ('Col', 'Colossians', 4),
  ('1Th', '1 Thessalonians', 5), ('2Th', '2 Thessalonians', 3), ('1Ti', '1 Timothy', 6), ('2Ti', '2 Timothy', 4),
  ('Tit', 'Titus', 3), ('Phm', 'Philemon', 1), ('Heb', 'Hebrews', 13), ('Jas', 'James', 5),
  ('1Pe', '1 Peter', 5), ('2Pe', '2 Peter', 3), ('1Jo', '1 John', 5), ('2Jo', '2 John', 1),
  ('3Jo', '3 John', 1), ('Jude', 'Jude', 1), ('Re', 'Revelation', 22),
];
