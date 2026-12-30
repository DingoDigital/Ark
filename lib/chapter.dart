import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'go.dart';
import 'jw/place.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart';
import 'passages.dart';
import 'reader/article.dart';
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

/// One chapter of the Bible with its highlights and notes.
class ChapterPage extends StatefulWidget {
  const ChapterPage({super.key, required this.ark, required this.start});
  final Ark ark;
  final Spot start;
  @override
  State<ChapterPage> createState() => _ChapterPageState();
}

class _ChapterPageState extends State<ChapterPage> {
  late int _chapter = widget.start.chapter;
  final _tab = GlobalKey();
  Timer? _reading;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _show(jump: true));
    _note();
  }

  @override
  void dispose() {
    _reading?.cancel();
    super.dispose();
  }

  void _show({bool jump = false}) {
    final c = _tab.currentContext;
    if (c != null) Scrollable.ensureVisible(c, alignment: .5, duration: jump ? Duration.zero : const Duration(milliseconds: 200));
  }

  int get _book => widget.start.book;
  String get _name => '${books[_book - 1].name} $_chapter';

  /// Counts as read after a moment, not when leafing past.
  void _note() {
    _reading?.cancel();
    _reading = Timer(const Duration(seconds: 3), () => widget.ark.reads(Place.verse(_book, _chapter), _name));
  }

  int _way = 1;

  void _to(int c) {
    setState(() {
      _way = c < _chapter ? -1 : 1;
      _chapter = c;
    });
    _note();
    WidgetsBinding.instance.addPostFrameCallback((_) => _show());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: widget.ark, builder: (context, _) => _page(context));

  Widget _page(BuildContext context) {
    final look = Look.of(context), book = books[_book - 1], ark = widget.ark, study = ark.study;
    final used = study.chaptersIn(book.number), text = ark.bible?.chapter(_book, _chapter), pages = study.mentions(_book, _chapter);
    final held = {for (final v in study.chapter(book.number, _chapter)) v.verse: v};
    final verses = ({0, ...held.keys, ...?text?.keys, ...pages.keys}.toList()..sort());
    // Without the text, highlights are drawn to one scale in a chapter.
    final words = held.values.expand((v) => v.marks).fold(32, (n, m) => max(n, m.end + 1)), at = Place.verse(_book, _chapter);
    final empty = text == null && held.isEmpty && pages.isEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(_name), actions: [
        IconButton(tooltip: 'Chapter before', icon: const Icon(Icons.chevron_left_rounded), onPressed: _chapter > 1 ? () => _to(_chapter - 1) : null),
        IconButton(tooltip: 'Next chapter', icon: const Icon(Icons.chevron_right_rounded), onPressed: _chapter < book.chapters ? () => _to(_chapter + 1) : null),
        const SizedBox(width: 10),
      ]),
      body: SafeArea(
        top: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (book.chapters > 1)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
              child: Row(children: [
                for (var c = 1; c <= book.chapters; c++) _ChapterTab(key: c == _chapter ? _tab : null, number: c, on: c == _chapter, used: used.contains(c), onTap: () => _to(c)),
              ]),
            ),
          Expanded(
            // The next chapter comes in from the side it's on.
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: still(context) ? 0 : 230),
              reverseDuration: Duration(milliseconds: still(context) ? 0 : 90),
              switchInCurve: Curves.easeOutCubic,
              layoutBuilder: (now, before) => Stack(fit: StackFit.expand, children: [...before, ?now]),
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(position: a.drive(Tween(begin: Offset(child.key == ValueKey(_chapter) ? .05 * _way : 0, 0), end: Offset.zero)), child: child),
              ),
              child: Passages(
              key: ValueKey(_chapter),
              ark: ark,
              target: _chapter == widget.start.chapter ? widget.start.verse : null,
              onPage: (p) => Go.of(context).page(p),
              top: [
                if (text == null) Padding(padding: const EdgeInsets.fromLTRB(12, 4, 0, 12), child: BibleOffer(ark: ark)),
                if (empty) Padding(padding: const EdgeInsets.all(24), child: Text('Nothing in this chapter yet.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: look.quiet))),
              ],
              all: [
                for (final v in verses)
                  Passage(
                    id: v,
                    number: v == 0 ? null : '$v',
                    name: v == 0 ? _name : 'Verse $v',
                    addLabel: v == 0 ? 'Note on this chapter' : null,
                    block: text?[v] == null ? null : Block(BlockKind.text, pid: v, runs: [Run(text![v]!)]),
                    marks: held[v]?.marks ?? const [],
                    notes: held[v]?.notes ?? const [],
                    pages: pages[v] ?? const [],
                    bars: words,
                    put: Put(at, block: v == 0 ? null : [2, v]),
                    onCopy: v == 0 || text?[v] == null
                        ? null
                        : () {
                            Clipboard.setData(ClipboardData(text: '${text![v]!.replaceAll('\n', ' ')} ($_name:$v)'));
                            say(context, 'Copied.');
                          },
                    onOpen: v == 0 ? null : () => ark.native.verse(_book, _chapter, v),
                  ),
              ],
            )),
          ),
        ]),
      ),
    );
  }
}

/// Offers the Bible's text, once.
class BibleOffer extends StatelessWidget {
  const BibleOffer({super.key, required this.ark});
  final Ark ark;
  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Line(
          icon: Icons.menu_book_rounded,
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
          color: on ? look.fill : used ? look.some : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minWidth: 42, minHeight: 40),
              alignment: Alignment.center,
              child: Text('$number', style: TextStyle(fontSize: 15, fontWeight: used || on ? FontWeight.w800 : FontWeight.w500, color: on ? Colors.white : used ? look.ink : look.quiet)),
            ),
          ),
        ),
      ),
    );
  }
}
