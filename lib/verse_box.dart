import 'dart:async';
import 'dart:math';
import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ark.dart';
import 'box_picking.dart';
import 'chapter.dart' show BibleOffer;
import 'chapter_text.dart';
import 'go.dart';
import 'jw/place.dart';
import 'look.dart';
import 'motion.dart';
import 'options.dart';
import 'parts.dart' show say;
import 'picking.dart';
import 'reader/article.dart';
import 'reader/quote.dart';
import 'reader/shelf.dart' show NotOffered, ShelfError;
import 'reading.dart';
import 'scripture.dart';
import 'study.dart';
import 'writing.dart' show openJot, putAt;

/// Where a box is. It opens in the middle, or a step from the one it was opened
/// in, and then goes exactly where the mouse or finger takes it.
class BoxPlace extends ChangeNotifier {
  BoxPlace();

  /// Where [other] is now, in its stead.
  BoxPlace.instead(BoxPlace other) : _at = other._at, _step = other._step;

  /// A step lower, so the name of the one below stays in sight and in reach.
  BoxPlace.on(BoxPlace below) : _step = below._shown;

  /// Its corner, as it was dragged; null until then.
  Offset? _at;

  /// The corner of the one below.
  Offset? _step;
  Offset _shown = Offset.zero;
  Offset get shown => _shown;

  void grab() => _at = _shown;
  void by(Offset d) {
    _at = (_at ?? _shown) + d;
    notifyListeners();
  }

  Offset _of(Size room, Size box) {
    const edge = BoxLayout.edge;
    final x = max(edge, room.width - box.width - edge), y = max(edge, room.height - box.height - edge);
    if (_at case final at?) return Offset(at.dx.clamp(edge, x), at.dy.clamp(edge, y));
    final from = _step;
    if (from == null) return Offset((room.width - box.width) / 2, (room.height - box.height) / 2);
    // No room to the side or below: then the other way.
    final dx = from.dx + 26 <= x ? from.dx + 26 : (from.dx - 26).clamp(edge, x), dy = from.dy + 50;
    return Offset(dx, dy <= y ? dy : (from.dy - 50 >= edge ? min(from.dy - 50, y) : (from.dy - y).abs() > 30 ? y : edge));
  }
}

class BoxLayout extends SingleChildLayoutDelegate {
  BoxLayout(this.place) : super(relayout: place);
  final BoxPlace place;
  static const edge = 8.0;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen().deflate(const EdgeInsets.all(edge));
  @override
  Offset getPositionForChild(Size size, Size childSize) => place._shown = place._of(size, childSize);

  @override
  bool shouldRelayout(BoxLayout oldDelegate) => oldDelegate.place != place;
}

/// Comes up when it's opened, and fades when it's [gone].
class BoxRise extends StatefulWidget {
  const BoxRise({super.key, required this.gone, required this.onGone, required this.child});
  final bool gone;
  final VoidCallback onGone;
  final Widget child;
  @override
  State<BoxRise> createState() => _BoxRiseState();
}

class _BoxRiseState extends State<BoxRise> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 200), reverseDuration: const Duration(milliseconds: 130));
  late final _eased = CurvedAnimation(parent: _a, curve: Curves.easeOutCubic);
  bool _begun = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_begun) return;
    _begun = true;
    still(context) ? _a.value = 1 : _a.forward();
  }

  @override
  void didUpdateWidget(BoxRise old) {
    super.didUpdateWidget(old);
    if (widget.gone && !old.gone) _a.animateBack(0, duration: Duration(milliseconds: still(context) ? 0 : 130)).whenComplete(() => mounted ? widget.onGone() : null);
  }

  @override
  void dispose() {
    _eased.dispose();
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(ignoring: widget.gone, child: FadeTransition(opacity: _eased, child: ScaleTransition(scale: Tween(begin: .94, end: 1.0).animate(_eased), child: widget.child)));
}

