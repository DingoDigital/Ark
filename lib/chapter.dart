import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'bible_looks.dart' show ColourStrip;
import 'awake.dart';
import 'bookmarks.dart';
import 'daily_page.dart';
import 'follow.dart';
import 'jw/place.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart';
import 'passages.dart';
import 'reader/article.dart';
import 'reader/bible.dart';
import 'study.dart';
import 'twin.dart';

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
  const ChapterPage({super.key, required this.ark, required this.start, this.onLeaf, this.onBack});
  final Ark ark;
  final Spot start;

  /// Another chapter was gone to.
  final VoidCallback? onLeaf;

  /// It isn't a page of its own, but there's something to go back to.
  final VoidCallback? onBack;
  @override
  State<ChapterPage> createState() => _ChapterPageState();
}

class _ChapterPageState extends State<ChapterPage> with KeepsAwake {
  @override
  Awake get awake => widget.ark.awake;
  late int _chapter = widget.start.chapter;
  final _tab = GlobalKey(), _fold = ValueNotifier(0.0);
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
  String get _name => '${widget.ark.bible?.name(_book) ?? books[_book - 1].name} $_chapter';

  /// Counts as read after a moment, not when leafing past.
  void _note() {
    _reading?.cancel();
    _reading = Timer(const Duration(seconds: 3), () => widget.ark.reads(Place.verse(_book, _chapter), _name));
  }

  int _way = 1;

  void _to(int c) {
    widget.onLeaf?.call();
    setState(() {
      _way = c < _chapter ? -1 : 1;
      _chapter = c;
    });
    _note();
    WidgetsBinding.instance.addPostFrameCallback((_) => _show());
  }

  @override
  Widget build(BuildContext context) => Follow(to: widget.ark, builder: (context, _) => _page(context));

  /// A verse is the same thing each time it's drawn, so nothing about it is
  /// worked out again.
  final _blocks = <(int, String), Block>{};
  Block _block(int v, String text) {
    if (_blocks.length > 400) _blocks.clear();
    return _blocks[(v, text)] ??= Block(BlockKind.text, pid: v, runs: [Run(text)]);
  }

  /// Up to 150 of them, which only change when one gets its first note.
  (int, String, Widget)? _row;
  Widget _strip(Set<int> used, Widget Function() make) {
    final study = widget.ark.study, now = [for (final c in used.toList()..sort()) '$c ${widget.ark.choice('chapter colours', true) ? study.chapterColours(_book, c) : ''}'].join(' ');
    if (_row case (final c, final had, final it) when c == _chapter && had == now) return it;
    final it = make();
    _row = (_chapter, now, it);
    return it;
  }

