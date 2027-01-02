import 'dart:ui' show BoxHeightStyle;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
// The lines as they're laid out: the editor has no other way to say where a
// word stands.
// ignore_for_file: implementation_imports
import 'package:flutter_quill/src/editor/widgets/box.dart' show RenderContentProxyBox;
import 'package:flutter_quill/src/editor/widgets/text/text_line.dart' show RenderEditableTextLine;

import 'ark.dart';
import 'backing.dart';
import 'go.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart';
import 'reader/quote.dart';
import 'reading.dart' show referred;
import 'scripture.dart';
import 'soft.dart';
import 'spell.dart';
import 'writing.dart' show Sheet;

typedef QuillLine = q.Line;
typedef QuillBlock = q.Block;

enum Under { scripture, spelling, grammar }

/// Something in a line that's written: letters [from] to [to], and what's
/// there: a scripture, or a [Flaw].
typedef Found = ({int from, int to, Under kind, Object what});

/// Draws lines under what's being written, without a hand in the words
/// themselves: spelling in red, grammar in blue. Scriptures have their colour
/// from [citedSpan]. A tap on one of them says what can be done.
class Underlined extends StatefulWidget {
  const Underlined({super.key, required this.ark, required this.sheet, required this.child});
  final Ark ark;
  final Sheet sheet;
  final Widget child;
  @override
  State<Underlined> createState() => _UnderlinedState();
}

class _UnderlinedState extends State<Underlined> {
  final _box = GlobalKey();
  OverlayEntry? _offer;
  Offset? _down;
  Sheet get sheet => widget.sheet;

  @override
  void initState() {
    super.initState();
    sheet.control.addListener(_moved);
  }

  @override
  void dispose() {
    sheet.control.removeListener(_moved);
    _close();
    super.dispose();
  }

  void _moved() => _close();

  void _close() {
    if (_offer != null) sheet.spelling = false;
    _offer?.remove();
    _offer?.dispose();
    _offer = null;
  }

  // What's in each line stays known until its words change.
  final _known = <String, (int, List<Found>)>{};
  int _turn = 0;
  List<Found> _find(String text) {
    if (_known[text] case (final turn, final had) when turn == _turn) return had;
    if (_known.length > 600) _known.clear();
    final refs = widget.ark.refs(text);
    final all = <Found>[
      for (final r in refs) (from: r.start, to: r.end, kind: Under.scripture, what: r.to),
      for (final f in widget.ark.words.line(text))
        if (refs.every((r) => f.to <= r.start || f.from >= r.end)) (from: f.from, to: f.to, kind: f.grammar ? Under.grammar : Under.spelling, what: f),
    ];
    _known[text] = (_turn, all);
    return all;
  }

