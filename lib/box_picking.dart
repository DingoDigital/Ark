import 'dart:math';

import 'package:flutter/material.dart';

import 'ark.dart' show Put;
import 'options.dart';
import 'picking.dart';
import 'study.dart';
import 'verse_box.dart' show BoxPlace;
import 'writing.dart' show openJot;

/// Choosing words in a floating box. The bar stands by the words, over the box
/// and whatever is around it, and goes along when the box is dragged.
mixin BoxPicking<T extends StatefulWidget> on State<T>, Picking<T> {
  BoxPlace get boxPlace;
  ScrollController? get boxScroll;

  final _over = OverlayPortalController(), _group = Object(), _area = GlobalKey<SelectionAreaState>(), _field = GlobalKey();
  double _tall = 0, _head = 0;

  /// Where the words' own window was when they were chosen, and the box.
  Offset _from = Offset.zero, _boxWas = Offset.zero;
  Offset _downOn = Offset.zero;

  @override
  void initState() {
    super.initState();
    _over.show();
  }

  double get _scrolled => boxScroll?.hasClients ?? false ? boxScroll!.offset : 0;

  @override
  Rect barAt(Rect r) {
    final f = _field.currentContext!.findRenderObject()! as RenderBox;
    _tall = f.size.height;
    _from = f.localToGlobal(Offset.zero, ancestor: Overlay.of(context).context.findRenderObject());
    _boxWas = boxPlace.shown;
    _head = -f.globalToLocal((context.findRenderObject()! as RenderBox).localToGlobal(Offset.zero)).dy;
    return (f.globalToLocal(r.topLeft) + Offset(0, _scrolled)) & r.size;
  }

  /// Where the words are now. Scrolled out of sight, the edge of the box.
  Rect _now(Picked k) {
    final r = k.at.translate(0, -_scrolled), at = r.top.clamp(0.0, _tall), end = r.bottom.clamp(at, max(at, _tall));
    // Not over the box's name and buttons: above those, then.
    final top = at < 62 ? -_head : at;
    return _from + boxPlace.shown - _boxWas + Offset(r.left, top) & Size(r.width, end - top);
  }

  @override
  void letGo() => _area.currentState?.selectableRegion.clearSelection();

  /// A note is written in the small window, so the box stays where it is.
  @override
  void writeOn(Passage p, [Note? n, Put? put, String? quote]) {
    if (n == null && put == null && p.notes.isNotEmpty) {
      showOptions(context, _downOn, title: p.name, [
        Opt(Icons.add_rounded, 'New note', () => openJot(context, pickArk, put: p.put)),
        null,
        for (final n in p.notes.take(8)) Opt(Icons.sticky_note_2_outlined, _called(n), () => writeOn(p, n)),
      ]);
      return;
    }
    final m = n?.mark == null ? null : p.marks.where((m) => m.id == n!.mark).firstOrNull, s = m == null || p.block == null ? null : pickArk.counting.count.span(p.block!.text, m.start, m.end, skip: p.block!.skip);
    openJot(context, pickArk, note: n, put: put ?? p.put, quote: quote ?? (s == null ? '' : p.block!.text.substring(s.$1, s.$2)));
  }

  static String _called(Note n) {
    final s = (n.title.trim().isEmpty ? n.text : n.title).trim().split('\n').first;
    return s.isEmpty ? 'A note' : s.length > 44 ? '${s.substring(0, 42).trimRight()}…' : s;
  }

  void _down(PointerDownEvent e) {
    wasUp = picked;
    downAt = _downOn = e.position;
  }

  void _up(PointerUpEvent e) {
    if (picked != null && downAt != null && (e.position - downAt!).distance <= 8) setState(() => picked = null);
  }

  /// All of the box: a tap beside it lets go of what's chosen.
  Widget boxed(Widget child) => TapRegion(groupId: _group, onTapOutside: (_) => picked == null ? null : unpick(), child: child);

  /// The words of the box, to choose from.
  Widget choosing(Widget Function(BuildContext context) words) => OverlayPortal(
        controller: _over,
        overlayChildBuilder: (context) => switch (picked) {
          null => const SizedBox.shrink(),
          final k => Positioned.fill(child: TapRegion(groupId: _group, consumeOutsideTaps: false, child: bar(k, Listenable.merge([boxScroll, boxPlace]), () => _now(k)))),
        },
        child: Listener(
          onPointerDown: _down,
          onPointerUp: _up,
          child: KeyedSubtree(
            key: _field,
            child: SelectionArea(
              key: _area,
              contextMenuBuilder: (_, _) => const SizedBox.shrink(),
              child: Builder(builder: (context) {
                watch(SelectableRegionSelectionStatusScope.maybeOf(context));
                return words(context);
              }),
            ),
          ),
        ),
      );
}
