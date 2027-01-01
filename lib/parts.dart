import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'boat.dart';
import 'look.dart';
import 'motion.dart';
import 'options.dart' show wordMenu;

/// Small pieces several screens share.
class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.flush = false});
  final String text;
  final bool flush;
  @override
  Widget build(BuildContext context) => Padding(
        padding: flush ? const EdgeInsets.only(bottom: 8) : const EdgeInsets.fromLTRB(18, 20, 18, 6),
        child: Semantics(header: true, child: Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Look.of(context).quiet))),
      );
}

/// The coloured paper that what's in it lies on.
class On extends InheritedWidget {
  const On({super.key, required this.colour, required super.child});
  final Color colour;

  /// What a small button is filled with here: Ark's own tint on a plain page,
  /// and a lighter shade of the paper on a coloured one.
  static Color fill(BuildContext context, {Color? plain}) {
    final look = Look.of(context), on = context.dependOnInheritedWidgetOfExactType<On>()?.colour;
    return on == null ? plain ?? look.some : look.over(on);
  }

  static Color edge(BuildContext context) {
    final look = Look.of(context);
    return context.dependOnInheritedWidgetOfExactType<On>() == null ? look.much : look.ink.withValues(alpha: .2);
  }

  @override
  bool updateShouldNotify(On old) => old.colour != colour;
}

/// A card. Everything that belongs together lies on one.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.colour, this.onTap, this.onTapAt, this.cut = false});
  final Widget child;
  final EdgeInsets padding;

  /// Told before [onTap], where on the screen the tap was.
  final ValueChanged<Offset>? onTapAt;
  final Color? colour;
  final VoidCallback? onTap;

  /// What's in it runs up to the edge: its corners are cut off. Everything else
  /// stays inside by itself, and cutting costs a pass for each card on screen.
  final bool cut;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), plain = Padding(padding: padding, child: child), inner = colour == null || colour == look.card ? plain : On(colour: colour!, child: plain), shape = Look.bend(look.shape.$1, look.edged && colour == null ? BorderSide(color: look.line) : BorderSide.none);
    final card = Material(
      color: colour ?? look.card,
      clipBehavior: cut ? Clip.antiAlias : Clip.none,
      shape: shape,
      child: onTap == null ? inner : InkWell(customBorder: shape, onTap: onTap, onTapUp: onTapAt == null ? null : (d) => onTapAt!(d.globalPosition), child: inner),
    );
    return onTap == null ? card : Give(child: card);
  }
}

/// Rows that belong together in one card, with a hair of a line between them
/// that starts where the words do.
class Group extends StatelessWidget {
  const Group({super.key, required this.children, this.indent = 18, this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 18)});
  final List<Widget> children;
  final double indent;
  final EdgeInsets margin;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: Panel(
        padding: EdgeInsets.zero,
        cut: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, c) in children.indexed) ...[if (i > 0) Hair(indent: indent), c],
        ]),
      ),
    );
  }
}

class Hair extends StatelessWidget {
  const Hair({super.key, this.indent = 0, this.end = 0});
  final double indent, end;
  @override
  Widget build(BuildContext context) => Container(height: 1, margin: EdgeInsets.only(left: indent, right: end), color: Look.of(context).line.withValues(alpha: .75));
}

/// A small tile in one of the sunset's colours, with what it's about on it.
class Sign extends StatelessWidget {
  const Sign(this.icon, {super.key, this.tone = 0, this.size = 32});
  final IconData icon;
  final int tone;
  final double size;
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: ShapeDecoration(color: Look.of(context).sunset(tone), shape: Look.bend(size * .3)),
        child: SizedBox.square(dimension: size, child: Icon(icon, size: size * .6, color: Colors.white)),
      );
}

/// One line that can be tapped, with an optional second line.
class Line extends StatelessWidget {
  const Line({super.key, required this.title, this.under, this.icon, this.end, this.onTap, this.tone});
  final String title;
  final String? under;
  final IconData? icon;
  final Widget? end;
  final VoidCallback? onTap;

