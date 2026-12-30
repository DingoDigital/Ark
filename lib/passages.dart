import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'go.dart';
import 'look.dart';
import 'mark_bar.dart';
import 'marking.dart';
import 'motion.dart';
import 'parts.dart';
import 'reader/article.dart';
import 'reading.dart';
import 'study.dart';
import 'writing.dart';

/// One verse or paragraph, and everything on it.
class Passage {
  const Passage({required this.id, this.block, this.number, this.marks = const [], this.notes = const [], this.pages = const [], this.put, this.name = '', this.addLabel, this.bars = 0, this.onOpen, this.onCopy, this.picture});

  /// The verse or paragraph; 0 is the whole chapter or article.
  final int id;
  final Block? block;
  final String? number;
  final List<Mark> marks;
  final List<Note> notes;
  final List<Leaf> pages;

  /// Where a note written here goes. Null: nothing can be added.
  final Put? put;

  /// What a screen reader calls it.
  final String name;

  /// Words on the button that adds a note, for the whole chapter or article.
  final String? addLabel;

  /// Without the text, highlights are bars on this many words.
  final int bars;
  final VoidCallback? onOpen, onCopy;
  final Widget? picture;
}

/// Words that were chosen, or the highlight that was tapped.
typedef _Picked = ({Passage on, List<Words> words, Map<int, List<bool>> solid, String text, Rect at, Mark? mark});

/// Text with its notes beside it, or under it on a phone. Tapping a verse's
/// number writes a note right there; tapping a note changes it in place.
class Passages extends StatefulWidget {
  const Passages({super.key, required this.ark, required this.all, this.target, this.asides = const {}, this.onPage, this.top = const []});
  final Ark ark;
  final List<Passage> all;
  final int? target;
  final Map<String, String> asides;
  final ValueChanged<Leaf>? onPage;
  final List<Widget> top;
  @override
  State<Passages> createState() => _PassagesState();
}