  void _tap(PointerUpEvent e) {
    final d = _down;
    _down = null;
    if (d == null || (e.position - d).distance > 8) return;
    // A finger that stays down chooses the word: the editor's menu is for that.
    if (e.kind == PointerDeviceKind.touch && e.timeStamp - _when > kLongPressTimeout) return;
    // Known before the editor hears of it, so that only one menu opens.
    final on = _right ? _at(e.position) : null;
    sheet.spelling = on?.$1.what is Flaw;
    // On a reference the right button gives the editor's menu, which is then about that one.
    if (on case (final f, final start, _, _) when f.what is! Flaw) {
      sheet.pointed = (at: TextSelection(baseOffset: start + f.from, extentOffset: start + f.to), to: f.what);
      return;
    }
    // The editor puts the cursor there first.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _ask(e.position);
        if (_offer == null) sheet.spelling = false;
      })
      ..ensureVisualUpdate();
  }

  Duration _when = Duration.zero;
  bool _right = false;

  void _ask(Offset at) {
    if (_at(at) case (final f, final start, final word, final spot)) _show(f, start, word, spot);
  }

  /// What's under [at]: where its line starts, its letters, and its place.
  (Found, int, String, Rect)? _at(Offset at) {
    final me = mounted ? _box.currentContext?.findRenderObject() : null;
    if (me is! RenderBox || !me.attached) return null;
    final here = me.globalToLocal(at);
    final lines = _linesOf(sheet, me);
    for (final l in lines) {
      if (!(l.at & l.box.size).inflate(2).contains(here)) continue;
      final text = l.line.toPlainText();
      for (final f in _find(text)) {
        final rects = l.rects(f);
        if (!rects.any((r) => r.inflate(3).contains(here))) continue;
        final r = rects.first;
        return (f, l.line.documentOffset, text.substring(f.from, f.to), me.localToGlobal(r.topLeft) & r.size);
      }
    }
    return null;
  }

  void _put(int from, String was, String now) {
    _close();
    final c = sheet.control, plain = c.document.toPlainText();
    // Something may have been typed meanwhile.
    if (from + was.length > plain.length || plain.substring(from, from + was.length) != was) return;
    c.replaceText(from, was.length, now, TextSelection.collapsed(offset: from + now.length));
  }

  void _show(Found f, int start, String word, Rect at) {
    _close();
    final over = Overlay.maybeOf(context), go = Go.maybeOf(context), ark = widget.ark, from = start + f.from;
    if (over == null) return;
    final what = f.what;
    if (what is! Flaw && go == null) return;
    final flaw = what is Flaw ? what : null, better = flaw == null ? const <String>[] : flaw.grammar ? flaw.better : ark.words.suggest(word);
    final face = over.context.findRenderObject()! as RenderBox, spot = face.globalToLocal(at.topLeft) & at.size;
    final entry = OverlayEntry(
      builder: (context) {
        final look = Look.of(context);
        return CustomSingleChildLayout(
          delegate: _Under(spot),
          child: TapRegion(
            onTapOutside: (_) => _close(),
            child: Shuts(onBack: _close, child: ExcludeFocus(
              child: Arrive(
                child: Material(
                  color: look.card,
                  elevation: 6,
                  shadowColor: Colors.black.withValues(alpha: .35),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: look.line)),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (flaw != null && flaw.why.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(6, 0, 6, 8), child: Text(flaw.why, style: TextStyle(fontSize: 13, color: look.quiet))),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        if (flaw == null)
                          Pill('Open ${switch (what) { final Cite c => c.name, final PubCite p => p.name, _ => '' }}', icon: Icons.menu_book_rounded, onTap: () {
                            _close();
                            go!.open(what);
                          }),
                        for (final b in better) Pill(b, onTap: () => _put(from, word, b)),
                        if (flaw != null && !flaw.grammar) ...[
                          if (better.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(6, 8, 6, 6), child: Text('Nothing like it is known.', style: TextStyle(fontSize: 14, color: look.quiet))),
                          Pill('Add to dictionary', icon: Icons.add_rounded, onTap: () {
                            _close();
                            ark.ownWord(word);
                          }),
                        ],
                        if (flaw != null)
                          Pill('Ignore', icon: Icons.visibility_off_outlined, onTap: () {
                            _close();
                            ark.ignoreWord(word);
                          }),
                      ]),
                    ]),
                  ),
                ),
              ),
            )),
          ),
        );
      },
    );
    over.insert(_offer = entry);
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: Listener(
          onPointerDown: (e) {
            _down = e.position;
            _when = e.timeStamp;
            _right = e.buttons & kSecondaryButton != 0;
            sheet.pointed = null;
          },
          onPointerUp: _tap,
          child: ListenableBuilder(
            listenable: widget.ark.words,
            child: widget.child,
            builder: (context, child) {
              _turn++;
              return CustomPaint(key: _box, painter: _Lines(this, Look.of(context), _turn, soft: true), foregroundPainter: _Lines(this, Look.of(context), _turn), child: child);
            },
          ),
        ),
      );
}

