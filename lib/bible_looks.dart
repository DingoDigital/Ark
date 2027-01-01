import 'package:flutter/material.dart';

import 'ark.dart';
import 'bookmarks.dart';
import 'follow.dart';
import 'go.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart';
import 'study.dart';

/// How the way into the Bible looks: straight to the text with the books beside
/// it; or a page of books, one of chapters, and then the text; or the same with
/// nothing else on the screen.
enum BibleLook {
  straight('Straight to the text', 'Beside the books on a wide screen', Icons.vertical_split_outlined),
  pages('Page by page', 'The books, then all chapters, then the text', Icons.grid_view_rounded),
  full('Full screen', 'Page by page, with nothing else around it', Icons.fullscreen_rounded);

  const BibleLook(this.title, this.under, this.icon);
  final String title, under;
  final IconData icon;
  static BibleLook of(Ark ark) => values[ark.choice('bible look', 0).clamp(0, 2)];
}

/// What was highlighted there: the more, the longer.
class ColourStrip extends StatelessWidget {
  const ColourStrip(this.colours, {super.key, this.edge});
  final Map<int, int> colours;

  /// Around it, where it lies on a colour of its own.
  final Color? edge;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), all = colours.values.fold(0, (a, b) => a + b);
    if (all == 0) return const SizedBox.shrink();
    return FractionallySizedBox(
      widthFactor: (.3 + all * .07).clamp(0, 1),
      child: DecoratedBox(
        decoration: BoxDecoration(color: edge, borderRadius: BorderRadius.circular(4)),
        child: Padding(
          padding: EdgeInsets.all(edge == null ? 0 : 1),
          child: Row(spacing: 1.5, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final c in colours.entries) Expanded(flex: c.value, child: DecoratedBox(decoration: BoxDecoration(color: look.dot(c.key), borderRadius: BorderRadius.circular(2)))),
          ]),
        ),
      ),
    );
  }
}

/// All chapters of a book.
class ChaptersPage extends StatelessWidget {
  const ChaptersPage({super.key, required this.ark, required this.book});
  final Ark ark;
  final int book;

  void _open(BuildContext context, int c) => Go.of(context).verse(book, c);

  @override
  Widget build(BuildContext context) => Follow(
        to: ark,
        builder: (context, _) {
          final look = Look.of(context), b = books[book - 1], name = ark.bible?.name(book) ?? b.name, study = ark.study, show = ark.choice('chapter colours', true);
          final last = ark.reading.where((r) => r.at.isBible && r.at.book == book && r.at.chapter != null).firstOrNull?.at.chapter;
          final marks = study.bookmarks.where((m) => m.at.isBible && m.at.book == book && m.at.chapter != null).toList();
          return Scaffold(
            appBar: AppBar(title: Big(name), actions: const [SizedBox(width: 10)]),
            body: LayoutBuilder(builder: (context, box) {
              final big = MediaQuery.textScalerOf(context).scale(19), side = ((box.maxWidth - 1060) / 2).clamp(14.0, double.infinity);
              return CustomScrollView(slivers: [
                if (last != null && b.chapters > 1)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 4, side, 12),
                    sliver: SliverToBoxAdapter(child: Align(alignment: Alignment.centerLeft, child: Pill('Go on in chapter $last', icon: Icons.play_arrow_rounded, onTap: () => _open(context, last)))),
                  ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 2, side, 16),
                  sliver: SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: box.maxWidth < 600 ? 74 : 88, mainAxisExtent: big + 40, mainAxisSpacing: 8, crossAxisSpacing: 8),
                    itemCount: b.chapters,
                    itemBuilder: (context, i) => _tile(context, look, study, i + 1, show, i + 1 == last),
                  ),
                ),
                if (marks.isNotEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 6, side, 0),
                    sliver: SliverToBoxAdapter(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const Heading('Bookmarks', flush: true),
                        Panel(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(children: [for (final m in marks) BookmarkLine(ark: ark, mark: m)])),
                      ]),
                    ),
                  ),
                SliverToBoxAdapter(child: SizedBox(height: 20 + MediaQuery.paddingOf(context).bottom)),
              ]);
            }),
          );
        },
      );

  Widget _tile(BuildContext context, Look look, Study study, int c, bool show, bool last) {
    final colours = study.chapterColours(book, c), notes = study.chapterNotes(book, c), marks = colours.values.fold(0, (a, b) => a + b), all = marks + notes;
    return Semantics(
      button: true,
      label: 'Chapter $c, ${holds(notes, marks)}',
      excludeSemantics: true,
      onTap: () => _open(context, c),
      child: Material(
        color: all >= 6 ? look.much : all > 0 ? look.some : look.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: last ? BorderSide(color: look.accent, width: 2) : BorderSide.none),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context, c),
          child: Stack(children: [
            Positioned.fill(bottom: show && marks > 0 ? 6 : 0, child: Center(child: Text('$c', style: TextStyle(fontSize: 19, fontWeight: all > 0 || last ? FontWeight.w800 : FontWeight.w600, color: look.ink)))),
            if (notes > 0) Positioned(top: 7, right: 8, child: Icon(Icons.sticky_note_2_rounded, size: 11, color: look.accent)),
            if (show && marks > 0) Positioned(left: 11, right: 11, bottom: 8, height: 5, child: Center(child: ColourStrip(colours))),
          ]),
        ),
      ),
    );
  }
}

/// How the Bible is shown, where it's seen at once.
Future<void> bibleLooks(BuildContext context, Ark ark) => lift<void>(
      context: context,
      builder: (context) => Follow(
        to: ark,
        builder: (context, _) {
          final look = Look.of(context), now = BibleLook.of(ark);
          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 14),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final l in BibleLook.values)
                  Semantics(
                    selected: l == now,
                    child: Line(icon: l.icon, title: l.title, under: l.under, end: AnimatedOpacity(opacity: l == now ? 1 : 0, duration: takes(context, 180), child: Icon(Icons.check_circle_rounded, color: look.accent)), onTap: () => ark.choose('bible look', l.index)),
                  ),
                const SizedBox(height: 6),
                ...bibleSwitches(ark, look),
              ]),
            ),
          );
        },
      ),
    );

List<Widget> bibleSwitches(Ark ark, Look look) => [
      for (final (title, under, name, usual) in const [
        ('Books by their full names', 'Genesis, not Ge', 'book names', false),
        ('Colours on the books', 'What you highlighted in each', 'book colours', true),
        ('Colours on the chapters', 'The same for every chapter', 'chapter colours', true),
      ])
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18),
          title: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
          subtitle: Text(under, style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)),
          value: ark.choice(name, usual),
          onChanged: (v) => ark.choose(name, v),
        ),
    ];