/// A cited verse in a small floating window. The whole chapter is in it from
/// the start: one greyed line shows above and below, and scrolling brings the
/// rest up. The cited verses keep a colour behind them. Nothing appears, moves
/// or changes size.
class VerseBox extends StatefulWidget {
  const VerseBox({super.key, required this.ark, required this.cite, required this.width, required this.most, required this.onOpen, required this.onClose, required this.place});
  final Ark ark;
  final Cite cite;
  final double width, most;
  final VoidCallback onOpen, onClose;
  final BoxPlace place;
  @override
  State<VerseBox> createState() => _VerseBoxState();
}

class _VerseBoxState extends State<VerseBox> with SingleTickerProviderStateMixin, Picking, BoxPicking {
  late final _light = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  ScrollController? _scroll;
  double _height = 0;
  List<Rect> _cited = [];
  Object? _for;

  @override
  void dispose() {
    _light.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Ark get pickArk => widget.ark;
  @override
  bool get pickMarks => widget.ark.boxBible?.marks ?? false;
  @override
  BoxPlace get boxPlace => widget.place;
  @override
  ScrollController? get boxScroll => _scroll;
  final _text = GlobalKey<ChapterTextState>();
  @override
  Worded? wordsOf(Passage p) => _text.currentState?.verse(p);
  @override
  List<Passage> pickAll = const [];
  final _blocks = <(int, String), Block>{};

  /// The verses, with what's on them: as on the Bible's own page.
  List<Passage> _verses(Map<int, String> text) {
    final c = widget.cite, ark = widget.ark, bible = ark.boxBible!, at = Place.verse(c.book, c.chapter), held = {for (final v in ark.study.chapter(c.book, c.chapter)) v.verse: v}, name = '${bible.name(c.book)} ${c.chapter}';
    return [
      for (final MapEntry(key: v, value: words) in text.entries)
        Passage(
          id: v,
          number: v == 0 ? null : '$v',
          name: v == 0 ? name : '$name:$v',
          block: _blocks[(v, words)] ??= Block(BlockKind.text, pid: v, runs: [Run(words)]),
          marks: [for (final m in held[v]?.marks ?? const <Mark>[]) bible.marks && bible.same(m.symbol, m.language) ? m : m.elsewhere],
          notes: held[v]?.notes ?? const [],
          put: Put(at, block: v == 0 ? null : [2, v]),
          onCopy: v == 0
              ? null
              : () {
                  Clipboard.setData(ClipboardData(text: '${words.replaceAll('\n', ' ')} ($name:$v)'));
                  say(context, 'Copied.');
                },
          onOpen: v == 0 ? null : () => ark.native.verse(c.book, c.chapter, v),
        ),
    ];
  }

  static const side = 18.0;
  TextDirection get _way => widget.ark.boxBible?.fromRight ?? false ? TextDirection.rtl : TextDirection.ltr;

  (int, int)? _half(MapEntry<int, String> v) => widget.cite.letters.isEmpty ? null : widget.cite.part(v.key, v.value);

  List<TextSpan> _spans(Map<int, String> text, Look look, double t) {
    final c = widget.cite, faint = Color.lerp(look.quiet.withValues(alpha: .5), look.ink.withValues(alpha: .8), t);
    // A verse with a note has a line under its number, in the note's colour.
    final noted = {for (final p in pickAll) if (p.id > 0 && p.notes.isNotEmpty) p.id: p.notes.first.colour};
    return [
      for (final (i, v) in text.entries.indexed) ...[
        if (v.key > 0) TextSpan(text: '${v.key}\u00a0', style: TextStyle(fontFamily: round, fontSize: widget.ark.letters * .68 * widget.ark.boxScale, fontWeight: FontWeight.w800, color: c.has(v.key) ? look.accent : Color.lerp(look.quiet.withValues(alpha: .5), look.accent, t), decoration: noted.containsKey(v.key) ? TextDecoration.underline : null, decorationColor: noted[v.key] == 0 ? look.accent : look.dot(noted[v.key] ?? 0), decorationThickness: 3)),
        switch ('${v.value}${i == text.length - 1 ? '' : v.value.contains('\n') || v.key == 0 ? '\n' : ' '}') {
          // Only its a or b: the rest is as faint as the other verses.
          final said when _half(v) != null => TextSpan(children: [for (final (a, b, on) in [(0, _half(v)!.$1, false), (_half(v)!.$1, _half(v)!.$2, true), (_half(v)!.$2, said.length, false)]) TextSpan(text: said.substring(a, b), style: TextStyle(color: on ? look.ink : faint))]),
          final said => TextSpan(text: said, style: TextStyle(color: c.has(v.key) ? look.ink : faint, fontStyle: v.key == 0 ? FontStyle.italic : null)),
        },
      ],
    ];
  }

  /// Measures the chapter once, and finds the lines around what's cited.
  void _measure(Map<int, String> text, TextStyle style, TextScaler scale, Look look) {
    final key = (widget.cite, widget.width, widget.most, style, scale, text);
    if (_for == key) return;
    _for = key;
    final spans = _spans(text, look, 0);
    final p = TextPainter(text: TextSpan(style: style, children: spans), textDirection: _way, textScaler: scale)..layout(maxWidth: widget.width - side * 2);
    var at = 0, from = -1, to = 0;
    _cited = [];
    final keys = text.keys.toList();
    var i = 0;
    for (final v in keys) {
      final number = at;
      if (v > 0) at += spans[i++].toPlainText().length;
      final words = at;
      at += spans[i++].toPlainText().length;
      if (widget.cite.has(v)) {
        final half = _half(MapEntry(v, text[v]!)), start = half == null || half.$1 == 0 ? number : words + half.$1;
        if (from < 0) from = start;
        to = half == null ? at - 1 : words + half.$2;
        // The verse's lines, for the colour behind it.
        for (final b in p.getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: to), boxHeightStyle: BoxHeightStyle.max)) {
          final r = b.toRect(), had = _cited.lastOrNull;
          had != null && (had.center.dy - r.center.dy).abs() < 3 ? _cited.last = had.expandToInclude(r) : _cited.add(r);
        }
      }
    }
    final lines = p.computeLineMetrics(), tops = <double>[0];
    for (final l in lines) {
      tops.add(tops.last + l.height);
    }
    int line(int offset) {
      final y = p.getOffsetForCaret(TextPosition(offset: offset), Rect.zero).dy + 4;
      final n = tops.lastIndexWhere((t) => t <= y);
      return n.clamp(0, lines.length - 1);
    }

