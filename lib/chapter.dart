import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'book_map.dart' show holds;
import 'editor.dart';
import 'jw/place.dart';
import 'look.dart';
import 'pages.dart' show PageEditor;
import 'parts.dart';
import 'study.dart';

@immutable
class Spot {
  const Spot(this.book, this.chapter, {this.verse});
  final int book, chapter;

  /// Scrolled to when the chapter opens.
  final int? verse;

  @override
  bool operator ==(Object other) => other is Spot && other.book == book && other.chapter == chapter && other.verse == verse;
  @override
  int get hashCode => Object.hash(book, chapter, verse);
}

/// One chapter: verse numbers, their highlights as bars, and the notes beside
/// them (under them on a phone).
class ChapterPage extends StatefulWidget {
  const ChapterPage({super.key, required this.ark, required this.start});
  final Ark ark;
  final Spot start;
  @override
  State<ChapterPage> createState() => _ChapterPageState();
}

class _ChapterPageState extends State<ChapterPage> {
  late int _chapter = widget.start.chapter;
  final _verse = GlobalKey(), _tab = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final (key, where) in [(_verse, .15), (_tab, .5)]) {
        final c = key.currentContext;
        if (c != null) Scrollable.ensureVisible(c, alignment: where);
      }
    });
  }

  int get _book => widget.start.book;

  void _write({Note? note, int? verse}) => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => NoteEditor(ark: widget.ark, note: note, place: note == null ? Place.verse(_book, _chapter) : null, verse: verse),
      ));

  /// Asks which verse a new note belongs to.
  Future<void> _new() async {
    final c = TextEditingController(), last = widget.ark.bible?.chapter(_book, _chapter).keys.last ?? 176;
    final v = await showDialog<int>(
      context: context,
      builder: (context) {
        void done() {
          final n = int.tryParse(c.text.trim());
          if (n != null && n >= 1 && n <= last) Navigator.pop(context, n);
        }

        return AlertDialog(
          title: Text('Note on ${books[_book - 1].name} $_chapter'),
          content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Verse'), onSubmitted: (_) => done()),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), FilledButton(onPressed: done, child: const Text('Write'))],
        );
      },
    );
    if (v != null && mounted) _write(verse: v);
  }

  Future<void> _menu(int verse, String? text) async {
    final what = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Heading('${books[_book - 1].name} $_chapter:$verse'),
          Line(icon: Icons.edit_outlined, title: 'Write a note', onTap: () => Navigator.pop(context, 'note')),
          if (text != null) Line(icon: Icons.copy, title: 'Copy the verse', onTap: () => Navigator.pop(context, 'copy')),
          Line(icon: Icons.open_in_new, title: 'Open in JW Library', onTap: () => Navigator.pop(context, 'open')),
        ]),
      ),
    );
    if (!mounted) return;
    if (what == 'note') _write(verse: verse);
    if (what == 'open') await widget.ark.native.verse(_book, _chapter, verse);
    if (what == 'copy') {
      await Clipboard.setData(ClipboardData(text: '${text!.replaceAll('\n', ' ')} (${books[_book - 1].name} $_chapter:$verse)'));
      if (mounted) say(context, 'Copied.');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: widget.ark, builder: (context, _) => _page(context));

  Widget _page(BuildContext context) {
    final look = Look.of(context), book = books[_book - 1], ark = widget.ark, study = ark.study;
    final used = study.chaptersIn(book.number), text = ark.bible?.chapter(_book, _chapter), pages = study.mentions(_book, _chapter);
    final held = {for (final v in study.chapter(book.number, _chapter)) v.verse: v};
    final verses = [
      for (final v in ({...held.keys, ...?text?.keys, ...pages.keys}.toList()..sort())) held[v] ?? (verse: v, marks: const <Mark>[], notes: const <Note>[]),
    ];
    // Highlights are drawn to one scale in a chapter, by word position.
    final words = verses.expand((v) => v.marks).fold(32, (n, m) => max(n, m.end + 1));
    final offer = text != null
        ? const SizedBox.shrink()
        : Material(
              color: look.soft,
              child: Line(
                icon: Icons.menu_book_outlined,
                title: ark.fetching == null ? 'Show the Bible text here' : 'Downloading… ${(ark.fetching! * 100).round()}%',
                under: ark.fetching == null ? 'Downloads it once from jw.org, about 16 MB' : null,
                onTap: ark.fetching != null
                    ? null
                    : () async {
                        final wrong = await ark.fetchBible();
                        if (wrong != null && context.mounted) say(context, wrong);
                      },
              ),
            );
    return Scaffold(
      appBar: AppBar(title: Text('${book.name} $_chapter'), actions: [IconButton(tooltip: 'New note', icon: const Icon(Icons.note_add_outlined), onPressed: _new), const SizedBox(width: 4)]),
      body: SafeArea(
        top: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (book.chapters > 1)
            DecoratedBox(
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: look.line))),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(children: [
                  for (var c = 1; c <= book.chapters; c++)
                    _ChapterTab(key: c == widget.start.chapter ? _tab : null, number: c, on: c == _chapter, used: used.contains(c), onTap: () => setState(() => _chapter = c)),
                ]),
              ),
            ),
          Expanded(
            child: verses.isEmpty
                ? ListView(children: [offer, Center(child: Padding(padding: const EdgeInsets.all(32), child: Text('Nothing in this chapter yet.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: look.quiet))))])
                : LayoutBuilder(builder: (context, box) {
                    final beside = box.maxWidth >= 620;
                    return SingleChildScrollView(
                      key: ValueKey(_chapter),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [offer, Padding(
                      padding: EdgeInsets.fromLTRB(8, 16, beside ? 32 : 18, 32),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 860),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            for (final v in verses)
                              _Verse(key: v.verse == widget.start.verse && _chapter == widget.start.chapter ? _verse : null, number: v.verse, marks: v.marks, notes: v.notes, words: words, beside: beside, text: text?[v.verse], pages: pages[v.verse] ?? const [], onVerse: () => _menu(v.verse, text?[v.verse]), onNote: (n) => _write(note: n), onPage: (p) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PageEditor(ark: ark, page: p)))),
                          ]),
                        ),
                      ))]),
                    );
                  }),
          ),
        ]),
      ),
    );
  }
}