class _PassagesState extends State<Passages> {
  final _target = GlobalKey();
  ({int at, String id, Note? note, Put? put, GlobalKey key})? _open;
  (int, String)? _aside;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _target.currentContext;
      if (c != null) Scrollable.ensureVisible(c, alignment: .12);
    });
  }

  @override
  void dispose() {
    _toForm?.cancel();
    _status?.removeListener(_choosing);
    _scroll.dispose();
    super.dispose();
  }

  // Highlighting: words are chosen the way this device always does it, and
  // the colours come up beside them.
  final _scroll = ScrollController(), _area = GlobalKey<SelectionAreaState>(), _texts = <int, GlobalKey<MarkedTextState>>{};

  /// By its place in the list: an article can have a paragraph in two parts.
  GlobalKey<MarkedTextState> _text(Passage p) => _texts[widget.all.indexOf(p)] ??= GlobalKey();
  ValueListenable<SelectableRegionSelectionStatus>? _status;
  _Picked? _picked;

  void _watch(ValueListenable<SelectableRegionSelectionStatus>? s) {
    if (identical(s, _status)) return;
    _status?.removeListener(_choosing);
    _status = s?..addListener(_choosing);
  }

  void _choosing() {
    if (!mounted) return;
    if (_picked != null) setState(() => _picked = null);
    if (_status?.value != SelectableRegionSelectionStatus.finalized) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _choose());
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// [r] is where the words are on the screen; kept as on the whole page.
  Rect _onPage(Rect r) => (_area.currentContext!.findRenderObject()! as RenderBox).globalToLocal(r.topLeft).translate(0, _scroll.offset) & r.size;

  void _choose() {
    if (!mounted || _status?.value != SelectableRegionSelectionStatus.finalized) return;
    final words = <Words>[], solid = <int, List<bool>>{}, text = <String>[];
    Passage? first;
    Rect? at;
    for (final p in widget.all) {
      final t = _text(p).currentState, c = t?.chosen, r = c == null ? null : t!.place(c.from, c.to);
      if (c == null || r == null) continue;
      first ??= p;
      at = at?.expandToInclude(r) ?? r;
      words.add([...p.put!.block!, c.first, c.last]);
      solid[p.id] = t!.widget.count.solid(p.block!.text, skip: p.block!.skip);
      text.add(p.block!.text.substring(c.from, c.to));
    }
    if (first == null) return;
    final box = _onPage(at!);
    setState(() => _picked = (on: first!, words: words, solid: solid, text: text.join('\n'), at: box, mark: null));
  }

  void _tapped(Passage p, Mark m) => WidgetsBinding.instance
    ..addPostFrameCallback((_) {
      final t = mounted ? _text(p).currentState : null, s = t?.letters(m), r = s == null ? null : t!.place(s.$1, s.$2);
      if (r == null) return;
      setState(() => _picked = (on: p, words: const [], solid: const {}, text: p.block!.text.substring(s!.$1, s.$2), at: _onPage(r), mark: m));
    })
    ..ensureVisualUpdate();

  void _unpick() {
    _area.currentState?.selectableRegion.clearSelection();
    if (mounted) setState(() => _picked = null);
  }

  Future<String> _colour(_Picked k, int c) async {
    final m = k.mark;
    _unpick();
    unawaited(HapticFeedback.selectionClick());
    if (m == null) return widget.ark.highlight(k.on.put!, k.words, c, solid: k.solid);
    if (m.colour != c) await widget.ark.recolour(m.id, c);
    return m.id;
  }

  Future<void> _noteOn(_Picked k) async {
    final has = k.mark == null ? null : k.on.notes.where((n) => n.mark == k.mark!.id).firstOrNull;
    if (has != null) {
      _unpick();
      return _write(k.on, has);
    }
    final c = k.mark?.colour ?? widget.ark.ink, id = await _colour(k, c);
    if (mounted) _write(k.on, null, k.on.put!.on(id, c));
  }

  Future<void> _remove(Mark m) async {
    final ark = widget.ark;
    _unpick();
    await ark.unmark(m.id);
    if (mounted) say(context, 'Highlight taken off.', action: 'Undo', onAction: () => ark.restore('mark', m.id));
  }

  Timer? _toForm;
  void _write(Passage p, [Note? n, Put? put]) {
    final key = GlobalKey();
    setState(() => _open = (at: p.id, id: n?.id ?? Ark.newId(), note: n, put: put ?? p.put, key: key));
    // Once it has unfolded, all of it should be on the screen.
    _toForm?.cancel();
    _toForm = Timer(const Duration(milliseconds: 260), () {
      final c = mounted ? key.currentContext : null, b = c?.findRenderObject() as RenderBox?, area = _area.currentContext?.findRenderObject() as RenderBox?;
      if (c == null || b == null || area == null || !_scroll.hasClients) return;
      final top = area.globalToLocal(b.localToGlobal(Offset.zero)).dy, over = top + b.size.height + 12 - area.size.height;
      if (over <= 0) return;
      final to = (_scroll.offset + (over < top - 64 ? over : top - 64)).clamp(0.0, _scroll.position.maxScrollExtent);
      still(context) ? _scroll.jumpTo(to) : _scroll.animateTo(to, duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic);
    });
  }
  void _done() => setState(() => _open = null);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final any = _open != null || widget.all.any((p) => p.notes.isNotEmpty || p.pages.isNotEmpty);
        final beside = box.maxWidth >= 720 && widget.ark.notesBeside && any;
        final page = SingleChildScrollView(
          controller: _scroll,
          child: Builder(builder: (context) {
            final here = SelectionContainer.maybeOf(context);
            _watch(SelectableRegionSelectionStatusScope.maybeOf(context));
            // Only the text itself can be chosen, not the notes and buttons.
            return SelectionContainer.disabled(child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: beside ? 1320 : 860),
              child: Padding(
                padding: EdgeInsets.fromLTRB(6, 4, beside ? 24 : 16, 40),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  ...widget.top,
                  ...beside ? _beside(here) : [for (final p in widget.all) _row(p, here)],
                ]),
              ),
            ),
            ));
          }),
        );
        final k = _picked;
        return Stack(children: [
          Positioned.fill(child: SelectionArea(key: _area, contextMenuBuilder: (_, _) => const SizedBox.shrink(), child: page)),
          if (k != null)
            Positioned.fill(
              child: MarkBar(
                key: ValueKey((k.at, k.mark?.id)),
                at: k.at,
                scroll: _scroll,
                colour: k.mark?.colour,
                onColour: (c) => _colour(k, c),
                onNote: () => _noteOn(k),
                onCopy: () {
                  Clipboard.setData(ClipboardData(text: k.text));
                  _unpick();
                  say(context, 'Copied.');
                },
                onRemove: k.mark == null ? null : () => _remove(k.mark!),
              ),
            ),
        ]);
      });

  /// A verse's notes stand beside it, and the verses after it go on next to
  /// them, so a verse with many notes leaves no hole in the text.
  List<Widget> _beside(SelectionRegistrar? here) {
    final out = <Widget>[];
    var texts = <Widget>[], notes = <Widget>[];
    void close() {
      if (texts.isEmpty) return;
      final t = texts, n = notes;
      out.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 6, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: t)),
        const SizedBox(width: 24),
        Expanded(flex: 5, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: n)),
      ]));
      (texts, notes) = (<Widget>[], <Widget>[]);
    }

    for (final p in widget.all) {
      final w = _written(p);
      if (w.isNotEmpty) close();
      if (w.isNotEmpty) notes = w;
      texts.add(_row(p, here, under: false));
    }
    close();
    return out;
  }

  /// The notes on [p], and the one being written first.
  List<Widget> _written(Passage p) {
    final look = Look.of(context), ark = widget.ark, open = _open?.at == p.id ? _open : null;
    final form = open == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Arrive(key: ValueKey(open.id), unfold: true, child: NoteForm(key: open.key, ark: ark, id: open.id, note: open.note, put: open.note == null ? open.put : null, onDone: _done, actions: [
              if (p.onCopy != null) IconButton(tooltip: 'Copy the verse', icon: const Icon(Icons.copy_rounded, size: 21), onPressed: p.onCopy),
              if (p.onOpen != null) IconButton(tooltip: 'Open in JW Library', icon: const Icon(Icons.open_in_new_rounded, size: 21), onPressed: p.onOpen),
            ])),
          );
    var shown = false;
    final written = <Widget>[];
    for (final n in p.notes) {
      if (n.id == _open?.id) {
        if (form != null) written.add(form);
        shown = true;
      } else {
        written.add(Padding(padding: const EdgeInsets.only(bottom: 8), child: Panel(colour: look.paper(n.colour), padding: const EdgeInsets.fromLTRB(16, 11, 16, 11), onTap: () => _write(p, n), child: NoteText(note: n, size: ark.letters * .9, face: ark.face, from: false))));
      }
    }
    if (form != null && !shown) written.insert(0, form);
    for (final l in p.pages) {
      written.add(Padding(padding: const EdgeInsets.only(bottom: 8), child: Align(alignment: Alignment.centerLeft, child: Pill(l.title.isEmpty ? 'A page' : l.title, icon: Icons.description_outlined, onTap: () => widget.onPage?.call(l)))));
    }
    return written;
  }

  Widget _row(Passage p, SelectionRegistrar? here, {bool under = true}) {
    final look = Look.of(context), open = _open?.at == p.id, b = p.block, written = under ? _written(p) : const <Widget>[];
    final text = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (b != null) _words(p, b, look, here),
      if (b == null && p.marks.isNotEmpty) _bars(p, look),
      if (p.addLabel != null && !open) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Align(alignment: Alignment.centerLeft, child: Pill(p.addLabel!, icon: Icons.add_rounded, onTap: () => _write(p)))),
      if (_aside case (final int at, final String id) when at == p.id && widget.asides[id] != null) _asideBox(widget.asides[id]!, look),
    ]);
    return Row(key: p.id == widget.target && p.id != 0 ? _target : null, crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 48, child: p.put == null || p.addLabel != null ? null : _number(p, look, open)),
      const SizedBox(width: 6),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          b?.boxed ?? false ? _boxed(look, text) : text,
          if (written.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: written)),
        ]),
      ),
    ]);
  }

  Widget _boxed(Look look, Widget child) => Container(padding: const EdgeInsets.symmetric(horizontal: 14), color: look.some.withValues(alpha: .45), child: child);

  Widget _number(Passage p, Look look, bool on) {
    final n = p.number, head = p.block?.kind == BlockKind.heading;
    return Semantics(
      button: true,
      label: '${p.name}, write a note',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(left: 4, top: head ? 14 : 0),
        child: Material(
          color: on ? look.fill : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => on ? _done() : _write(p),
            child: SizedBox(
              height: 42,
              child: Center(
                child: n == null
                    ? Icon(Icons.add_rounded, size: 18, color: on ? Colors.white : look.quiet.withValues(alpha: .6))
                    : FittedBox(fit: BoxFit.scaleDown, child: Text(n, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: on ? Colors.white : look.accent))),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _words(Passage p, Block b, Look look, SelectionRegistrar? here) {
    final ark = widget.ark, size = ark.letters, usual = TextStyle(fontFamily: ark.face, fontSize: size, height: ark.spacing, color: look.ink, letterSpacing: 0);
    if (b.kind == BlockKind.picture) return Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: p.picture);
    final (style, room) = switch (b.kind) {
      BlockKind.heading => (usual.copyWith(fontSize: size * 1.55, height: 1.25, fontWeight: FontWeight.w700), const EdgeInsets.only(top: 14, bottom: 10)),
      BlockKind.subheading => (usual.copyWith(fontSize: size * 1.12, height: 1.3, fontWeight: FontWeight.w700, color: look.accent), const EdgeInsets.only(top: 18, bottom: 6)),
      BlockKind.small => (usual.copyWith(fontSize: size * .86, color: look.quiet), const EdgeInsets.only(top: 6, bottom: 4)),
      BlockKind.question => (usual.copyWith(fontSize: size * .84, color: look.quiet), const EdgeInsets.only(top: 14, bottom: 2)),
      BlockKind.caption => (usual.copyWith(fontSize: size * .84, color: look.quiet), const EdgeInsets.only(bottom: 14)),
      BlockKind.item => (usual, const EdgeInsets.fromLTRB(16, 4, 0, 6)),
      _ => (p.id == 0 ? usual.copyWith(fontStyle: FontStyle.italic) : usual, const EdgeInsets.only(top: 6, bottom: 9)),
    };
    return Padding(
      padding: room,
      child: MarkedText(
        key: _text(p),
        registrar: p.put?.block == null ? null : here,
        onMark: (m) => _tapped(p, m),
        block: b,
        style: style,
        marks: p.marks,
        count: ark.counting.count,
        onLink: (l) {
          // A scripture opens in the floating box; the page's own copy of the
          // verse stands in while the Bible isn't here.
          final cite = l.startsWith('citation') && ark.bible != null ? ark.cites(widget.asides[l] ?? '').firstOrNull : null;
          if (cite != null) return Go.of(context).cite(cite);
          setState(() => _aside = _aside == (p.id, l) ? null : (p.id, l));
        },
      ),
    );
  }

  Widget _asideBox(String text, Look look) {
    final ark = widget.ark, v = ark.cites(text).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        colour: look.soft,
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: TextStyle(fontFamily: ark.face, fontSize: ark.letters * .92, height: 1.45, color: look.ink)),
          Row(children: [
            if (v != null) TextButton(onPressed: () => Go.of(context).verse(v.book, v.chapter, v.first), child: const Text('Open in the Bible')),
            const Spacer(),
            IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded, size: 20), onPressed: () => setState(() => _aside = null)),
          ]),
        ]),
      ),
    );
  }

  Widget _bars(Passage p, Look look) => Semantics(
        label: holds(0, p.marks.length),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: LayoutBuilder(builder: (context, box) {
            final unit = box.maxWidth / p.bars;
            return SizedBox(
              height: 14,
              child: Stack(children: [
                Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(color: look.some, borderRadius: BorderRadius.circular(7)))),
                for (final m in p.marks) Positioned(left: m.start * unit, width: ((m.end < 0 ? p.bars : m.end + 1) - m.start) * unit, top: 0, bottom: 0, child: DecoratedBox(decoration: BoxDecoration(color: look.dot(m.colour), borderRadius: BorderRadius.circular(7)))),
              ]),
            );
          }),
        ),
      );
}
