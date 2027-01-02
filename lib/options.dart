import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'bubble.dart' show noteName;
import 'finder.dart' show placeNote;
import 'go.dart';
import 'history.dart';
import 'jw/place.dart' show isOwnPlace, publicationName;
import 'look.dart';
import 'motion.dart';
import 'out/share.dart';
import 'parts.dart';
import 'reader/quote.dart';
import 'rich.dart' show NotePart, Pin, Placed, ScrollPart;
import 'scripture.dart';
import 'study.dart';
import 'talk.dart';
import 'writing.dart';

/// Menus for a mouse; the pictures of the pages turn it on as well.
bool deskMenus = Platform.isWindows;

/// One thing that can be done, in a menu.
class Opt {
  const Opt(this.icon, this.name, this.act, {this.grave = false, this.on = false});
  final IconData? icon;
  final String name;
  final FutureOr<void> Function() act;

  /// It takes something away.
  final bool grave;

  /// What's chosen now.
  final bool on;
}

/// The colours, in a row of the menu.
class OptColours {
  const OptColours(this.chosen, this.onPick, {this.none = true});
  final int chosen;
  final bool none;
  final FutureOr<void> Function(int) onPick;
}

/// Ark's one menu, where [at] is on the screen. In [all] are [Opt]s and
/// [OptColours]; null draws a line between two groups.
Future<void> showOptions(BuildContext context, Offset at, List<Object?> all, {String? title, bool under = false}) async {
  if (all.isEmpty) return;
  final act = await Navigator.of(context, rootNavigator: true).push(_Options(Theme.of(context), at, all, title, under, takes(context, 150)));
  await act?.call();
}

class _Options extends PopupRoute<FutureOr<void> Function()> {
  // On a phone the keyboard stays, for the note that's being written.
  _Options(this.look, this.at, this.all, this.title, this.under, this.time) : super(requestFocus: deskMenus);
  final ThemeData look;
  final Offset at;
  final List<Object?> all;
  final String? title;

  /// Under a button: beside its edge if it doesn't fit, never across.
  final bool under;
  final Duration time;
  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String get barrierLabel => 'Close';
  @override
  Duration get transitionDuration => time;

  @override
  Widget buildPage(BuildContext context, Animation<double> a, Animation<double> b) {
    final room = MediaQuery.sizeOf(context), eased = CurvedAnimation(parent: a, curve: Curves.easeOutCubic), nav = navigator!, box = nav.context.findRenderObject(), at = box is RenderBox ? box.globalToLocal(this.at) : this.at;
    return Theme(
      data: look,
      child: Listener(
        // Another right click beside it closes it as well.
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => e.buttons == kSecondaryMouseButton && isCurrent ? nav.pop() : null,
        child: CustomSingleChildLayout(
          delegate: _Near(at, under, MediaQuery.viewPaddingOf(context) + MediaQuery.viewInsetsOf(context)),
          child: FadeTransition(
            opacity: eased,
            child: ScaleTransition(
              scale: Tween(begin: .9, end: 1.0).animate(eased),
              alignment: Alignment(at.dx > room.width * .6 ? 1 : -1, at.dy > room.height * .6 ? 1 : -1),
              child: MenuCard(title: title, all: all, onPick: (f) => nav.pop(f)),
            ),
          ),
        ),
      ),
    );
  }
}

class _Near extends SingleChildLayoutDelegate {
  _Near(this.at, this.under, this.off);
  final Offset at;
  final bool under;
  final EdgeInsets off;
  static const edge = 8.0;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(maxWidth: max(0, min(300, c.maxWidth - edge * 2)), maxHeight: max(0, c.maxHeight - off.vertical - edge * 2));
  @override
  Offset getPositionForChild(Size s, Size box) {
    final low = s.height - off.bottom - edge, down = at.dy + box.height <= low;
    final x = under || at.dx + box.width <= s.width - edge ? at.dx : at.dx - box.width, y = down ? at.dy : at.dy - box.height;
    return Offset(x.clamp(edge, max(edge, s.width - box.width - edge)), y.clamp(off.top + edge, max(off.top + edge, low - box.height)));
  }

  @override
  bool shouldRelayout(_Near o) => o.at != at || o.off != off;
}