  /// Puts the icon on a [Sign] of this colour.
  final int? tone;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    // With large letters a button gets its own line under the words.
    final large = end is ButtonStyleButton && MediaQuery.textScalerOf(context).scale(10) > 13;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Row(children: [
          if (icon != null) Padding(padding: const EdgeInsets.only(right: 14), child: tone == null ? Icon(icon, size: 23, color: look.accent) : Sign(icon!, tone: tone!)),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 32),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
                if (under != null && under!.isNotEmpty) Text(under!, style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)),
                if (large) end!,
              ]),
            ),
          ),
          if (end != null && !large) end!,
        ]),
      ),
    );
  }
}

/// A few choices in one box, for the main way of looking at something. The
/// light part glides to what's picked.
class Segments<T> extends StatelessWidget {
  const Segments({super.key, required this.all, required this.chosen, required this.onPick});
  final List<(T, String, IconData?)> all;
  final T chosen;
  final ValueChanged<T> onPick;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), large = MediaQuery.textScalerOf(context).scale(10) > 14, at = all.indexWhere((a) => a.$1 == chosen);
    return LayoutBuilder(builder: (context, box) {
      // One size for all of them: the longest decides.
      final style = DefaultTextStyle.of(context).style.merge(const TextStyle(fontFamily: round, fontSize: 14, fontWeight: FontWeight.w800)), room = (box.maxWidth - 8) / all.length - 13;
      var widest = 1.0;
      for (final (_, name, _) in all) {
        final p = TextPainter(text: TextSpan(text: name, style: style), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context), maxLines: 1)..layout();
        widest = max(widest, p.width);
        p.dispose();
      }
      final icons = box.maxWidth / all.length > 104 && !large && widest + 25 <= room, size = 14.0 * min(1.0, room / widest);
      return DecoratedBox(
        decoration: BoxDecoration(color: look.some, borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Stack(children: [
            if (at >= 0)
              Positioned.fill(
                child: RepaintBoundary(
                  child: AnimatedAlign(
                    duration: takes(context, 260),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment(all.length < 2 ? 0 : at / (all.length - 1) * 2 - 1, 0),
                    child: FractionallySizedBox(
                      widthFactor: 1 / all.length,
                      heightFactor: 1,
                      child: DecoratedBox(decoration: BoxDecoration(color: look.dark ? look.much : look.card, borderRadius: BorderRadius.circular(20), boxShadow: look.dark ? null : [BoxShadow(color: Colors.black.withValues(alpha: .1), blurRadius: 5, offset: const Offset(0, 1.5))])),
                    ),
                  ),
                ),
              ),
            Row(children: [
              for (final (v, name, icon) in all)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: v == chosen,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => onPick(v),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 38),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            if (icon != null && icons) Padding(padding: const EdgeInsets.only(right: 7), child: Icon(icon, size: 18, color: v == chosen ? look.accent : look.quiet)),
                            AnimatedDefaultTextStyle(duration: takes(context, 200), style: TextStyle(fontFamily: round, fontSize: size, fontWeight: FontWeight.w800, color: v == chosen ? look.ink : look.quiet), child: Text(name, maxLines: 1)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
      );
    });
  }
}

/// A tag: an outline and a # tell it from the pills that do something.
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.on = false, this.onTap, this.onClose});
  final String text;
  final bool on;
  final VoidCallback? onTap, onClose;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Semantics(
      button: onTap != null,
      selected: on,
      child: AnimatedContainer(
        duration: takes(context, 180),
        curve: Curves.easeOut,
        decoration: BoxDecoration(color: on ? look.fill : look.fill.withValues(alpha: 0), borderRadius: BorderRadius.circular(16), border: Border.all(color: on ? look.fill : On.edge(context), width: 1.3)),
        child: Material(type: MaterialType.transparency, child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.fromLTRB(9, 0, onClose == null ? 10 : 0, 0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 32),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('#', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: on ? Colors.white : look.accent)),
                const SizedBox(width: 3),
                Flexible(child: Text(text, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: on ? Colors.white : look.ink))),
                if (onClose != null)
                  InkResponse(onTap: onClose, radius: 16, child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.close_rounded, size: 14, color: look.quiet, semanticLabel: 'Take off $text'))),
              ]),
            ),
          ),
        )),
      ),
    );
  }
}

