import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'ark.dart';
import 'chapter.dart' show BibleOffer;
import 'look.dart';
import 'scripture.dart';

/// Where the box is. It opens in the middle, and then goes exactly where the
/// mouse or finger takes it.
class BoxPlace extends ChangeNotifier {
  /// Its corner, as it was dragged; null in the middle.
  Offset? _at;
  Offset _shown = Offset.zero;

  void grab() => _at = _shown;
  void by(Offset d) {
    _at = (_at ?? _shown) + d;
    notifyListeners();
  }

  void middle() => _at = null;
}

class BoxLayout extends SingleChildLayoutDelegate {
  BoxLayout(this.place) : super(relayout: place);
  final BoxPlace place;
  static const edge = 8.0;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen().deflate(const EdgeInsets.all(edge));
  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final child = childSize;
    final most = Offset(max(edge, size.width - child.width - edge), max(edge, size.height - child.height - edge)), at = place._at;
    return place._shown = at == null ? Offset((size.width - child.width) / 2, (size.height - child.height) / 2) : Offset(at.dx.clamp(edge, most.dx), at.dy.clamp(edge, most.dy));
  }

  @override
  bool shouldRelayout(BoxLayout oldDelegate) => oldDelegate.place != place;
}

/// A cited verse in a small floating window. The whole chapter is in it from
/// the start: one greyed line shows above and below, and scrolling brings the
/// rest up to full strength. Nothing appears, moves or changes size.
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

class _VerseBoxState extends State<VerseBox> with SingleTickerProviderStateMixin {
  late final _light = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  ScrollController? _scroll;
  double _height = 0;
  Object? _for;

  @override
  void dispose() {
    _light.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  static const side = 18.0;
  TextDirection get _way => widget.ark.boxBible?.fromRight ?? false ? TextDirection.rtl : TextDirection.ltr;

  List<TextSpan> _spans(Map<int, String> text, Look look, double t) {
    final c = widget.cite, faint = Color.lerp(look.quiet.withValues(alpha: .5), look.ink, t);
    return [
      for (final (i, v) in text.entries.indexed) ...[
        if (v.key > 0) TextSpan(text: '${v.key}\u00a0', style: TextStyle(fontFamily: round, fontSize: widget.ark.letters * .68, fontWeight: FontWeight.w800, color: c.has(v.key) ? look.accent : Color.lerp(look.quiet.withValues(alpha: .5), look.accent, t))),
        TextSpan(text: '${v.value}${i == text.length - 1 ? '' : v.value.contains('\n') || v.key == 0 ? '\n' : ' '}', style: TextStyle(color: c.has(v.key) ? look.ink : faint, fontStyle: v.key == 0 ? FontStyle.italic : null)),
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
    final keys = text.keys.toList();
    var i = 0;
    for (final v in keys) {
      final start = at;
      if (v > 0) at += spans[i++].text!.length;
      at += spans[i++].text!.length;
      if (widget.cite.has(v)) {
        if (from < 0) from = start;
        to = at - 1;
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
    final style = TextStyle(fontFamily: ark.face, fontSize: ark.letters * .95, height: 1.5, color: look.ink, letterSpacing: 0), scale = MediaQuery.textScalerOf(context);
    final empty = text != null && text.isEmpty;
    if (text != null && !empty) _measure(text, style, scale, look);
    return Material(
      color: look.card,
      elevation: 14,
      shadowColor: Colors.black.withValues(alpha: look.dark ? .7 : .35),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: look.much)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: widget.width,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          MouseRegion(
            cursor: SystemMouseCursors.move,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onPanStart: (_) => widget.place.grab(),
              onPanUpdate: (d) => widget.place.by(d.delta),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(side, 4, 6, 0),
                child: Row(children: [
                  Expanded(child: Text(bible == null ? c.name : c.named(bible.name(c.book)), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: look.accent))),
                  IconButton(tooltip: 'Open in the Bible', icon: const Icon(Icons.menu_book_rounded, size: 20), onPressed: widget.onOpen),
                  IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded, size: 20), onPressed: widget.onClose),
                ]),
              ),
            ),
          ),
          if (text == null)
            Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 12), child: BibleOffer(ark: ark))
          else if (empty)
            Padding(padding: const EdgeInsets.fromLTRB(side, 4, side, 18), child: Text('This Bible doesn\'t have this book yet.', style: TextStyle(fontSize: 15, color: look.quiet)))
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: SizedBox(
                height: _height,
                child: NotificationListener<ScrollUpdateNotification>(
                  onNotification: (_) {
                    if (_light.value == 0) _light.forward();
                    return false;
                  },
                  child: SingleChildScrollView(
                    key: ObjectKey(_scroll),
                    controller: _scroll,
                    padding: const EdgeInsets.symmetric(horizontal: side),
                    physics: const ClampingScrollPhysics(),
                    child: AnimatedBuilder(animation: _light, builder: (context, _) => RichText(textScaler: scale, textDirection: _way, text: TextSpan(style: style, children: _spans(text, look, Curves.easeOut.transform(_light.value))))),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