/// How every menu looks: soft paper, a sign before each line, and what takes
/// something away apart, in red.
class MenuCard extends StatelessWidget {
  const MenuCard({super.key, this.title, required this.all, required this.onPick});
  final String? title;
  final List<Object?> all;
  final ValueChanged<FutureOr<void> Function()> onPick;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), red = look.dark ? const Color(0xFFF0A0A0) : const Color(0xFFB3363D), tall = deskMenus ? 40.0 : 48.0;
    return Material(
      color: look.card,
      elevation: 16,
      shadowColor: Colors.black.withValues(alpha: .4),
      surfaceTintColor: Colors.transparent,
      shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: look.line)),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(6),
        child: IntrinsicWidth(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (title case final t? when t.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(12, 7, 12, 6), child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: look.accent))),
            for (final o in all)
              if (o is Opt)
                Semantics(
                  selected: o.on,
                  child: InkWell(
                    onTap: () => onPick(o.act),
                    borderRadius: BorderRadius.circular(14),
                    hoverColor: look.some.withValues(alpha: .8),
                    child: Container(
                      constraints: BoxConstraints(minHeight: tall, minWidth: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Row(children: [
                        if (o.icon != null) Padding(padding: const EdgeInsets.only(right: 12), child: Icon(o.icon, size: 20, color: o.grave ? red : look.accent)),
                        Expanded(child: Text(o.name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: o.grave ? red : look.ink))),
                        if (o.on) Padding(padding: const EdgeInsets.only(left: 12), child: Icon(Icons.check_rounded, size: 19, color: look.accent)),
                      ]),
                    ),
                  ),
                )
              else if (o is OptColours)
                Padding(padding: const EdgeInsets.fromLTRB(7, 3, 7, 5), child: Dots(chosen: o.chosen, none: o.none, size: 22, onPick: (c) => onPick(() => o.onPick(c))))
              else
                Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), color: look.line),
          ]),
        ),
      ),
    );
  }
}

/// A right click on [child], or holding it with a finger, shows what can be
/// done with it.
class Held extends StatelessWidget {
  const Held({super.key, required this.all, this.title, this.hold = true, required this.child});

  /// False where holding it already picks it up.
  final bool hold;
  final List<Object?> Function() all;
  final String Function()? title;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    void show(Offset at) => showOptions(context, at, all(), title: title?.call()).ignore();
    return GestureDetector(
      excludeFromSemantics: true,
      onSecondaryTapUp: (d) => show(d.globalPosition),
      child: RawGestureDetector(
        excludeFromSemantics: true,
        gestures: !hold ? const {} : {
          // Only a finger or a pen holds; the mouse has its own button.
          LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
            () => LongPressGestureRecognizer(supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus}),
            (g) => g.onLongPressStart = (d) {
              HapticFeedback.mediumImpact().ignore();
              show(d.globalPosition);
            },
          ),
        },
        child: child,
      ),
    );
  }
}

/// A button that opens the menu under itself.
class OptButton extends StatelessWidget {
  const OptButton({super.key, required this.tooltip, required this.all, this.icon = Icons.more_horiz_rounded, this.size, this.colour, this.compact = false});
  final String tooltip;
  final List<Object?> Function() all;
  final IconData icon;
  final double? size;
  final Color? colour;
  final bool compact;
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        visualDensity: compact ? VisualDensity.compact : null,
        icon: Icon(icon, size: size, color: colour),
        onPressed: () {
          final b = context.findRenderObject()! as RenderBox;
          showOptions(context, b.localToGlobal(b.size.bottomLeft(Offset.zero)), all(), under: true).ignore();
        },
      );
}

/// "More to do", from the three dots.
class More extends StatelessWidget {
  const More(this.all, {super.key});
  final List<(IconData, String, VoidCallback)> all;
  @override
  Widget build(BuildContext context) => OptButton(tooltip: 'More to do', all: () => [for (final (icon, name, act) in all) Opt(icon, name, act, grave: icon == Icons.delete_outline_rounded)]);
}

/// The menu for words that are chosen: copy, paste and so on. Under the mouse
/// a card; over the finger a bar.
class WordMenu extends StatelessWidget {
  const WordMenu(this.at, this.items, {super.key, required this.gone, this.first = const [], this.more = const []});

  /// Puts it away: a tap beside it does.
  final VoidCallback gone;
  final TextSelectionToolbarAnchors at;
  final List<ContextMenuButtonItem> items;
  final List<Opt> first, more;