    final a = max(0, line(max(0, from)) - 1), z = min(lines.length - 1, line(max(0, to - 1)) + 1);
    _height = min(tops[z + 1] - tops[a], widget.most);
    // A whole number of lines, so nothing is cut through the middle.
    if (_height == widget.most) {
      final n = tops.lastIndexWhere((t) => t <= tops[a] + widget.most);
      _height = max(tops[n] - tops[a], tops[1]);
    }
    p.dispose();
    _scroll?.dispose();
    _scroll = ScrollController(initialScrollOffset: min(tops[a], max(0, tops.last - _height)));
    _light.value = 0;
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), ark = widget.ark, c = widget.cite, bible = ark.boxBible, text = bible?.chapter(c.book, c.chapter);
    final style = TextStyle(fontFamily: ark.face, fontSize: ark.letters * .95 * ark.boxScale, height: 1.5, color: look.ink, letterSpacing: 0), scale = MediaQuery.textScalerOf(context);
    final empty = text != null && text.isEmpty;
    if (text != null && !empty) {
      pickAll = _verses(text);
      _measure(text, style, scale, look);
    }
    return boxed(BoxFrame(
      title: bible == null ? c.name : c.named(bible.name(c.book)),
      width: widget.width,
      place: widget.place,
      onClose: widget.onClose,
      buttons: [IconButton(tooltip: 'Write a note here', icon: const Icon(Icons.edit_outlined, size: 20), onPressed: () => openJot(context, ark, put: putAt(c))), IconButton(tooltip: 'Open in the Bible', icon: const Icon(Icons.menu_book_rounded, size: 20), onPressed: widget.onOpen)],
      children: [
          if (text == null)
            Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 12), child: BibleOffer(ark: ark))
          else if (empty)
            Padding(padding: const EdgeInsets.fromLTRB(side, 4, side, 18), child: Text('This Bible doesn\'t have this book yet.', style: TextStyle(fontSize: 15, color: look.quiet)))
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: SizedBox(
                height: _height,
                child: choosing((context) => NotificationListener<ScrollUpdateNotification>(
                  onNotification: (_) {
                    if (_light.value == 0) _light.forward();
                    return false;
                  },
                  child: SingleChildScrollView(
                    key: ObjectKey(_scroll),
                    controller: _scroll,
                    padding: const EdgeInsets.symmetric(horizontal: side),
                    physics: const ClampingScrollPhysics(),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _Behind(_cited, look.some),
                        child: ChapterText(
                          key: _text,
                          verses: pickAll,
                          starts: _starts(text),
                          span: () => TextSpan(style: style, children: _spans(text, look, Curves.easeOut.transform(_light.value))),
                          light: _light,
                          count: ark.counting.count,
                          way: _way,
                          scale: scale,
                          onMark: tapped,
                          onLine: line,
                          onMenu: menu,
                        ),
                      ),
                    ),
                  ),
                )),
              ),
            ),
      ],
    ));
  }

  /// Where each verse's own words begin, after its number.
  Map<int, int> _starts(Map<int, String> text) {
    final out = <int, int>{}, spans = _spans(text, Look.of(context), 0);
    var at = 0, i = 0;
    for (final v in text.keys) {
      if (v > 0) at += spans[i++].toPlainText().length;
      out[v] = at;
      at += spans[i++].toPlainText().length;
    }
    return out;
  }
}