class _ChapterTab extends StatelessWidget {
  const _ChapterTab({super.key, required this.number, required this.on, required this.used, required this.onTap});
  final int number;
  final bool on, used;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Semantics(
      button: true,
      selected: on,
      label: 'Chapter $number${used ? '' : ', nothing yet'}',
      excludeSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Material(
          color: on ? look.chosen : used ? look.some : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              alignment: Alignment.center,
              child: Text('$number', style: TextStyle(fontSize: 15, fontWeight: used || on ? FontWeight.w600 : FontWeight.w400, color: on ? Colors.white : used ? look.ink : look.quiet)),
            ),
          ),
        ),
      ),
    );
  }
}

class _Verse extends StatelessWidget {
  const _Verse({super.key, required this.number, required this.marks, required this.notes, required this.words, required this.beside, required this.text, required this.pages, required this.onVerse, required this.onNote, required this.onPage});
  final String? text;
  final List<Leaf> pages;
  final VoidCallback onVerse;
  final ValueChanged<Note> onNote;
  final ValueChanged<Leaf> onPage;
  final int number, words;
  final List<Mark> marks;
  final List<Note> notes;
  final bool beside;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final words_ = text;
    final reading = words_ == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 5, bottom: 6),
            child: Text(words_, style: TextStyle(fontFamily: serif, fontSize: 18, height: 1.5, fontStyle: number == 0 ? FontStyle.italic : null, color: look.ink)),
          );
    final bars = marks.isEmpty
        ? (reading ?? const SizedBox(height: 40))
        : reading != null
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            reading,
            // Which colours the verse has. Not on the words themselves until
            // Ark's word count is proven to match JW Library's.
            Semantics(
              label: holds(0, marks.length),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (final m in marks) Container(width: 26, height: 6, margin: const EdgeInsets.only(right: 4, bottom: 8), decoration: BoxDecoration(color: look.mark(m.colour), borderRadius: BorderRadius.circular(2))),
              ]),
            ),
          ])
        : Semantics(
            label: holds(0, marks.length),
            child: SizedBox(height: 40, width: double.infinity, child: CustomPaint(painter: _Bars(marks, words, look))),
          );
    final written = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final n in notes)
        InkWell(
          onTap: () => onNote(n),
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: text == null ? const EdgeInsets.only(top: 6, bottom: 6) : const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: text == null ? null : BoxDecoration(color: look.soft, border: Border(left: BorderSide(width: 4, color: look.mark(n.colour)))),
            child: NoteText(note: n),
          ),
        ),
      for (final p in pages)
        TextButton.icon(onPressed: () => onPage(p), icon: const Icon(Icons.description_outlined, size: 18), label: Text(p.title.isEmpty ? 'A page' : p.title)),
    ]);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        width: 52,
        height: 40,
        child: number == 0
            ? null
            : Semantics(
                button: true,
                child: InkWell(
                  onTap: onVerse,
                  child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: const Alignment(1, -.3), // level with the bar
                child: Text('$number', semanticsLabel: 'Verse $number', style: TextStyle(fontFamily: serif, fontSize: text == null ? 26 : 20, height: 1, fontWeight: notes.isEmpty ? FontWeight.w400 : FontWeight.w700, color: look.accent)),
              ))),
      ),
      const SizedBox(width: 16),
      if (beside) ...[
        Expanded(flex: 4, child: bars),
        const SizedBox(width: 28),
        Expanded(flex: 5, child: written),
      ] else
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [if (marks.isNotEmpty || notes.isEmpty || text != null) bars, written]),
        ),
    ]);
  }
}

class _Bars extends CustomPainter {
  _Bars(this.marks, this.words, this.look);
  final List<Mark> marks;
  final int words;
  final Look look;

  @override
  void paint(Canvas canvas, Size size) {
    const h = 12.0, r = Radius.circular(2);
    final top = (size.height - h) / 2, unit = size.width / words;
    canvas.drawRRect(RRect.fromLTRBR(0, top, size.width, top + h, r), Paint()..color = look.soft);
    for (final m in marks) {
      canvas.drawRRect(RRect.fromLTRBR(m.start * unit, top, (m.end + 1) * unit, top + h, r), Paint()..color = look.mark(m.colour));
    }
  }

  @override
  bool shouldRepaint(_Bars old) => old.marks != marks || old.words != words || old.look != look;
}

/// A note as it reads everywhere: title, words, tags.
class NoteText extends StatelessWidget {
  const NoteText({super.key, required this.note, this.lines});
  final Note note;
  final int? lines;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (note.title.isNotEmpty) Text(note.title, style: TextStyle(fontFamily: serif, fontSize: 19, height: 1.25, fontWeight: FontWeight.w700, color: look.ink)),
      if (note.text.isNotEmpty)
        Text(note.text, maxLines: lines, overflow: lines == null ? null : TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 17, height: 1.4, color: look.ink)),
      const SizedBox(height: 4),
      Text([...note.tags, 'from ${note.device}'].join(', '), style: TextStyle(fontSize: 12, color: look.quiet)),
    ]);
  }
}