  static IconData _icon(ContextMenuButtonType t) => switch (t) {
        ContextMenuButtonType.cut => Icons.content_cut_rounded,
        ContextMenuButtonType.copy => Icons.copy_rounded,
        ContextMenuButtonType.paste => Icons.content_paste_rounded,
        ContextMenuButtonType.selectAll => Icons.select_all_rounded,
        ContextMenuButtonType.delete => Icons.backspace_outlined,
        ContextMenuButtonType.share => Icons.ios_share_rounded,
        ContextMenuButtonType.searchWeb => Icons.travel_explore_rounded,
        ContextMenuButtonType.lookUp => Icons.search_rounded,
        _ => Icons.arrow_outward_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final all = [...first, for (final i in items) Opt(_icon(i.type), AdaptiveTextSelectionToolbar.getButtonLabel(context, i), i.onPressed ?? () {}), ...more];
    if (all.isEmpty) return const SizedBox.shrink();
    return TapRegion(
      onTapOutside: (e) {
        // A finger may be on the handles of what's chosen.
        final y = e.position.dy;
        if (deskMenus || y < at.primaryAnchor.dy - 50 || y > (at.secondaryAnchor ?? at.primaryAnchor).dy + 50) WidgetsBinding.instance.addPostFrameCallback((_) => gone());
      },
      child: _card(context, all),
    );
  }

