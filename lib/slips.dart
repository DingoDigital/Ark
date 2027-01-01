import 'package:flutter/material.dart';

import 'ark.dart';
import 'bubble.dart' show noteName;
import 'go.dart';
import 'look.dart';
import 'notes.dart' show StickyText;
import 'parts.dart';
import 'reading.dart';
import 'rich.dart';
import 'study.dart';
import 'writing.dart' show openJot;

/// A note or a sticky note that stands in a study, as it is now.
class _Slip {
  _Slip(Ark ark, this.id) : page = ark.study.page(id) {
    note = page == null ? ark.study.notes.where((n) => n.id == id).firstOrNull : null;
  }
  final String id;
  final Leaf? page;
  late final Note? note;
  bool get there => page != null || note != null;
  int get colour => page?.colour ?? note?.colour ?? 0;
  String get title => page?.title ?? note!.title;
  String get name => page?.name ?? noteName(note!);
  Rich get rich => page?.rich ?? note!.rich.rich;
  IconData get icon => page != null ? Icons.push_pin_rounded : Icons.edit_note_rounded;
  void open(BuildContext context, Ark ark) => page != null ? Go.of(context).sticky(page) : openJot(context, ark, note: note).ignore();
}

Color _paper(Look look, int c) => Color.alphaBlend(look.paper(c), look.card);
Color _edge(Look look, int c) => c == 0 ? look.much : look.dot(c).withValues(alpha: .55);
Color _tab(Look look, int c) => c == 0 ? look.much : look.dot(c);
Color _onTab(Look look, int c) => look.dark && c > 0 ? Colors.black87 : look.ink.withValues(alpha: .85);

/// Only a link to it: its name on its own paper, with a tab in its colour. A
/// tap brings it up.
class PinView extends StatelessWidget {
  const PinView(this.pin, {super.key, required this.size, this.writing = false, this.onLook});
  final Pin pin;
  final double size;

  /// Shows all of it instead.
  final VoidCallback? onLook;

  /// Then the pin of a deleted note stays to be seen, so it can be taken out.
  final bool writing;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), go = Go.maybeOf(context);
    if (go == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: go.ark,
      builder: (context, _) {
        final ark = go.ark, s = _Slip(ark, pin.id);
        final was = ark.records['note/${pin.id}'], kind = was == null ? 'page' : 'note', gone = (was ?? ark.records['page/${pin.id}'])?.gone ?? false, what = was == null ? 'sticky note' : 'note';
        final shut = !gone && was == null && switch (ark.records['page/${pin.id}']) { final r? => ark.hides(r), _ => false };
        if (!s.there && !writing && !shut) return const SizedBox.shrink();
        final name = s.there ? s.name : shut ? 'In a locked folder' : gone ? 'A deleted $what. Tap to bring it back' : 'This $what isn\'t on this device yet', c = s.there ? s.colour : 0;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
          child: Opacity(
            opacity: s.there ? 1 : .55,
            child: Semantics(
              button: true,
              label: !s.there ? name : s.page != null ? 'Sticky note: $name' : 'Note: $name',
              excludeSemantics: onLook == null,
              child: Material(
                color: _paper(look, c),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(size * .55), side: BorderSide(color: _edge(look, c), width: 1.2)),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: s.there ? () => s.open(context, ark) : gone ? () => ark.restore(kind, pin.id) : shut ? () => go.page(null, id: pin.id) : () => say(context, '$name.'),
                  child: IntrinsicHeight(
                    child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      ColoredBox(color: _tab(look, c), child: SizedBox(width: size * 1.55, child: Icon(s.there ? s.icon : shut ? Icons.lock_rounded : Icons.delete_outline_rounded, size: size * .95, color: _onTab(look, c)))),
                      Flexible(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minHeight: size * 1.9),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(size * .5, 2, size * (onLook == null || !s.there ? .7 : .2), 2),
                            child: Align(alignment: Alignment.centerLeft, widthFactor: 1, heightFactor: 1, child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: round, fontSize: size * .88, height: 1.2, fontWeight: FontWeight.w800, color: look.ink))),
                          ),
                        ),
                      ),
                      if (onLook != null && s.there) _Turn('Show what\'s in it', Icons.unfold_more_rounded, size, onLook!),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// From the one look to the other, while writing.
class _Turn extends StatelessWidget {
  const _Turn(this.name, this.icon, this.size, this.onTap);
  final String name;
  final IconData icon;
  final double size;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: name,
        child: InkWell(onTap: onTap, customBorder: const CircleBorder(), child: SizedBox(width: size * 1.9, height: size * 1.9, child: Icon(icon, size: size * 1.05, color: Look.of(context).quiet))),
      );
}

/// Inside a note that's shown: another one in it is only a link, so two that
/// stand in each other don't go on for ever.
class _In extends InheritedWidget {
  const _In({required super.child});
  @override
  bool updateShouldNotify(_In old) => false;
}

/// All of it, right there on its own paper. What can be tapped in it can be
/// tapped here; a tap anywhere else brings the note up.
class NoteCard extends StatelessWidget {
  const NoteCard(this.id, {super.key, required this.style, this.writing = false, this.onLook});
  final String id;
  final TextStyle style;
  final bool writing;

  /// Shows only a link instead.
  final VoidCallback? onLook;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), go = Go.maybeOf(context), size = style.fontSize!;
    if (go == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: go.ark,
      builder: (context, _) {
        final ark = go.ark, s = _Slip(ark, id);
        if (!s.there || context.getInheritedWidgetOfExactType<_In>() != null) return Align(alignment: Alignment.centerLeft, child: PinView(Pin(id), size: size, writing: writing));
        final c = s.colour, rich = s.rich, where = s.note?.at == null ? '' : s.note!.where, bare = rich.lines.every((l) => l.part == null && l.words.trim().isEmpty && l.pieces.every((p) => p.part == null));
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Material(
            color: _paper(look, c),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: _edge(look, c), width: 1.2)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => s.open(context, ark),
              child: Padding(
                padding: EdgeInsets.fromLTRB(size * .8, size * .65, size * .5, size * .8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    DecoratedBox(
                      decoration: ShapeDecoration(color: _tab(look, c), shape: Look.bend(size * .5)),
                      child: SizedBox.square(dimension: size * 1.5, child: Icon(s.icon, size: size * .95, color: _onTab(look, c))),
                    ),
                    // As high with the button as without, so nothing moves when the writing starts.
                    SizedBox(width: size * .6, height: size * 1.9),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (s.title.isNotEmpty) Text(s.title, style: style.copyWith(height: 1.25, fontWeight: FontWeight.w700)),
                        if (where.isNotEmpty || s.title.isEmpty) Text(where.isNotEmpty ? where : s.page != null ? 'Sticky note' : 'Note', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: round, fontSize: size * .76, fontWeight: FontWeight.w700, color: look.ink.withValues(alpha: .7))),
                      ]),
                    ),
                    if (onLook != null) _Turn('Show only a link', Icons.unfold_less_rounded, size, onLook!),
                  ]),
                  if (!bare) ...[
                    SizedBox(height: size * .5),
                    Padding(padding: EdgeInsets.only(right: size * .3), child: _In(child: RichView(rich, style: style.copyWith(fontSize: size * .95), home: id, onTick: s.page == null ? null : (i) => StickyText.tick(ark, s.page!, i)))),
                  ],
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}
