import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'backing.dart';
import 'bookmarks.dart';
import 'bubble.dart';
import 'jw/place.dart';
import 'mark_bar.dart';
import 'marking.dart';
import 'options.dart';
import 'parts.dart';
import 'reader/article.dart';
import 'reader/quote.dart';
import 'reading.dart';
import 'rich.dart' show Bubble;
import 'scripture.dart';
import 'study.dart';
import 'written.dart';

/// One verse or paragraph, and everything on it.
class Passage {
  const Passage({required this.id, this.block, this.number, this.marks = const [], this.notes = const [], this.elsewhere = const [], this.put, this.name = '', this.addLabel, this.bars = 0, this.onOpen, this.onCopy, this.picture});

  /// The verse or paragraph; 0 is the whole chapter or article.
  final int id;
  final Block? block;
  final String? number;
  final List<Mark> marks;
  final List<Note> notes;

  /// What's written about it in other places: [Note]s, [Leaf]s and [Answer]s.
  final List<Object> elsewhere;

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

/// Words that were chosen, the highlight that was tapped, or neither: then a
/// line was.
typedef Picked = ({Passage on, List<Words> words, Map<int, List<bool>> solid, String text, Rect at, Mark? mark});

/// Choosing words, and what's done with them: a colour, a note, a copy, a
/// bubble. The same on a page and in a floating box.
mixin Picking<T extends StatefulWidget> on State<T> {
  Ark get pickArk;
  Iterable<Passage> get pickAll;

  /// False where Ark can't say which words JW Library would count.
  bool get pickMarks;
  bool get pickOnlyLook => false;

  /// The words of [p] as they're drawn; null while they aren't.
  Worded? wordsOf(Passage p);

  /// A place on the screen, for the bar.
  Rect barAt(Rect r);

  /// Lets go of what the device has chosen.
  void letGo();
  void writeOn(Passage p, [Note? n, Put? put, String? quote]);

  ValueListenable<SelectableRegionSelectionStatus>? _status;
  Picked? picked;

  @override
  void dispose() {
    _status?.removeListener(_choosing);
    super.dispose();
  }

  /// The colours and buttons by what's picked, over a page that scrolls.
  Widget bar(Picked k, Listenable moving, Rect Function() now) => Shuts(onBack: unpick, child: MarkBar(
        key: ValueKey((k.at, k.mark?.id)),
        at: k.at,
        moving: moving,
        now: now,
        colour: k.mark?.colour,
        onColour: k.mark == null && (k.words.isEmpty || !pickMarks) ? null : (c) => colour(k, c),
        onNote: k.on.put == null ? null : () => noteOn(k),
        noted: _noteOf(k) != null,
        onScroll: pickOnlyLook || k.on.put?.place == null ? null : () => toStudy(k),
        carry: pickOnlyLook || k.on.put?.place == null ? null : _bubbleOf(k),
        onCopy: () => copy(k),
        booked: _canBook(k) && markedAt(pickArk, k.on.put!) != null,
        onBook: k.words.isNotEmpty || !_canBook(k) ? null : () => _book(k),
        onOpen: k.words.isEmpty && k.mark == null && k.on.onOpen != null
            ? () {
                unpick();
                k.on.onOpen!();
              }
            : null,
        onRemove: k.mark == null ? null : () => remove(k.mark!),
      ));

  void watch(ValueListenable<SelectableRegionSelectionStatus>? s) {
    if (identical(s, _status)) return;
    _status?.removeListener(_choosing);
    _status = s?..addListener(_choosing);
  }

  void _choosing() {
    if (!mounted) return;
    if (picked != null) setState(() => picked = null);
    if (_status?.value != SelectableRegionSelectionStatus.finalized) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _choose());
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _choose() {
    if (!mounted || _status?.value != SelectableRegionSelectionStatus.finalized) return;
    final words = <Words>[], solid = <int, List<bool>>{}, text = <String>[];
    Passage? first;
    Rect? at;
    for (final p in pickAll) {
      final t = wordsOf(p), c = t?.chosen, r = c == null ? null : t!.place(c.from, c.to);
      if (c == null || r == null) continue;
      first ??= p;
      at = at?.expandToInclude(r) ?? r;
      text.add(p.block!.text.substring(c.from, c.to));
      // Words without a number of their own can only be copied.
      if (p.put?.block == null) continue;
      if (first.put?.block == null) first = p;
      words.add([...p.put!.block!, c.first, c.last]);
      solid[p.id] = t!.count.solid(p.block!.text, skip: p.block!.skip);
    }
    if (first == null) return;
    final box = barAt(at!);
    setState(() => picked = (on: first!, words: words, solid: solid, text: text.join('\n'), at: box, mark: null));
  }

  // What was up when the finger came down: a tap on the same thing puts it
  // away, and a tap elsewhere doesn't leave it behind.
  Picked? wasUp;
  Offset? downAt;
  void later(VoidCallback f) => WidgetsBinding.instance
    ..addPostFrameCallback((_) => mounted ? f() : null)
    ..ensureVisualUpdate();

  void tapped(Passage p, Mark m, [Rect? where]) {
    final had = wasUp?.mark?.id == m.id;
    if (!had) {
      later(() {
        final t = wordsOf(p), s = where == null ? t?.letters(m) : pickArk.counting.count.span(p.block!.text, m.start, m.end, skip: p.block!.skip), r = where ?? (s == null ? null : t!.place(s.$1, s.$2));
        if (r == null) return;
        setState(() => picked = (on: p, words: const [], solid: const {}, text: p.block!.text.substring(s!.$1, s.$2), at: barAt(r), mark: m));
      });
    }
  }

  void line(Passage p, Offset at) {
    final up = wasUp;
    // Beside chosen words, a tap only lets go of them.
    if (up != null && (up.on.id == p.id || up.words.isNotEmpty || up.mark != null)) return;
    later(() => setState(() => picked = (on: p, words: const [], solid: const {}, text: p.block!.text, at: barAt(Rect.fromCenter(center: at, width: 2, height: pickArk.letters * 1.5)), mark: null)));
  }

  void copy(Picked k) {
    final whole = k.words.isEmpty && k.mark == null;
    unpick();
    if (whole && k.on.onCopy != null) return k.on.onCopy!();
    Clipboard.setData(ClipboardData(text: k.text));
    say(context, 'Copied.');
  }

  /// A right click: what's chosen, the highlight under the mouse, or else the
  /// whole verse or paragraph.
  void menu(Passage p, Mark? m, Offset at) {
    final up = wasUp, b = p.block;
    if (b == null || pickOnlyLook) return;
    final count = pickArk.counting.count, s = m == null ? null : count.span(b.text, m.start, m.end, skip: b.skip);
    final k = up != null && up.words.isNotEmpty ? up : (on: p, words: const <Words>[], solid: const <int, List<bool>>{}, text: s == null ? b.text : b.text.substring(s.$1, s.$2), at: Rect.zero, mark: s == null ? null : m);
    final whole = k.words.isEmpty && k.mark == null, all = whole && pickMarks && p.put?.block != null ? count.touched(b.text, 0, b.text.length, skip: b.skip) : null;
    final Picked marked = all == null ? k : (on: p, words: [[...p.put!.block!, all.first, all.last]], solid: {p.id: count.solid(b.text, skip: b.skip)}, text: k.text, at: k.at, mark: null);
    final bible = p.put?.place?.isBible ?? false;
    showOptions(context, at, title: whole ? (bible ? 'The whole verse' : 'The whole paragraph') : k.mark != null ? 'The highlight' : 'The chosen words', [
      if (k.mark != null || marked.words.isNotEmpty && pickMarks) ...[OptColours(k.mark?.colour ?? 0, (c) => colour(marked, c), none: false), null],
      if (p.put != null) Opt(Icons.edit_outlined, _noteOf(k) == null ? 'Write a note' : 'Edit the note', () => noteOn(k)),
      Opt(Icons.copy_rounded, 'Copy', () => copy(k)),
      if (p.put?.place != null) Opt(Icons.bubble_chart_outlined, 'Put it in a study', () => toStudy(k)),
      if (_canBook(k)) Opt(markedAt(pickArk, p.put!) == null ? Icons.bookmark_add_outlined : Icons.bookmark_remove_outlined, markedAt(pickArk, p.put!) != null ? 'Take the bookmark off' : bible ? 'Bookmark this verse' : 'Bookmark this paragraph', () => _book(k)),
      if (bible && (p.elsewhere.isNotEmpty || p.notes.isNotEmpty)) Opt(Icons.manage_search_rounded, 'What I\'ve written about it', () => showWritten(context, pickArk, p.put!.place!, p.id)),
      if (whole && p.onOpen != null) Opt(Icons.open_in_new_rounded, 'Open in JW Library', () => p.onOpen!()),
      if (k.mark != null) ...[null, Opt(Icons.format_color_reset_rounded, 'Take the highlight off', () => remove(k.mark!), grave: true)],
    ]);
  }

  /// JW Library knows no bookmarks in one's own files.
  bool _canBook(Picked k) => !pickOnlyLook && k.on.put?.block != null && k.on.put?.place != null && !isOwnPlace(k.on.put!.place!.publication);
  void _book(Picked k) {
    unpick();
    bookmarkHere(context, pickArk, k.on.put!);
  }

  void unpick() {
    letGo();
    if (mounted) setState(() => picked = null);
  }

  Future<String> colour(Picked k, int c) async {
    final m = k.mark;
    unpick();
    unawaited(HapticFeedback.selectionClick());
    if (m == null) return pickArk.highlight(k.on.put!, k.words, c, solid: k.solid);
    if (m.colour != c) await pickArk.recolour(m.id, c);
    return m.id;
  }

  /// The note on a tapped highlight, as it is now: it may have come after the tap.
  Note? _noteOf(Picked k) => k.mark == null ? null : (pickAll.where((p) => p.id == k.on.id).firstOrNull ?? k.on).notes.where((n) => n.mark == k.mark!.id).firstOrNull;

  Future<void> noteOn(Picked k) async {
    final has = _noteOf(k);
    if (has != null) {
      unpick();
      return writeOn(k.on, has);
    }
    // On a line, or on words this Bible can't mark, it's a note on the verse.
    if (k.mark == null && (k.words.isEmpty || !pickMarks)) {
      unpick();
      return writeOn(k.on);
    }
    final c = k.mark?.colour ?? pickArk.ink, id = await colour(k, c);
    if (mounted) writeOn(k.on, null, k.on.put!.on(id, c), k.text);
  }

  /// The verses or paragraphs that are chosen, as a bubble. Only the place.
  void toStudy(Picked k) {
    final b = _bubbleOf(k);
    unpick();
    putInScroll(context, pickArk, b);
  }

  Bubble _bubbleOf(Picked k) {
    final at = k.on.put!.place!, ids = k.words.isEmpty ? [k.on.id] : [for (final w in k.words) w[1]! as int], one = pickAll.where((p) => p.id == ids.first).firstOrNull;
    final Object to = at.isBible
        ? Cite(at.book!, at.chapter!, [(ids.first, ids.last)], 0, 0)
        // The name of a file of one's own stays on this device.
        : PubCite(at.publication, [isOwnPlace(at.publication) ? 'From a file of mine' : publicationName(at.publication), if (one?.number != null) '¶${one!.number}'].join(' '), document: at.document, first: ids.first, last: ids.last);
    return Bubble(to);
  }

  Future<void> remove(Mark m) async {
    final ark = pickArk;
    unpick();
    await ark.unmark(m.id);
    if (mounted) say(context, 'Highlight taken off.', action: 'Undo', onAction: () => ark.restore('mark', m.id));
  }
}