/// Asks for a few words, such as a folder's name.
Future<String?> askWords(BuildContext context, String title, {String had = '', String hint = '', required String yes}) => pop<String>(context: context, builder: (_) => _Words(title, had, hint, yes));

class _Words extends StatefulWidget {
  const _Words(this.title, this.had, this.hint, this.yes);
  final String title, had, hint, yes;
  @override
  State<_Words> createState() => _WordsState();
}

class _WordsState extends State<_Words> {
  late final _c = TextEditingController(text: widget.had)..selection = TextSelection(baseOffset: 0, extentOffset: widget.had.length);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _done() => _c.text.trim().isEmpty ? null : Navigator.pop(context, _c.text.trim());

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text(widget.title),
        content: TextField(contextMenuBuilder: wordMenu, controller: _c, autofocus: true, textCapitalization: TextCapitalization.sentences, onSubmitted: (_) => _done(), decoration: InputDecoration(hintText: widget.hint, filled: true, fillColor: Look.of(context).soft, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _done, child: Text(widget.yes)),
        ],
      );
}

/// A small pill that can be chosen.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.less, this.on = false, this.icon, this.onTap, this.onClose});
  final String text;

  /// Said instead where there's no room for all of it. What doesn't fit then
  /// ends in dots: letters made smaller couldn't be read.
  final String? less;
  final bool on;
  final IconData? icon;
  final VoidCallback? onTap, onClose;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), ink = on ? Colors.white : look.ink;
    return Semantics(
      button: onTap != null,
      selected: on,
      child: AnimatedContainer(
        duration: takes(context, 180),
        curve: Curves.easeOut,
        decoration: BoxDecoration(color: on ? look.fill : On.fill(context), borderRadius: BorderRadius.circular(20)),
        child: Material(type: MaterialType.transparency, child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.fromLTRB(icon == null ? 14 : 11, 0, onClose == null ? 14 : 2, 0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 34),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) Padding(padding: const EdgeInsets.only(right: 7), child: Icon(icon, size: 18, color: on ? Colors.white : look.accent)),
                Flexible(child: () {
                  final style = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ink);
                  Widget say(String s) => Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, semanticsLabel: s == text ? null : text, style: style);
                  if (less == null) return say(text);
                  return LayoutBuilder(builder: (context, box) {
                    final all = TextPainter(text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context), maxLines: 1)..layout();
                    final fits = all.width <= box.maxWidth;
                    all.dispose();
                    return say(fits ? text : less!);
                  });
                }()),
                if (onClose != null)
                  InkResponse(onTap: onClose, radius: 16, child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.close_rounded, size: 15, color: look.quiet, semanticLabel: 'Take off $text'))),
              ]),
            ),
          ),
        )),
      ),
    );
  }
}

const colourNames = ['Yellow', 'Green', 'Blue', 'Pink', 'Orange', 'Purple'];