/// A reference in what's being written looks just as it does when it's read
/// (RichView), so nothing changes when the writing starts.
InlineSpan citedSpan(BuildContext context, q.Node node, int offset, String text, TextStyle? style, GestureRecognizer? tap) {
  final ark = Go.maybeOf(context)?.ark, line = node.parent;
  // Ticked off, it's greyed and struck through, unless it has a look of its own.
  if (line is q.Line && line.style.attributes['list']?.value == 'checked') {
    final own = node.style.attributes;
    style = (style ?? const TextStyle()).copyWith(color: own.containsKey('color') ? null : Look.of(context).quiet, decoration: own.containsKey('underline') ? null : TextDecoration.lineThrough);
  }
  final all = ark == null ? const <({int start, int end, Object to})>[] : ark.refs(line is q.Line ? line.toPlainText() : node.toPlainText());
  if (all.isEmpty) return TextSpan(text: text, style: style, recognizer: tap);
  final from = (line is q.Line ? node.offset : 0) + offset, look = Look.of(context), out = <InlineSpan>[];
  final on = (style ?? const TextStyle()).merge(referred(look));
  var at = 0;
  for (final r in all) {
    final a = (r.start - from).clamp(at, text.length), b = (r.end - from).clamp(at, text.length);
    if (b <= a) continue;
    if (a > at) out.add(TextSpan(text: text.substring(at, a), style: style, recognizer: tap));
    out.add(TextSpan(text: text.substring(a, b), style: on, recognizer: tap));
    at = b;
  }
  if (out.isEmpty) return TextSpan(text: text, style: style, recognizer: tap);
  if (at < text.length) out.add(TextSpan(text: text.substring(at), style: style, recognizer: tap));
  return TextSpan(children: out);
}

class _Under extends SingleChildLayoutDelegate {
  const _Under(this.at);
  final Rect at;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(maxWidth: (c.maxWidth - 16).clamp(0, 380), maxHeight: c.maxHeight);
  @override
  Offset getPositionForChild(Size size, Size child) {
    final under = at.bottom + 8, y = under + child.height < size.height - 8 ? under : at.top - child.height - 8;
    return Offset(at.left.clamp(8.0, (size.width - child.width - 8).clamp(8.0, double.infinity)), y.clamp(8.0, double.infinity));
  }

  @override
  bool shouldRelayout(_Under old) => old.at != at;
}

/// One line of the editor, and where it stands on the paper.
class _Laid {
  _Laid(this.box, this.words, this.line, this.at);
  final RenderEditableTextLine box;

  /// A [RenderParagraph], or in a study a [q.RenderFlowText].
  final RenderBox words;
  final QuillLine line;
  final Offset at;

  List<Rect> rects(Found f) {
    final by = MatrixUtils.getAsTranslation(words.getTransformTo(box)) ?? Offset.zero;
    final s = TextSelection(baseOffset: f.from, extentOffset: f.to);
    return [
      for (final b in switch (words) { final RenderParagraph p => p.getBoxesForSelection(s), final q.RenderFlowText t => t.getBoxesForSelection(s, boxHeightStyle: BoxHeightStyle.tight), _ => const <TextBox>[] }) b.toRect().shift(at + by),
    ];
  }
}

List<_Laid> _linesOf(Sheet sheet, RenderObject paper) {
  final out = <_Laid>[], e = sheet.editor.currentState?.renderEditor;
  if (e == null || !e.attached || !e.hasSize) return out;
  RenderBox? words(RenderObject o) {
    RenderBox? got;
    o.visitChildren((c) => got ??= c is RenderContentProxyBox ? _first(c) : null);
    return got;
  }

  void look(RenderObject o, Offset at) => o.visitChildren((c) {
        if (c is! RenderBox) return;
        final here = at + (c.parentData is BoxParentData ? (c.parentData! as BoxParentData).offset : Offset.zero);
        if (c is RenderEditableTextLine) {
          if (words(c) case final RenderBox p) out.add(_Laid(c, p, c.line, here));
        } else {
          look(c, here);
        }
      });
  look(e, MatrixUtils.getAsTranslation(e.getTransformTo(paper)) ?? Offset.zero);
  return out;
}

