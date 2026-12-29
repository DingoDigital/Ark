import 'dart:math';

import 'package:flutter/material.dart';

import 'look.dart';
import 'study.dart';

/// Every Bible book on one screen. The more it holds, the deeper its blue; the
/// strip under it is made of the colours highlighted there.
class BookMap extends StatelessWidget {
  const BookMap({super.key, required this.study, required this.onOpen, this.selected});
  final Study study;
  final int? selected;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) => ListView(
        padding: EdgeInsets.fromLTRB(12, 14, 12, 16 + MediaQuery.paddingOf(context).bottom),
        children: [
          _part(context, 'Hebrew-Aramaic Scriptures', books.take(hebrewBooks)),
          const SizedBox(height: 18),
          _part(context, 'Christian Greek Scriptures', books.skip(hebrewBooks)),
          const SizedBox(height: 16),
          Text('These notes are made up, to try the look.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Look.of(context).quiet)),
        ],
      );

  Widget _part(BuildContext context, String title, Iterable<Book> part) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(header: true, child: Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Look.of(context).quiet))),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, box) => GridView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: max(6, box.maxWidth ~/ 80),
            mainAxisExtent: MediaQuery.textScalerOf(context).scale(14) + 31,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
          ),
          children: [for (final b in part) _Tile(study: study, book: b, selected: b.number == selected, onTap: () => onOpen(b.number))],
        )),
      ]);
}

class _Tile extends StatelessWidget {
  const _Tile({required this.study, required this.book, required this.selected, required this.onTap});
  final Study study;
  final Book book;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final notes = study.notesIn(book.number), marks = study.marksIn(book.number), all = notes + marks;
    final ground = selected ? look.chosen : all >= 12 ? look.much : all >= 6 ? look.some : look.soft;
    return Semantics(
      button: true,
      selected: selected,
      label: '${book.name}, ${holds(notes, marks)}',
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: book.name,
        excludeFromSemantics: true,
        child: Material(
          color: ground,
          borderRadius: BorderRadius.circular(4),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(book.short, style: TextStyle(fontSize: 14, fontWeight: all >= 6 || selected ? FontWeight.w600 : FontWeight.w400, color: selected ? Colors.white : look.ink)),
                  ),
                ),
              ),
              SizedBox(
                height: 5,
                child: marks == 0
                    ? null
                    : FractionallySizedBox(
                        widthFactor: (.2 + marks * .035).clamp(0, 1),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          for (final c in study.coloursIn(book.number).entries) Expanded(flex: c.value, child: ColoredBox(color: look.mark(c.key))),
                        ]),
                      ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// "3 notes, 1 highlight".
String holds(int notes, int marks) {
  if (notes + marks == 0) return 'nothing yet';
  return [
    if (notes > 0) '$notes ${notes == 1 ? 'note' : 'notes'}',
    if (marks > 0) '$marks ${marks == 1 ? 'highlight' : 'highlights'}',
  ].join(', ');
}