  Widget _page(BuildContext context) {
    final look = Look.of(context), book = books[_book - 1], ark = widget.ark, study = ark.study;
    final show = ark.choice('chapter colours', true);
    final bible = ark.bible, used = study.chaptersIn(book.number), had = bible?.chapter(_book, _chapter), text = had == null || had.isEmpty ? null : had, pages = ark.mentions(_book, _chapter);
    final held = {for (final v in study.chapter(book.number, _chapter)) v.verse: v};
    final verses = ({0, ...held.keys, ...?text?.keys, ...pages.keys}.toList()..sort());
    // Without the text, highlights are drawn to one scale in a chapter.
    final words = held.values.expand((v) => v.marks).fold(32, (n, m) => max(n, m.end + 1)), at = Place.verse(_book, _chapter);
    final empty = text == null && held.isEmpty && pages.isEmpty;
    return Headed(
      fold: _fold,
      bar: AppBar(leading: widget.onBack == null ? null : BackButton(onPressed: widget.onBack), title: Whole(Text(_name)), actions: [Tops([
        const BesideButton(Half.writes),
        NotesButton(ark: ark),
        BibleButton(ark: ark),
        BookmarkButton(ark: ark, here: Put(at), verses: text == null ? 0 : text.keys.fold(0, max)),
        // On a phone the row of chapters under this does the same.
        if (MediaQuery.sizeOf(context).width >= 480) ...[
        IconButton(tooltip: 'Chapter before', icon: const Icon(Icons.chevron_left_rounded), onPressed: _chapter > 1 ? () => _to(_chapter - 1) : null),
        IconButton(tooltip: 'Next chapter', icon: const Icon(Icons.chevron_right_rounded), onPressed: _chapter < book.chapters ? () => _to(_chapter + 1) : null),
        ],
        const SizedBox(width: 10),
      ])]),
      under: book.chapters < 2 ? null : _strip(used, () => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
              child: Row(children: [
                for (var c = 1; c <= book.chapters; c++) _ChapterTab(key: c == _chapter ? _tab : null, number: c, on: c == _chapter, used: used.contains(c), colours: show ? study.chapterColours(_book, c) : const {}, onTap: () => _to(c)),
              ]),
            )),
      // The next chapter comes in from the side it's on.
      body: AnimatedSwitcher(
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
              fold: _fold,
              canMark: bible?.marks ?? false,
              way: bible?.fromRight ?? false ? TextDirection.rtl : null,
              target: _chapter == widget.start.chapter ? widget.start.verse : null,
              top: [
                if (bible == null) Padding(padding: const EdgeInsets.fromLTRB(12, 4, 0, 12), child: BibleOffer(ark: ark)) else if (text == null) Padding(padding: const EdgeInsets.all(24), child: Text('This Bible doesn\'t have this book yet.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: look.quiet))),
                if (empty && had == null) Padding(padding: const EdgeInsets.all(24), child: Text('Nothing in this chapter yet.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: look.quiet))),
              ],
              bottom: [DailyFoot(ark: ark, book: _book, chapter: _chapter)],
              all: [
                for (final v in verses)
                  Passage(
                    id: v,
                    number: v == 0 ? null : '$v',
                    name: v == 0 ? _name : 'Verse $v',
                    addLabel: v == 0 ? 'Note on this chapter' : null,
                    block: text?[v] == null ? null : _block(v, text![v]!),
                    marks: [for (final m in held[v]?.marks ?? const <Mark>[]) bible == null || (bible.marks && bible.same(m.symbol, m.language)) ? m : m.elsewhere],
                    notes: held[v]?.notes ?? const [],
                    elsewhere: pages[v] ?? const [],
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

/// The language it's read in, and the way to change it.
class BibleButton extends StatelessWidget {
  const BibleButton({super.key, required this.ark});
  final Ark ark;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, _) {
        final small = MediaQuery.sizeOf(context).width < 480 || MediaQuery.textScalerOf(context).scale(10) > 13;
        void open() => pickBible(context, ark);
        return small ? IconButton(tooltip: 'Language: ${ark.bibleName(ark.bibleCode)}', icon: const Icon(Icons.translate_rounded), onPressed: open) : TextButton.icon(onPressed: open, icon: const Icon(Icons.translate_rounded, size: 19), label: Text(ark.bibleName(ark.bibleCode)));
      });
}

/// Which Bible to read, or to show in the verse box.
Future<void> pickBible(BuildContext context, Ark ark, {bool box = false}) => pop<void>(context: context, builder: (_) => _Bibles(ark: ark, box: box));

class _Bibles extends StatefulWidget {
  const _Bibles({required this.ark, required this.box});
  final Ark ark;
  final bool box;
  @override
  State<_Bibles> createState() => _BiblesState();
}

class _BiblesState extends State<_Bibles> {
  final _words = TextEditingController();
  List<Tongue>? _all;
  String? _wrong, _going;

  @override
  void initState() {
    super.initState();
    Bible.tongues(widget.ark.folder!).then((l) => mounted ? setState(() => _all = l) : null, onError: (_) => mounted ? setState(() => _wrong = 'No connection to jw.org, so only what\'s on this device can be picked.') : null);
  }

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  Future<void> _pick(String code) async {
    // Several can be asked for; the last one is what's read in.
    setState(() {
      _going = code;
      _wrong = null;
    });
    final wrong = await widget.ark.readIn(code, box: widget.box);
    if (!mounted || _going != code) return;
    if (wrong == null) return Navigator.of(context).pop();
    setState(() {
      _going = null;
      _wrong = wrong;
    });
  }

  @override
  Widget build(BuildContext context) => Follow(
        to: widget.ark,
        builder: (context, _) {
          final look = Look.of(context), ark = widget.ark, now = widget.box ? ark.boxCode : ark.bibleCode, q = _words.text.trim().toLowerCase(), kept = ark.keptBibles;
          bool fits(String name) => q.isEmpty || name.toLowerCase().contains(q);
          final here = [for (final c in {...kept, Bible.english, Bible.old}) if (fits(ark.bibleName(c))) c], more = [for (final t in _all ?? const <Tongue>[]) if (!here.contains(t.code) && t.code != Bible.english && fits(t.name)) t];
          Widget row(String code, String name, String under) => Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Material(
                  color: code == now ? look.some : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: Line(
                    title: name,
                    under: ark.bibleWaits(code) ? 'Waits for its turn' : ark.bibleComes(code) ? 'Downloading… ${(ark.fetching! * 100).round()}%' : under,
                    end: code == now ? Icon(Icons.check_rounded, color: look.accent) : code.isEmpty || kept.contains(code) ? null : Icon(Icons.download_rounded, size: 20, color: look.quiet),
                    onTap: () => _pick(code),
                  ),
                ),
              );
          return Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460, maxHeight: 640),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 18, 14, 10),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(widget.box ? 'Bible in the verse box' : 'Read the Bible in', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: look.ink))),
                  const SizedBox(height: 12),
                  SearchPill(inset: true, hint: 'Find a language', controller: _words, onChanged: (_) => setState(() {})),
                  if (_wrong != null) Padding(padding: const EdgeInsets.fromLTRB(8, 10, 8, 0), child: Text(_wrong!, style: TextStyle(fontSize: 14, height: 1.4, color: look.ink))),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: here.length + more.length + 1,
                      itemBuilder: (context, i) {
                        if (i == 0) return widget.box && q.isEmpty ? row('', 'The same as I read in', '') : const SizedBox.shrink();
                        if (i <= here.length) return row(here[i - 1], ark.bibleName(here[i - 1]), kept.contains(here[i - 1]) ? 'On this device' : 'About 16 MB, from jw.org');
                        return row(more[i - 1 - here.length].code, more[i - 1 - here.length].name, '');
                      },
                    ),
                  ),
                  Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))),
                ]),
              ),
            ),
          );
        },
      );
}

class _ChapterTab extends StatelessWidget {
  const _ChapterTab({super.key, required this.number, required this.on, required this.used, this.colours = const {}, required this.onTap});
  final int number;
  final Map<int, int> colours;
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
              child: Stack(alignment: Alignment.center, children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(10, colours.isEmpty ? 10 : 6, 10, colours.isEmpty ? 10 : 14),
                  child: Text('$number', style: TextStyle(fontSize: 15, height: 1.2, fontWeight: used || on ? FontWeight.w800 : FontWeight.w500, color: on ? Colors.white : used ? look.ink : look.quiet)),
                ),
                if (colours.isNotEmpty) Positioned(left: 9, right: 9, bottom: 6, height: on ? 6 : 4, child: Center(child: ColourStrip(colours, edge: on ? Colors.white : null))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