class _Behind extends CustomPainter {
  _Behind(this.lines, this.colour);
  final List<Rect> lines;
  final Color colour;
  @override
  void paint(Canvas canvas, Size size) {
    // One shape, so nothing is drawn twice where two lines meet.
    var all = Path();
    for (final r in lines) {
      all = Path.combine(PathOperation.union, all, Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(r.left - 3, r.top - .5, r.right + 3, r.bottom + .5), const Radius.circular(5))));
    }
    canvas.drawPath(all, Paint()..color = colour);
  }

  @override
  bool shouldRepaint(_Behind old) => old.lines != lines || old.colour != colour;
}

/// Greys what's under it, by less once it's scrolled to: the colour of the
/// box over the words. It looks the same as see-through words, which a phone
/// is slow with: each paragraph was a layer of its own, on every frame.
class _Veil extends CustomPainter {
  _Veil(this.light, this.card) : super(repaint: light);
  final Animation<double> light;
  final Color card;
  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawRect(Rect.fromLTRB(-3, 0, size.width + 3, size.height), Paint()..color = card.withValues(alpha: .55 - .35 * Curves.easeOut.transform(light.value)));

  @override
  bool shouldRepaint(_Veil old) => old.card != card || old.light != light;
  @override
  bool hitTest(Offset position) => false;
}

/// The same colour behind some letters of the text in [child], line by line.
class _Marked extends SingleChildRenderObjectWidget {
  const _Marked({required this.on, required this.colour, required super.child});
  final (int, int)? on;
  final Color colour;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMarker(on, colour);
  @override
  void updateRenderObject(BuildContext context, _RenderMarker renderObject) => renderObject.set(on, colour);
}