/// The six colours in a row. [none]: also a plain one, as 0.
class Dots extends StatelessWidget {
  const Dots({super.key, required this.chosen, required this.onPick, this.none = false, this.size = 24, this.only});
  final int? chosen;
  final ValueChanged<int> onPick;
  final bool none;
  final double size;
  final List<int>? only;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Wrap(children: [
      for (final c in only ?? [if (none) 0, 1, 2, 3, 4, 5, 6])
        Semantics(
          button: true,
          selected: chosen == c,
          label: c == 0 ? 'No colour' : colourNames[c - 1],
          excludeSemantics: true,
          onTap: () => onPick(c),
          child: InkResponse(
            onTap: () => onPick(c),
            radius: size * .8,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: AnimatedContainer(
                duration: takes(context, 190),
                curve: Curves.easeOutCubic,
                width: size + 6,
                height: size + 6,
                // The chosen one draws in a little, and a ring opens around it.
                padding: EdgeInsets.all(chosen == c ? 4.5 : 3),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 2, color: look.ink.withValues(alpha: chosen == c ? .8 : 0))),
                child: DecoratedBox(
                  decoration: BoxDecoration(color: c == 0 ? look.card : look.dot(c), shape: BoxShape.circle, border: c == 0 ? Border.all(color: look.quiet) : null),
                  child: c == 0 ? Icon(Icons.format_color_reset_rounded, size: size * .55, color: look.quiet) : null,
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// A round search field.
class SearchPill extends StatelessWidget {
  const SearchPill({super.key, required this.hint, this.controller, this.onChanged, this.onTap, this.focus, this.onSubmitted, this.inset = false});
  final String hint;

  /// On a card, where white would be white on white.
  final bool inset;
  final ValueChanged<String>? onSubmitted;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final FocusNode? focus;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), c = controller;
    return Material(
      color: inset ? look.soft : look.card,
      shape: StadiumBorder(side: look.edged && !inset ? BorderSide(color: look.line) : BorderSide.none),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(left: 16, right: 6),
          child: Row(children: [
            Icon(Icons.search_rounded, size: 21, color: look.quiet),
            const SizedBox(width: 10),
            Expanded(
              child: c == null
                  ? Padding(padding: const EdgeInsets.symmetric(vertical: 13), child: Text(hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: look.quiet)))
                  : TextField(contextMenuBuilder: wordMenu, controller: c, focusNode: focus, onChanged: onChanged, onSubmitted: onSubmitted, textInputAction: TextInputAction.search, style: TextStyle(fontSize: 15, color: look.ink), decoration: InputDecoration(border: InputBorder.none, hintText: hint, hintStyle: TextStyle(fontSize: 15, color: look.quiet))),
            ),
            if (c != null && c.text.isNotEmpty)
              IconButton(tooltip: 'Clear', icon: const Icon(Icons.close_rounded, size: 19), onPressed: () {
                c.clear();
                onChanged?.call('');
              }),
          ]),
        ),
      ),
    );
  }
}

/// Keeps long pages readable on a wide window.
class Narrow extends StatelessWidget {
  const Narrow({super.key, required this.children, this.bottom = 24, this.width = 720});
  final List<Widget> children;
  final double bottom, width;
  @override
  Widget build(BuildContext context) => Glide(
        builder: (scroll) => ListView(
          controller: scroll,
          padding: EdgeInsets.only(bottom: bottom + MediaQuery.paddingOf(context).bottom),
          children: [
            Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: width), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children))),
          ],
        ),
      );
}

/// The same with a card of rows that can be very many: only those on the screen
/// are made.
class NarrowRows extends StatelessWidget {
  const NarrowRows({super.key, required this.above, required this.count, required this.row, this.below = const [], this.cards = const [], this.width = 720, this.side = 12});
  final List<Widget> above, below;

  /// Cards of their own, which can be many too.
  final List<Widget> cards;
  final int count;
  final Widget Function(int i) row;
  final double width, side;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final look = Look.of(context), out = max(0.0, (box.maxWidth - width) / 2);
        Widget all(List<Widget> some) => SliverPadding(padding: EdgeInsets.symmetric(horizontal: out), sliver: SliverToBoxAdapter(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: some)));
        return Glide(
          builder: (scroll) => CustomScrollView(controller: scroll, slivers: [
            all(above),
            if (count > 0)
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: out + side),
                sliver: DecoratedSliver(
                  decoration: ShapeDecoration(color: look.card, shape: Look.bend(look.shape.$3, look.edged ? BorderSide(color: look.line) : BorderSide.none)),
                  sliver: SliverPadding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    sliver: SliverList.builder(itemCount: count, itemBuilder: (_, i) => Material(type: MaterialType.transparency, child: row(i))),
                  ),
                ),
              ),
            if (cards.isNotEmpty) SliverPadding(padding: EdgeInsets.symmetric(horizontal: out), sliver: SliverList.builder(itemCount: cards.length, itemBuilder: (_, i) => cards[i])),
            all(below),
            SliverToBoxAdapter(child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom)),
          ]),
        );
      });
}

