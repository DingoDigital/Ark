/// What the screens show. Knows nothing about JW Library's file format: the
/// import fills it (docs/FORMAT.md), and until then `sample.dart` does.
library;

class Book {
  const Book(this.number, this.short, this.name, this.chapters);
  final int number;
  final String short, name;
  final int chapters;
}

/// A highlight: words [start] to [end] of a verse, as JW Library counts them.
class Mark {
  const Mark(this.colour, this.book, this.chapter, this.verse, this.start, this.end);
  final int colour, book, chapter, verse, start, end;
}

class Note {
  const Note({required this.title, required this.text, required this.changed, required this.device, this.colour = 0, this.book, this.chapter, this.verse, this.tags = const []});
  final String title, text, device;
  final DateTime changed;

  /// 1 to 6 as in JW Library; 0 is plain.
  final int colour;
  final int? book, chapter, verse;
  final List<String> tags;

  String get place {
    if (book == null) return 'On its own';
    final name = books[book! - 1].name;
    if (chapter == null) return name;
    return verse == null ? '$name $chapter' : '$name $chapter:$verse';
  }
}

class Study {
  Study({required List<Note> notes, required this.marks}) : notes = [...notes]..sort((a, b) => b.changed.compareTo(a.changed));

  /// Newest first.
  final List<Note> notes;
  final List<Mark> marks;

  late final Map<int, int> _notesIn = _count(notes.map((n) => n.book));
  late final Map<int, int> _marksIn = _count(marks.map((m) => m.book));
  late final List<String> tags = ({for (final n in notes) ...n.tags}.toList())..sort();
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
  Map<int, int> coloursIn(int book) {
    final c = _count(marks.where((m) => m.book == book).map((m) => m.colour));
    return {for (final k in c.keys.toList()..sort()) k: c[k]!};
  }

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

  /// Every word typed must be somewhere in the note, its place or its tags.
  List<Note> find(String words, {int? colour, String? tag}) {
    final want = words.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return notes.where((n) {
      if (colour != null && n.colour != colour) return false;
      if (tag != null && !n.tags.contains(tag)) return false;
      final all = '${n.title} ${n.text} ${n.place} ${n.tags.join(' ')}'.toLowerCase();
      return want.every(all.contains);
    }).toList();
  }
}

/// The 39 books of the Hebrew-Aramaic Scriptures come first.
const hebrewBooks = 39;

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
