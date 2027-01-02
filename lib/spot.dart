import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Where somebody is reading, by the words and not by how far down: letters of
/// another size, a device that's turned or a point less don't change that.
class Spot {
  const Spot(this.point, this.nth, this.part, this.words);
  final String point, words;

  /// Which paragraph of the point, and how far into it.
  final int nth;
  final double part;
  List<Object?> get kept => [point, nth, part, words];
  static Spot? from(Object? o) => switch (o) { [final String p, final int n, final num a, final String w] => Spot(p, n, a.toDouble().clamp(0, 1), w), _ => null };
}

/// Keeps a page that's read from at the same words. It's made of points, each
/// with a name and a key, one under the other in one that scrolls.
class Places {
  Places({required this.scroll, required this.view, required this.names, required this.key});
  final ScrollController scroll;

  /// What the page scrolls in.
  final GlobalKey view;
  final List<String> Function() names;
  final GlobalKey Function(int i) key;

  /// How far under the top of the page the line is that stays in front of him.
  static const line = 60.0;

  double _top(RenderBox b) => b.localToGlobal(Offset.zero, ancestor: view.currentContext?.findRenderObject()).dy;
  RenderBox? _box(int i) => switch (key(i).currentContext?.findRenderObject()) { final RenderBox b when b.hasSize => b, _ => null };

  /// The point at [y] from the top, or at [line]; the first if it's above all.
  int at([double y = line]) {
    var at = 0;
    for (var i = 0; i < names().length; i++) {
      if (_box(i) case final b? when _top(b) <= y) at = i;
    }
    return at;
  }

  /// The paragraphs of a point, in order.
  List<RenderParagraph> _paragraphs(int i) {
    final out = <RenderParagraph>[];
    void walk(RenderObject o) => o is RenderParagraph ? (o.hasSize ? out.add(o) : null) : o.visitChildren(walk);
    _box(i)?.visitChildren(walk);
    return out;
  }

  /// The words at [line], however large they are; null at the very top.
  Spot? get now {
    if (!scroll.hasClients || scroll.offset <= 0 || names().isEmpty) return null;
    final at = this.at(), box = _box(at);
    if (box == null || _top(box) > line) return null;
    final all = _paragraphs(at);
    RenderParagraph? on, above;
    for (final p in all) {
      final top = _top(p);
      if (top > line) continue;
      if (top + p.size.height > line && p.text.toPlainText().length >= (on?.text.toPlainText().length ?? 0)) on = p;
      if (above == null || top >= _top(above)) above = p;
    }
    final p = on ?? above, b = p ?? box, words = p?.text.toPlainText() ?? '';
    return Spot(names()[at], p == null ? -1 : all.indexOf(p), ((line - _top(b)) / max(1, b.size.height)).clamp(0, 1), words.substring(0, min(60, words.length)));
  }

  /// Puts those words there again, also if something was changed around them.
  void put(Spot s) {
    if (!scroll.hasClients) return;
    final all = names(), at = all.indexOf(s.point);
    RenderBox? to;
    for (final i in {if (at >= 0) at, for (var i = 0; i < all.length; i++) i}) {
      final same = [for (final (n, p) in _paragraphs(i).indexed) if (s.words.trim().isNotEmpty && p.text.toPlainText().startsWith(s.words)) (n, p)]..sort((a, b) => (a.$1 - s.nth).abs() - (b.$1 - s.nth).abs());
      if ((to = same.firstOrNull?.$2) != null) break;
    }
    if (to == null && at >= 0) {
      final p = _paragraphs(at);
      to = s.nth < 0 || p.isEmpty ? _box(at) : p[min(s.nth, p.length - 1)];
    }
    if (to != null) scroll.jumpTo((scroll.offset + _top(to) + s.part * to.size.height - line).clamp(0, scroll.position.maxScrollExtent));
  }

  // Once it's found it holds until he moves the page himself: a window that's
  // dragged larger would lose a line with every step.
  Spot? _fixed;
  bool _placing = false;

  /// Before something changes: where it is now.
  void take() => _fixed ??= now;

  /// The page was scrolled.
  void moved() => _placing ? null : _fixed = null;

  /// What's drawn next is laid out anew, and the words stay.
  void hold([VoidCallback? then]) {
    take();
    _placing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_fixed case final s? when view.currentContext != null) put(s);
      _placing = false;
      then?.call();
    });
  }

  (Size, TextScaler)? _fits;

  /// From `didChangeDependencies`: turned over, or a window of another size.
  /// Nothing is laid out anew yet by then.
  void fits(BuildContext context, [VoidCallback? then]) {
    final now = (MediaQuery.sizeOf(context), MediaQuery.textScalerOf(context));
    if (_fits != null && _fits != now && scroll.hasClients) hold(then);
    _fits = now;
  }
}