class _RenderMarker extends RenderProxyBox {
  _RenderMarker(this._on, this._colour);
  (int, int)? _on;
  Color _colour;
  void set((int, int)? on, Color colour) {
    if (on == _on && colour == _colour) return;
    _on = on;
    _colour = colour;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    RenderParagraph? text;
    void look(RenderObject o) => o is RenderParagraph ? text ??= o : o.visitChildren(look);
    if (child case final c?) look(c);
    if ((_on, text) case ((final a, final z), final RenderParagraph p)) {
      final by = MatrixUtils.getAsTranslation(p.getTransformTo(this)) ?? Offset.zero, lines = <Rect>[];
      for (final b in p.getBoxesForSelection(TextSelection(baseOffset: a, extentOffset: z), boxHeightStyle: BoxHeightStyle.max)) {
        final r = b.toRect().shift(offset + by);
        lines.isNotEmpty && (lines.last.center.dy - r.center.dy).abs() < 3 ? lines.last = lines.last.expandToInclude(r) : lines.add(r);
      }
      _Behind(lines, _colour).paint(context.canvas, size);
    }
    super.paint(context, offset);
  }
}

/// The floating window itself: its name on top, where it's dragged by.
class BoxFrame extends StatelessWidget {
  const BoxFrame({super.key, required this.title, required this.width, required this.place, required this.onClose, this.buttons = const [], required this.children});
  final String title;
  final double width;
  final BoxPlace place;
  final VoidCallback onClose;
  final List<Widget> buttons, children;

  static const side = 18.0;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Material(
      color: look.card,
      elevation: 14,
      shadowColor: Colors.black.withValues(alpha: look.dark ? .7 : .35),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: look.much)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: width,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          MouseRegion(
            cursor: SystemMouseCursors.move,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onPanStart: (_) => place.grab(),
              onPanUpdate: (d) => place.by(d.delta),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(side, 4, 6, 0),
                child: Row(children: [
                  Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: look.accent))),
                  ...buttons,
                  IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded, size: 20), onPressed: onClose),
                ]),
              ),
            ),
          ),
          ...children,
        ]),
      ),
    );
  }
}

/// A place in another publication, in the same window. What the file brings
/// along shows at once; the rest is looked up, here or on jw.org.
class PubBox extends StatefulWidget {
  const PubBox({super.key, required this.ark, required this.cite, required this.width, required this.most, required this.onOpen, required this.onClose, required this.place});
  final Ark ark;
  final PubCite cite;
  final double width, most;
  final void Function(String publication, int document, int? paragraph) onOpen;
  final VoidCallback onClose;
  final BoxPlace place;
  @override
  State<PubBox> createState() => _PubBoxState();
}

class _PubBoxState extends State<PubBox> with SingleTickerProviderStateMixin, Picking, BoxPicking {
  late final _light = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  ScrollController? _scroll;
  final _cited = GlobalKey();
  Quote? _got;
  String? _wrong;

  @override
  Ark get pickArk => widget.ark;
  @override
  bool get pickMarks => !(_got?.loose ?? true);
  @override
  BoxPlace get boxPlace => widget.place;
  @override
  ScrollController? get boxScroll => _scroll;
  final _texts = Map<Block, GlobalKey<MarkedTextState>>.identity();
  Map<Block, Passage> _on = const {};
  (Object?, Object?)? _onFor;
  @override
  Iterable<Passage> get pickAll => _on.values;
  @override
  Worded? wordsOf(Passage p) => _texts[p.block]?.currentState;

  /// The paragraphs, with what's on them: as on the article's own page.
  void _passages(Quote q) {
    final ark = widget.ark, study = ark.study;
    if (_onFor case (final s, final had) when identical(s, study) && identical(had, q)) return;
    _onFor = (study, q);
    final at = q.loose ? null : _placeOf(q), notes = q.loose ? const <Note>[] : study.onDocument(q.document), marks = study.inDocuments[q.loose ? null : q.document] ?? const <Mark>[], jw = ark.inJw(widget.cite.publication);
    var hidden = 0;
    _on = Map.identity()
      ..addAll({
        for (final b in q.article.blocks)
          b: Passage(
            id: b.pid ?? --hidden,
            block: b,
            number: b.number,
            name: b.number == null ? 'This part' : 'Paragraph ${b.number}',
            put: at == null || b.pid == null ? null : Put(at, block: [1, b.pid!], title: q.title),
            marks: b.pid == null ? const [] : [for (final m in marks) if (m.verse == b.pid) m],
            notes: b.pid == null ? const [] : [for (final n in notes) if (n.paragraph == b.pid) n],
            onOpen: b.pid == null || !jw || at == null ? null : () => ark.native.document(q.document),
          ),
      });
  }

