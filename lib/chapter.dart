import 'dart:math';

import 'package:flutter/material.dart';

import 'book_map.dart' show holds;
import 'look.dart';
import 'study.dart';

@immutable
class Place {
  const Place(this.book, this.chapter, {this.verse});
  final int book, chapter;

  /// Scrolled to when the chapter opens.
  final int? verse;

  @override
  bool operator ==(Object other) => other is Place && other.book == book && other.chapter == chapter && other.verse == verse;
  @override
  int get hashCode => Object.hash(book, chapter, verse);
}

/// One chapter: verse numbers, their highlights as bars, and the notes beside
/// them (under them on a phone).
class ChapterPage extends StatefulWidget {
  const ChapterPage({super.key, required this.study, required this.start});
  final Study study;
  final Place start;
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

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), book = books[widget.start.book - 1];
    final used = widget.study.chaptersIn(book.number);
    final verses = widget.study.chapter(book.number, _chapter);
    // Highlights are drawn to one scale in a chapter, by word position.
    final words = verses.expand((v) => v.marks).fold(32, (n, m) => max(n, m.end + 1));
    return Scaffold(
      appBar: AppBar(title: Text('${book.name} $_chapter')),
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
                ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Text('Nothing in this chapter yet.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: look.quiet))))
                : LayoutBuilder(builder: (context, box) {
                    final beside = box.maxWidth >= 620;
                    return SingleChildScrollView(
                      key: ValueKey(_chapter),
                      padding: EdgeInsets.fromLTRB(8, 16, beside ? 32 : 18, 32),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 860),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            for (final v in verses)
                              _Verse(key: v.verse == widget.start.verse && _chapter == widget.start.chapter ? _verse : null, number: v.verse, marks: v.marks, notes: v.notes, words: words, beside: beside),
                          ]),
                        ),
                      ),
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
  const _Verse({super.key, required this.number, required this.marks, required this.notes, required this.words, required this.beside});
  final int number, words;
  final List<Mark> marks;
  final List<Note> notes;
  final bool beside;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final bars = marks.isEmpty
        ? const SizedBox(height: 40)
        : Semantics(
            label: holds(0, marks.length),
            child: SizedBox(height: 40, width: double.infinity, child: CustomPaint(painter: _Bars(marks, words, look))),
          );
    final written = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final n in notes)
        Padding(padding: const EdgeInsets.only(top: 6, bottom: 14), child: NoteText(note: n)),
    ]);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        width: 52,
        height: 40,
        child: number == 0
            ? null
            : FittedBox(
                fit: BoxFit.scaleDown,
                alignment: const Alignment(1, -.3), // level with the bar
                child: Text('$number', semanticsLabel: 'Verse $number', style: TextStyle(fontFamily: serif, fontSize: 26, height: 1, fontWeight: notes.isEmpty ? FontWeight.w400 : FontWeight.w700, color: look.accent)),
              ),
      ),
      const SizedBox(width: 16),
      if (beside) ...[
        Expanded(flex: 4, child: bars),
        const SizedBox(width: 28),
        Expanded(flex: 5, child: written),
      ] else
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [if (marks.isNotEmpty || notes.isEmpty) bars, written]),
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