  Widget _card(BuildContext context, List<Opt> all) {
    final off = MediaQuery.paddingOf(context);
    if (deskMenus) {
      return Padding(padding: EdgeInsets.fromLTRB(8, off.top + 8, 8, 8), child: CustomSingleChildLayout(delegate: DesktopTextSelectionToolbarLayoutDelegate(anchor: at.primaryAnchor - Offset(8, off.top + 8)), child: Arrive(child: MenuCard(all: all, onPick: (f) => f()))));
    }
    final look = Look.of(context), up = at.primaryAnchor - Offset(8, off.top + 8 + 10), down = (at.secondaryAnchor ?? at.primaryAnchor) - Offset(8, off.top + 8 - 20);
    return Padding(
      padding: EdgeInsets.fromLTRB(8, off.top + 8, 8, 8),
      child: CustomSingleChildLayout(
        delegate: TextSelectionToolbarLayoutDelegate(anchorAbove: up, anchorBelow: down, fitsAbove: up.dy >= 50),
        child: Arrive(
          child: Material(
            color: look.card,
            elevation: 12,
            shadowColor: Colors.black.withValues(alpha: .4),
            shape: StadiumBorder(side: BorderSide(color: look.line)),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (final o in all) InkWell(onTap: () => o.act(), customBorder: const StadiumBorder(), child: Container(height: 46, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 13), child: Text(o.name, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: look.ink)))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// The same for a field.
Widget wordMenu(BuildContext context, EditableTextState s) => WordMenu(s.contextMenuAnchors, s.contextMenuButtonItems, gone: () => s.mounted ? s.hideToolbar(false) : null);
Widget areaMenu(BuildContext context, SelectableRegionState s) => WordMenu(s.contextMenuAnchors, s.contextMenuButtonItems, gone: () => s.mounted ? s.hideToolbar(false) : null);

Future<void> copyWords(BuildContext context, String words) async {
  await Clipboard.setData(ClipboardData(text: words));
  if (context.mounted) say(context, 'Copied.');
}

Future<void> _bin(BuildContext context, Ark ark, String kind, String id, String what) async {
  final m = ScaffoldMessenger.of(context);
  await ark.delete(kind, id);
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$what deleted.'), duration: const Duration(seconds: 8), persist: false, action: SnackBarAction(label: 'Undo', onPressed: () => ark.restore(kind, id))));
}

void _versions(BuildContext context, Ark ark, String kind, String id) {
  final r = ark.records['$kind/$id'];
  if (r != null) Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Versions(ark: ark, of: r))).ignore();
}

/// What can be done with a note in a list. [changed] hears when something was.
List<Object?> noteOptions(BuildContext context, Ark ark, Note n, {VoidCallback? open, VoidCallback? changed}) {
  final go = Go.of(context);
  Future<void> then(Future<void> f) async {
    await f;
    changed?.call();
  }

  return [
    OptColours(n.colour, (c) => then(ark.saveNote(n.id, colour: c, mark: n.mark)), none: n.mark == null),
    null,
    Opt(Icons.edit_note_rounded, 'Open', open ?? () => go.note(n)),
    if (n.at case final at?)
      Opt(Icons.place_outlined, 'Go to ${n.book != null ? n.place : 'the article'}', () => at.isBible ? go.verse(at.book!, at.chapter ?? 1, n.verse) : at.document == null ? go.publication(at.publication) : go.document(at.publication, at.document!, paragraph: n.paragraph)),
    Opt(Icons.title_rounded, n.title.isEmpty ? 'Give it a title' : 'Rename', () async {
      final to = await askWords(context, 'Title of the note', had: n.title, yes: 'Save');
      if (to != null) await then(ark.saveNote(n.id, title: to));
    }),
    Opt(Icons.tag_rounded, 'Tags', () async {
      var had = {...n.tags};
      await pickTags(context, ark, had, (now) {
        ark.saveNote(n.id, add: now.difference(had), drop: had.difference(now)).ignore();
        had = now;
      });
      changed?.call();
    }),
    Opt(Icons.drive_file_move_outlined, 'Move to another place', () async {
      final to = await placeNote(context, ark, colour: n.colour, about: '${noteName(n)} is at ${n.where}.${n.mark == null || !ark.hasWords(n.mark!) ? '' : ' Its highlight stays there.'}');
      if (to != null) await then(ark.saveNote(n.id, put: to.put, colour: n.mark == null || to.put.mark != null ? null : n.colour));
    }),
    Opt(Icons.copy_rounded, 'Copy the words', () => copyWords(context, [if (n.title.isNotEmpty) n.title, if (n.text.isNotEmpty) n.text].join('\n'))),
    Opt(Icons.ios_share_rounded, 'Print or share', () => shareNote(context, ark, n)),
    Opt(Icons.history_rounded, 'Earlier versions', () => _versions(context, ark, 'note', n.id)),
    null,
    Opt(Icons.delete_outline_rounded, 'Delete', () => then(_bin(context, ark, 'note', n.id, 'Note')), grave: true),
  ];
}

/// A study of its own with the same in it, such as last year's talk to begin
/// this year's with. What was set for giving it goes along.
Future<void> copyStudy(BuildContext context, Ark ark, Leaf p) async {
  final go = Go.of(context), ids = <String, String>{}, all = <Leaf>[];
  // What belongs to it goes along, so that this year's doesn't change last
  // year's: its sticky notes, and the studies inside it.
  void take(Leaf l) {
    if (ids.containsKey(l.id)) return;
    ids[l.id] = Ark.newId();
    all.add(l);
    ark.study.within(l.id).forEach(take);
    for (final x in l.rich.lines) {
      for (final part in [x.part, for (final i in x.pieces) i.part]) {
        final it = part is Placed ? part.part : part, id = switch (it) { Pin(:final id) || ScrollPart(:final id) || NotePart(:final id) => id, _ => null }, to = id == null ? null : ark.study.page(id);
        if (to != null && (it is! ScrollPart && to.sticky || to.under == l.id)) take(to);
      }
    }
  }

  Object? turned(Object? o) => switch (o) {
        final Map<String, Object?> m => {
            for (final e in m.entries)
              e.key: const {'pin', 'scroll', 'inside'}.contains(e.key) && ids.containsKey(e.value)
                  ? ids[e.value]
                  : e.key == 'placed' && e.value is String
                      ? jsonEncode(turned(jsonDecode(e.value! as String)))
                      : turned(e.value),
          },
        final List<Object?> l => [for (final x in l) turned(x)],
        _ => o,
      };
  take(p);
  for (final l in all.reversed) {
    final top = identical(l, p), rich = jsonDecode(l.rich.kept);
    await ark.savePage(ids[l.id]!, title: top && p.title.trim().isNotEmpty ? '${p.title.trim()} (copy)' : l.title, text: l.text, rich: jsonEncode(turned(rich)), section: l.section, under: ids[l.under], sticky: l.sticky ? true : null, colour: l.colour == 0 ? null : l.colour, add: l.tags.toSet());
  }
  final id = ids[p.id]!;
  for (final what in const ['talk points', 'talk long']) {
    if (ark.choice<Object>('$what ${p.id}', '') case final had when had != '') await ark.choose('$what $id', had);
  }
  if (!context.mounted) return;
  go.page(ark.study.page(id), id: id);
  say(context, 'This is the copy.');
}

/// And with a study or sticky note.
List<Object?> leafOptions(BuildContext context, Ark ark, Leaf p, {VoidCallback? open, VoidCallback? changed}) {
  final go = Go.of(context);
  Future<void> then(Future<void> f) async {
    await f;
    changed?.call();
  }

  return [
    if (p.sticky) ...[OptColours(p.colour, (c) => then(ark.savePage(p.id, colour: c))), null],
    Opt(p.sticky ? Icons.push_pin_outlined : Icons.history_edu_rounded, 'Open', open ?? () => go.page(p)),
    if (!p.sticky) Opt(Icons.slideshow_rounded, 'Give the talk', () => giveTalk(context, ark, p)),
    Opt(Icons.title_rounded, p.title.isEmpty ? 'Give it a title' : 'Rename', () async {
      final to = await askWords(context, p.sticky ? 'Title of the sticky note' : 'Title of the study', had: p.title, yes: 'Save');
      if (to != null) await then(ark.savePage(p.id, title: to));
    }),
    Opt(Icons.drive_file_move_outlined, 'Move to a folder', () async {
      final to = await pickFolder(context, ark, p.section);
      if (to != null) await then(ark.savePage(p.id, section: to));
    }),
    Opt(Icons.tag_rounded, 'Tags', () async {
      var had = {...p.tags};
      await pickTags(context, ark, had, (now) {
        ark.savePage(p.id, add: now.difference(had), drop: had.difference(now)).ignore();
        had = now;
      });
      changed?.call();
    }),
    if (!p.sticky) Opt(Icons.file_copy_outlined, 'Make a copy', () => copyStudy(context, ark, p)),
    Opt(Icons.copy_rounded, 'Copy the words', () => copyWords(context, [if (p.title.isNotEmpty) p.title, if (p.plain.isNotEmpty) p.plain].join('\n'))),
    Opt(Icons.ios_share_rounded, 'Print or share', () => shareLeaf(context, ark, p)),
    Opt(Icons.history_rounded, 'Earlier versions', () => _versions(context, ark, 'page', p.id)),
    null,
    Opt(Icons.delete_outline_rounded, 'Delete', () => then(_bin(context, ark, 'page', p.id, p.sticky ? 'Sticky note' : 'Study')), grave: true),
  ];
}

/// And with a publication on the shelf.
List<Object?> pubOptions(BuildContext context, String publication) {
  final name = publicationName(publication), symbol = publication.split('|').first, go = Go.of(context);
  return [
    Opt(Icons.auto_stories_rounded, 'Open', () => go.publication(publication)),
    Opt(Icons.copy_rounded, 'Copy its name', () => copyWords(context, name)),
    if (!isOwnPlace(publication)) Opt(Icons.short_text_rounded, 'Copy its short name', () => copyWords(context, symbol)),
  ];
}

/// With a scripture or a place in a publication, wherever it's written.
List<Object?> citeOptions(BuildContext context, Ark ark, Object c, {VoidCallback? edit}) {
  final go = Go.of(context);
  return [
    Opt(Icons.picture_in_picture_alt_rounded, 'Open', () => go.open(c)),
    if (edit != null) Opt(Icons.edit_location_alt_outlined, 'Edit the reference', edit),
    if (c is Cite) Opt(Icons.menu_book_rounded, 'Open in the Bible', () => go.verse(c.book, c.chapter, c.verses.isEmpty ? null : c.first)),
    if (c is PubCite && c.document != null) Opt(Icons.auto_stories_rounded, 'Open the article', () => go.document(c.publication, c.document!, paragraph: c.first)),
    Opt(Icons.copy_rounded, 'Copy the reference', () => copyWords(context, c is PubCite ? c.name : (c as Cite).name)),
    if (c is Cite && c.verses.isNotEmpty && ark.bible != null) Opt(Icons.format_quote_rounded, 'Copy the words', () {
      final all = ark.bible!.chapter(c.book, c.chapter), v = [for (final k in all.keys) if (c.has(k)) c.said(k, all[k]!).trim()];
      return copyWords(context, '${v.join(' ')} (${c.name})');
    }),
  ];
}