/// The boat at rest, small, where a page has nothing on it yet.
class Porthole extends StatelessWidget {
  const Porthole({super.key, this.size = 92});
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: RepaintBoundary(child: ClipOval(child: CustomPaint(size: Size.square(size), painter: Boat.at(1)))));
}

/// Nothing here, and what to do about it.
class Empty extends StatelessWidget {
  const Empty(this.text, {super.key, this.icon, this.action, this.onTap});
  final String text;
  final IconData? icon;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Porthole(),
          const SizedBox(height: 16),
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.45, color: look.quiet))),
          if (action != null) Padding(padding: const EdgeInsets.only(top: 16), child: FilledButton(onPressed: onTap, child: Text(action!))),
        ]),
      ),
    );
  }
}

void say(BuildContext context, String text, {String? action, VoidCallback? onAction}) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(
    content: Text(text),
    width: MediaQuery.sizeOf(context).width > 700 ? 520 : null,
    duration: Duration(seconds: action != null || text.length > 70 ? 8 : 4),
    persist: false,
    action: action == null ? null : SnackBarAction(label: action, onPressed: onAction!),
  ));

/// Asks one question. True only if [yes] was tapped. Only for what can't be
/// undone; everything else is done at once, with an Undo.
Future<bool> ask(BuildContext context, String title, String text, {required String yes, String no = 'Cancel'}) async =>
    await pop<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(text, style: const TextStyle(height: 1.45)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(no)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;

const monthNames = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// Today, Yesterday, 12 December, or 12 December 2024 in another year.
String dayName(DateTime d, DateTime now) {
  final l = d.toLocal();
  final days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(l.year, l.month, l.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  return '${l.day} ${monthNames[l.month - 1]}${l.year == now.year ? '' : ' ${l.year}'}';
}

/// "3 notes, 1 highlight".
String holds(int notes, int marks) {
  if (notes + marks == 0) return 'nothing yet';
  return [
    if (notes > 0) '$notes ${notes == 1 ? 'note' : 'notes'}',
    if (marks > 0) '$marks ${marks == 1 ? 'highlight' : 'highlights'}',
  ].join(', ');
}

/// A page whose bar can fold away to the top: [fold] goes from 0 to 1, and
/// what's under it gets the room. Whoever turns it keeps the words where they
/// are (Passages).
class Headed extends StatelessWidget {
  const Headed({super.key, required this.fold, required this.bar, this.under, required this.body});
  final ValueNotifier<double> fold;
  final AppBar bar;

  /// Goes with the bar.
  final Widget? under;
  final Widget body;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: CustomMultiChildLayout(delegate: _HeadFirst(), children: [
        LayoutId(id: 0, child: _Folding(
          fold: fold,
          top: top,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(height: bar.preferredSize.height + top, child: bar),
            if (under != null) SafeArea(top: false, bottom: false, child: under!),
          ]),
        )),
        LayoutId(id: 1, child: MediaQuery.removePadding(context: context, removeTop: true, child: SafeArea(top: false, child: body))),
      ]),
    );
  }
}

/// The bar takes what it wants, the page the rest: nothing, if need be, when
/// the keyboard of a phone on its side leaves less than the bar.
class _HeadFirst extends MultiChildLayoutDelegate {

  @override
  void performLayout(Size size) {
    final h = layoutChild(0, BoxConstraints(minWidth: size.width, maxWidth: size.width, maxHeight: size.height)).height;
    positionChild(0, Offset.zero);
    layoutChild(1, BoxConstraints.tight(Size(size.width, size.height - h)));
    positionChild(1, Offset(0, h));
  }