  Place _placeOf(Quote q) => widget.ark.study.article(widget.cite.publication, q.document, 0);

  /// It takes long enough to say why.
  bool _slow = false;
  Timer? _soon;

  @override
  void initState() {
    super.initState();
    _get();
  }

  @override
  void dispose() {
    _soon?.cancel();
    _light.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  /// The same place in the Watchtower Online Library, for the browser. It
  /// looks up one page or place, written short.
  static Uri online(PubCite c) {
    var name = c.name.replaceAll(RegExp(r'pp?\.\s*'), '');
    if (c.pageTo != null) name = name.replaceFirst(RegExp('${c.page}\\s*[-–,]\\s*${c.pageTo}'), '${c.page}');
    return Uri.https('wol.jw.org', '/en/wol/l/r1/lp-e', {'q': name});
  }

  Future<void> _get() async {
    setState(() => _wrong = null);
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 3), () => _got == null && _wrong == null ? setState(() => _slow = true) : null);
    try {
      final q = await widget.ark.shelf.find(widget.cite);
      if (mounted) setState(() => _got = q);
      unawaited(_ahead(q));
    } on ShelfError catch (e) {
      // What the reference brought along still says it.
      if (widget.cite.words.isNotEmpty) return;
      if (mounted) setState(() => _wrong = e is NotOffered ? 'jw.org has no file of ${publicationName(widget.cite.publication)} that Ark can read. Its website may have it.' : e.message);
    } catch (_) {
      if (mounted && widget.cite.words.isEmpty) setState(() => _wrong = 'That couldn\'t be opened.');
    }
  }

  /// What the paragraphs refer to is found before they're scrolled to, a few at
  /// a time between frames: in a long one that takes most of a frame.
  Future<void> _ahead(Quote q) async {
    final all = q.article.blocks, from = max(0, all.indexWhere((b) => q.blocks.any((x) => identical(x, b)))), w = Stopwatch()..start();
    for (var i = 0; i < min(all.length, 300); i++) {
      // Outwards from where the box is opened.
      for (final k in {from + i, from - i}) {
        if (k >= 0 && k < all.length) widget.ark.refs(all[k].text);
      }
      if (w.elapsedMilliseconds < 3) continue;
      await Future<void>.delayed(const Duration(milliseconds: 12));
      if (!mounted) return;
      w.reset();
    }
  }

  double? _height;

  /// A note at the paragraph the box is about, or on the article.
  Future<void> _jot(Quote q, PubCite c) async {
    final p = q.paragraph ?? c.first;
    await openJot(context, widget.ark, put: Put(_placeOf(q), block: p == null ? null : [1, p], title: q.title));
  }

  /// Which letters of each cited block are meant: all of them, or only those
  /// the reference brought along.
  Map<Block, (int, int)> _meant(List<Block> blocks) {
    String plain(String s) => s.replaceAll(RegExp('[\u00a0\u2009\u202f\\s]'), ' ');
    final said = [for (final l in widget.cite.words.split('\n')) if (l.trim().length > 3) plain(l.trim())], out = Map<Block, (int, int)>.identity();
    for (final b in blocks) {
      final text = plain(b.text);
      for (final s in said) {
        final at = text.indexOf(s);
        if (at >= 0) {
          final had = out[b];
          out[b] = had == null ? (at, at + s.length) : (min(had.$1, at), max(had.$2, at + s.length));
        } else if (text.trim().length > 3 && s.contains(text.trim())) {
          out[b] = (0, text.length);
        }
      }
    }
    if (out.isEmpty) out.addAll({for (final b in blocks) b: (0, b.text.length)});
    return out;
  }

  /// All of the article, opened at what's referred to. That keeps a colour
  /// behind it; the rest is greyed until it's scrolled to.
  Widget _whole(BuildContext context, Quote q, TextStyle style, Look look, Widget Function(BuildContext, Block) words) {
    final cited = Set<Block>.identity()..addAll(q.blocks), all = [for (final b in q.article.blocks) if (cited.contains(b) || b.kind != BlockKind.picture && b.kind != BlockKind.answer) if (b.text.trim().isNotEmpty) b];
    final from = all.indexWhere(cited.contains), to = all.lastIndexWhere(cited.contains), some = from >= 0 && (from > 0 || to < all.length - 1);
    if (from < 0) return const SizedBox.shrink();
    final meant = _meant([for (final b in all) if (cited.contains(b)) b]);
    final before = all.sublist(0, from), here = all.sublist(from, to + 1), after = all.sublist(to + 1);
    // Just high enough for it and a line on each side.
    if (_height == null) {
      final line = style.fontSize! * 1.5;
      var h = some ? 18.0 : 10.0;
      for (final b in some ? here : all) {
        final p = TextPainter(text: TextSpan(text: b.text, style: style), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context))..layout(maxWidth: widget.width - BoxFrame.side * 2);
        h += p.height + 9;
        p.dispose();
        if (h > widget.most) break;
      }
      _height = min(widget.most, max(h + (before.isEmpty ? 0 : line + 9) + (after.isEmpty ? 0 : line * 1.4), after.length > 3 ? line * 8 : 0));
      _scroll = ScrollController(initialScrollOffset: before.isEmpty ? 0 : -line - 9);
    }
    Widget rest(List<Block> of, int i) => Padding(padding: const EdgeInsets.symmetric(horizontal: BoxFrame.side), child: CustomPaint(foregroundPainter: _Veil(_light, look.card), child: RepaintBoundary(child: words(context, of[i]))));
    return SizedBox(
      height: _height,
      child: NotificationListener<ScrollStartNotification>(
        onNotification: (_) {
          if (_light.value == 0) _light.forward();
          return false;
        },
        child: CustomScrollView(
          controller: _scroll,
          center: _cited,
          physics: const ClampingScrollPhysics(),
          slivers: [
            SliverList.builder(itemCount: before.length, itemBuilder: (_, i) => rest(before, before.length - 1 - i)),
            SliverToBoxAdapter(
              key: _cited,
              // Scrolling moves it; it isn't drawn again.
              child: RepaintBoundary(child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: BoxFrame.side),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final b in here)
                    if (some || meant.values.any((m) => m.$1 > 0) || meant.length < here.length) _Marked(on: meant[b], colour: look.some, child: words(context, b)) else words(context, b),
                ]),
              )),
            ),
            if (after.isNotEmpty) SliverPadding(padding: const EdgeInsets.only(top: 9), sliver: SliverList.builder(itemCount: after.length, itemBuilder: (_, i) => rest(after, i))),
            const SliverToBoxAdapter(child: SizedBox(height: 10)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), ark = widget.ark, c = widget.cite, q = _got, doc = q == null ? c.document : q.loose ? null : q.document;
    final style = TextStyle(fontFamily: ark.face, fontSize: ark.letters * .95 * ark.boxScale, height: 1.5, color: look.ink, letterSpacing: 0);
    final own = isOwnPlace(c.publication), named = q == null ? publicationName(c.publication) : [if (publicationName(c.publication).startsWith('Publication "')) q.publication else publicationName(c.publication), if (q.title.isNotEmpty) q.title].join(', ');
    if (q != null) _passages(q);
    Widget words(BuildContext context, Block b) {
      final all = ark.refs(b.text), p = _on[b];
      // It may be drawn again before it's tapped: what's on it now.
      Passage now() => _on[b] ?? p!;
      final text = Padding(
        padding: EdgeInsets.only(bottom: 9, left: b.kind == BlockKind.item ? 12 : 0),
        child: MarkedText(
          key: p == null ? null : _texts[b] ??= GlobalKey(),
          registrar: SelectionContainer.maybeOf(context),
          marks: p?.marks ?? const [],
          count: ark.counting.count,
          onMark: p == null ? null : (m) => tapped(now(), m),
          onLine: p?.put == null ? null : (at) => line(now(), at),
          onMenu: p == null ? null : (m, at) => menu(now(), m, at),
          block: linked(b, [for (final (i, r) in all.indexed) (start: r.start, end: r.end, link: 'ref-$i')]),
          style: switch (b.kind) { BlockKind.heading || BlockKind.subheading => style.copyWith(fontWeight: FontWeight.w700), BlockKind.small || BlockKind.caption => style.copyWith(fontSize: ark.letters * .82 * ark.boxScale, color: look.quiet), _ => style },
          onLink: (l) {
            if (l.startsWith('ref-')) return Go.of(context).open(all[int.parse(l.substring(4))].to);
            if (q?.article.refs[l] case final PubCite r) return Go.of(context).quote(r);
            if (ark.cites(q?.article.asides[l] ?? '').firstOrNull case final Cite v) Go.of(context).cite(v);
          },
        ),
      );
      if (p == null || p.notes.isEmpty) return text;
      // A paragraph with a note has a line beside it, in the note's colour.
      return Stack(clipBehavior: Clip.none, children: [
        text,
        Positioned(left: -10, top: 5, bottom: 14, width: 3, child: DecoratedBox(decoration: BoxDecoration(color: p.notes.first.colour == 0 ? look.accent : look.dot(p.notes.first.colour), borderRadius: BorderRadius.circular(2)))),
      ]);
    }

    return boxed(BoxFrame(
      title: c.shown,
      width: widget.width,
      place: widget.place,
      onClose: widget.onClose,
      buttons: [
        if (q != null && !q.loose) IconButton(tooltip: 'Write a note here', icon: const Icon(Icons.edit_outlined, size: 20), onPressed: () => _jot(q, c)),
        if (q?.loose ?? false) IconButton(tooltip: 'Open on the website', icon: const Icon(Icons.open_in_browser_rounded, size: 20), onPressed: () => launchUrl(online(c), mode: LaunchMode.externalApplication)),
        if (doc != null && !own) IconButton(tooltip: 'Open in JW Library', icon: const Icon(Icons.open_in_new_rounded, size: 19), onPressed: () => ark.native.document(doc)),
        if (doc != null) IconButton(tooltip: 'Open the article', icon: const Icon(Icons.auto_stories_rounded, size: 20), onPressed: () => widget.onOpen(c.publication, doc, q?.paragraph ?? c.first)),
      ],
      children: [
        Padding(padding: const EdgeInsets.fromLTRB(BoxFrame.side, 0, BoxFrame.side, 8), child: Text(named, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.3, color: look.quiet))),
        if (_wrong != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(BoxFrame.side, 2, BoxFrame.side, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(_wrong!, style: TextStyle(fontSize: 15, height: 1.45, color: look.ink)), const SizedBox(height: 8), Wrap(spacing: 8, runSpacing: 6, children: [if (!own) FilledButton.icon(icon: const Icon(Icons.open_in_browser_rounded, size: 19), label: const Text('Open on the website'), onPressed: () => launchUrl(online(c), mode: LaunchMode.externalApplication)), OutlinedButton(onPressed: _get, child: const Text('Try again'))])]),
          )
        else
          AnimatedSize(
            duration: grows(context, 180),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: widget.most),
              child: q == null && c.words.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(BoxFrame.side, 8, BoxFrame.side, 24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3)),
                        if (_slow) Padding(padding: const EdgeInsets.only(top: 12), child: Text('Fetching it from jw.org. Once it\'s here, it opens at once.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet))),
                      ]),
                    )
                  : q != null
                      ? choosing((context) => _whole(context, q, style, look, words))
                      : SelectionArea(
                          contextMenuBuilder: areaMenu,
                          child: Builder(
                            builder: (context) => SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(BoxFrame.side, 0, BoxFrame.side, 10),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final p in c.words.split('\n')) words(context, Block(BlockKind.text, runs: [Run(p)]))]),
                            ),
                          ),
                        ),
            ),
          ),
      ],
    ));
  }
}
