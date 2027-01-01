import 'dart:math';

import 'package:flutter/material.dart';

import 'look.dart';
import 'parts.dart' show holds;
import 'reader/bible.dart';
import 'study.dart';

/// Every Bible book on one screen. The more it holds, the deeper its purple; the
/// strip under it is made of the colours highlighted there.
class BookMap extends StatelessWidget {
  const BookMap({super.key, required this.study, required this.onOpen, this.bible, this.selected, this.above = const [], this.below = const [], this.full = false, this.colours = true});

  /// Whole names, and whether the strip of colours is there.
  final bool full, colours;

  /// The books go by its names, where it isn't the English one.
  final Bible? bible;
  final List<Widget> above, below;
  final Study study;
  final int? selected;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) => ListView(
        padding: EdgeInsets.fromLTRB(12, 14, 12, 16 + MediaQuery.paddingOf(context).bottom),
        children: [
          ...above,
          _part(context, 'Hebrew-Aramaic Scriptures', books.take(hebrewBooks)),
          const SizedBox(height: 18),
          _part(context, 'Christian Greek Scriptures', books.skip(hebrewBooks)),
          ...below,
        ],
      );

  /// "1 Reyes" as "1Re".
  static String _short(String name) {
    final m = RegExp(r'^(\d)\S*\s*(.*)$').firstMatch(name), rest = (m?[2] ?? name).trim();
    return '${m?[1] ?? ''}${String.fromCharCodes(rest.runes.take(m == null ? 4 : 3))}';
  }

  Widget _part(BuildContext context, String title, Iterable<Book> part) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(header: true, child: Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Look.of(context).quiet))),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, box) => GridView(
          addRepaintBoundaries: false,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: full ? max(2, box.maxWidth ~/ 168) : max(5, box.maxWidth ~/ 72),
            mainAxisExtent: MediaQuery.textScalerOf(context).scale(14) + (full ? 35 : 31),
            mainAxisSpacing: 5,
            crossAxisSpacing: 5,
          ),
          children: [for (final b in part) _Tile(full: full, colours: colours, study: study, book: b, name: bible?.name(b.number) ?? b.name, short: bible == null || bible!.english84 ? b.short : _short(bible!.name(b.number)), selected: b.number == selected, onTap: () => onOpen(b.number))],
        )),
      ]);
}

class _Tile extends StatelessWidget {
  const _Tile({required this.full, required this.colours, required this.study, required this.book, required this.name, required this.short, required this.selected, required this.onTap});
  final String name, short;
  final bool full, colours;
  final Study study;
  final Book book;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final notes = study.notesIn(book.number), marks = study.marksIn(book.number), all = notes + marks;
    final ground = selected ? look.fill : all >= 12 ? look.much : all >= 6 ? look.some : look.card;
    return Semantics(
      button: true,
      selected: selected,
      label: '$name, ${holds(notes, marks)}',
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: name,
        excludeFromSemantics: true,
        child: Material(
          color: ground,
          borderRadius: BorderRadius.circular(13),
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: onTap,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: () {
                  final text = Text(full ? name : short, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: full ? 15 : 14, fontWeight: all >= 6 || selected ? FontWeight.w800 : full ? FontWeight.w600 : FontWeight.w500, color: selected ? Colors.white : look.ink));
                  return full ? Align(alignment: AlignmentDirectional.centerStart, child: Padding(padding: const EdgeInsets.fromLTRB(12, 4, 8, 0), child: text)) : Center(child: FittedBox(fit: BoxFit.scaleDown, child: text));
                }(),
              ),
              Container(
                height: 9,
                padding: EdgeInsets.fromLTRB(full ? 12 : 8, 0, 8, 5),
                child: marks == 0 || !colours
                    ? null
                    : FractionallySizedBox(
                        widthFactor: (.2 + marks * .035).clamp(0, 1),
                        child: Row(spacing: 1.5, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          for (final c in study.coloursIn(book.number).entries) Expanded(flex: c.value, child: DecoratedBox(decoration: BoxDecoration(color: look.dot(c.key), borderRadius: BorderRadius.circular(2)))),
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