  @override
  bool shouldRelayout(_HeadFirst old) => false;
}

class _Folding extends SingleChildRenderObjectWidget {
  const _Folding({required this.fold, required this.top, required super.child});
  final ValueNotifier<double> fold;
  final double top;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFolding(fold, top);
  @override
  void updateRenderObject(BuildContext context, _RenderFolding renderObject) => renderObject.set(fold, top);
}

class _RenderFolding extends RenderProxyBox {
  _RenderFolding(this._fold, this._top);
  ValueNotifier<double> _fold;

  /// The clock's room, which stays.
  double _top;
  final _clip = LayerHandle<ClipRectLayer>(), _faded = LayerHandle<OpacityLayer>();

  void set(ValueNotifier<double> fold, double top) {
    if (fold != _fold) {
      if (attached) {
        _fold.removeListener(markNeedsLayout);
        fold.addListener(markNeedsLayout);
      }
      _fold = fold;
      markNeedsLayout();
    }
    if (top == _top) return;
    _top = top;
    markNeedsLayout();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _fold.addListener(markNeedsLayout);
  }

  @override
  void detach() {
    _fold.removeListener(markNeedsLayout);
    super.detach();
  }

  double get _up => child!.size.height - size.height;

  @override
  void performLayout() {
    child!.layout(constraints.copyWith(minHeight: 0, maxHeight: double.infinity), parentUsesSize: true);
    final all = child!.size.height;
    size = constraints.constrain(Size(child!.size.width, all - (all - _top) * _fold.value));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final f = _fold.value;
    if (f == 0 && _up == 0) {
      _clip.layer = null;
      _faded.layer = null;
      return context.paintChild(child!, offset);
    }
    if (f == 1) return;
    _clip.layer = context.pushClipRect(needsCompositing, offset, Offset.zero & size, (c, o) {
      _faded.layer = c.pushOpacity(o.translate(0, -_up), ((1 - f * 1.5).clamp(0, 1) * 255).round(), (c, o) => c.paintChild(child!, o), oldLayer: _faded.layer);
    }, oldLayer: _clip.layer);
  }

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) => transform.translateByDouble(0, -_up, 0, 1);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => _fold.value < .5 && result.addWithPaintOffset(offset: Offset(0, -_up), position: position, hitTest: (r, p) => child!.hitTest(r, position: p));

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) => _fold.value < .5 ? visitor(child!) : null;

  @override
  void dispose() {
    _clip.layer = null;
    _faded.layer = null;
    super.dispose();
  }
}

/// The buttons at the top of a page, together on one slip. On a phone they
/// stand closer, so its name can be read.
class Tops extends StatelessWidget {
  const Tops(this.children, {super.key, this.colour});
  final List<Widget> children;
  final Color? colour;
  @override
  Widget build(BuildContext context) => IconButtonTheme(
        data: IconButtonThemeData(style: MediaQuery.sizeOf(context).width < 480 ? IconButton.styleFrom(minimumSize: const Size(40, 44), padding: EdgeInsets.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap) : null),
        child: Container(
          margin: const EdgeInsets.only(left: 6, right: 12),
          padding: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(color: colour ?? Look.of(context).card, borderRadius: BorderRadius.circular(24), border: Look.of(context).edged ? Border.all(color: Look.of(context).line) : null),
          child: Row(mainAxisSize: MainAxisSize.min, children: children),
        ),
      );
}

/// A word or two that must be readable: smaller where there's little room,
/// not cut off.
class Whole extends StatelessWidget {
  const Whole(this.child, {super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: child);
}

/// The name of one of Ark's main pages.
class Big extends StatelessWidget {
  const Big(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 28, height: 1.1, fontWeight: FontWeight.w800, letterSpacing: -.4, color: Look.of(context).ink));
}