RenderBox? _first(RenderObject o) {
  if (o is RenderParagraph || o is q.RenderFlowText) return o as RenderBox;
  RenderBox? got;
  o.visitChildren((c) => got ??= _first(c));
  return got;
}

class _Lines extends CustomPainter {
  _Lines(this.of, this.look, this.turn, {this.soft = false});

  /// The bubbles behind references, not the lines under mistakes.
  final bool soft;
  final _UnderlinedState of;
  final Look look;
  final int turn;

  // Where the lines go, until the words or their room change: the cursor
  // blinks twice a second, and nothing else is different then.
  static final _drawn = Expando<(String, Size, (int, int), bool, List<(Under, Rect)>)>(), _bubbles = Expando<(String, Size, (int, int), List<List<Rect>>)>();

  @override
  void paint(Canvas canvas, Size size) {
    final paper = of._box.currentContext?.findRenderObject(), sheet = of.sheet;
    if (paper == null) return;
    final s = sheet.control.selection, seen = canvas.getLocalClipBounds();
    for (final l in _linesOf(sheet, paper)) {
      if (!seen.isEmpty && !seen.overlaps(l.at & l.box.size)) continue;
      final text = l.line.toPlainText(), cursor = s.isCollapsed && sheet.focus.hasFocus ? s.extentOffset - l.line.documentOffset : -1;
      if (soft) {
        final refs = [for (final f in of._find(text)) if (f.kind == Under.scripture) f];
        if (refs.isEmpty) continue;
        final turn = (this.turn, switch (l.words) { final q.RenderFlowText t => t.turn, _ => 0 });
        var had = _bubbles[l.box];
        if (had == null || had.$1 != text || had.$2 != l.box.size || had.$3 != turn) {
          _bubbles[l.box] = had = (text, l.box.size, turn, [for (final f in refs) [for (final r in l.rects(f)) r.shift(-l.at)]]);
        }
        for (final r in had.$4) {
          paintSoft(canvas, r.map((r) => r.shift(l.at)), softColour(look));
        }
        continue;
      }
      final found = of._find(text).where((f) => f.kind != Under.scripture).toList();
      if (found.isEmpty) continue;
      // The word that's being typed isn't wrong yet.
      final open = found.where((f) => f.to == cursor).firstOrNull;
      final turn = (this.turn, switch (l.words) { final q.RenderFlowText t => t.turn, _ => 0 });
      var had = _drawn[l.box];
      if (had == null || had.$1 != text || had.$2 != l.box.size || had.$3 != turn || had.$4 != (open != null) || open != null) {
        had = (text, l.box.size, turn, open != null, [for (final f in found) if (f != open) for (final r in l.rects(f)) (f.kind, r.shift(-l.at))]);
        _drawn[l.box] = had;
      }
      for (final (kind, r) in had.$5) {
        _line(canvas, kind, r.shift(l.at));
      }
    }
  }

  void _line(Canvas canvas, Under kind, Rect r) {
    final y = r.bottom - r.height * .1;
    final colour = kind == Under.spelling ? (look.dark ? const Color(0xFFFF8A80) : const Color(0xFFD32F2F)) : (look.dark ? const Color(0xFF82B1FF) : const Color(0xFF1E63D0));
    final wave = Path()..moveTo(r.left, y);
    for (var x = r.left, up = true; x < r.right; x += 3, up = !up) {
      wave.lineTo((x + 3).clamp(r.left, r.right), y + (up ? 2.6 : 0));
    }
    canvas.drawPath(wave, Paint()
      ..color = colour
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3);
  }

  @override
  bool shouldRepaint(_Lines old) => old.turn != turn || old.look != look;
}
