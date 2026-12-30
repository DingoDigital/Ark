import 'package:flutter/material.dart';

import 'look.dart';
import 'motion.dart';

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

/// A rounded card.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.colour, this.onTap, this.onTapAt});
  final Widget child;
  final EdgeInsets padding;

  /// Told before [onTap], where on the screen the tap was.
  final ValueChanged<Offset>? onTapAt;
  final Color? colour;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), inner = Padding(padding: padding, child: child);
    return Material(
      color: colour ?? look.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: look.cardShape, side: look.edged && colour == null ? BorderSide(color: look.line) : BorderSide.none),
      child: onTap == null ? inner : InkWell(onTap: onTap, onTapUp: onTapAt == null ? null : (d) => onTapAt!(d.globalPosition), child: inner),
    );
  }
}

/// One line that can be tapped, with an optional second line.
class Line extends StatelessWidget {
  const Line({super.key, required this.title, this.under, this.icon, this.end, this.onTap});
  final String title;
  final String? under;
  final IconData? icon;
  final Widget? end;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    // With large letters a button gets its own line under the words.
    final large = end is ButtonStyleButton && MediaQuery.textScalerOf(context).scale(10) > 13;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Row(children: [
          if (icon != null) Padding(padding: const EdgeInsets.only(right: 14), child: Icon(icon, size: 23, color: look.accent)),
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

/// A few choices in one box, for the main way of looking at something.
class Segments<T> extends StatelessWidget {
  const Segments({super.key, required this.all, required this.chosen, required this.onPick});
  final List<(T, String, IconData?)> all;
  final T chosen;
  final ValueChanged<T> onPick;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), large = MediaQuery.textScalerOf(context).scale(10) > 14;
    return LayoutBuilder(builder: (context, box) {
      final icons = box.maxWidth / all.length > 104;
      return Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: look.some, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          for (final (v, name, icon) in all)
            Expanded(
              child: Semantics(
                button: true,
                selected: v == chosen,
                child: Material(
                  color: v == chosen ? look.card : Colors.transparent,
                  elevation: v == chosen && !look.dark ? 1 : 0,
                  shadowColor: Colors.black38,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onPick(v),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 38),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (icon != null && icons && !large) Padding(padding: const EdgeInsets.only(right: 7), child: Icon(icon, size: 18, color: v == chosen ? look.accent : look.quiet)),
                          Text(name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: v == chosen ? look.ink : look.quiet)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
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
      child: Material(
        color: on ? look.fill : Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: on ? look.fill : look.much, width: 1.3)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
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
        ),
      ),
    );
  }
}

/// Asks for a few words, such as a folder's name.
Future<String?> askWords(BuildContext context, String title, {String had = '', String hint = '', required String yes}) => showDialog<String>(context: context, builder: (_) => _Words(title, had, hint, yes));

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
        content: TextField(controller: _c, autofocus: true, textCapitalization: TextCapitalization.sentences, onSubmitted: (_) => _done(), decoration: InputDecoration(hintText: widget.hint, filled: true, fillColor: Look.of(context).soft, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _done, child: Text(widget.yes)),
        ],
      );
}

/// A small pill that can be chosen.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.on = false, this.icon, this.onTap, this.onClose});
  final String text;
  final bool on;
  final IconData? icon;
  final VoidCallback? onTap, onClose;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), ink = on ? Colors.white : look.ink;
    return Semantics(
      button: onTap != null,
      selected: on,
      child: Material(
        color: on ? look.fill : look.some,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.fromLTRB(icon == null ? 14 : 11, 0, onClose == null ? 14 : 2, 0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 34),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) Padding(padding: const EdgeInsets.only(right: 7), child: Icon(icon, size: 18, color: on ? Colors.white : look.accent)),
                Flexible(child: Text(text, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ink))),
                if (onClose != null)
                  InkResponse(onTap: onClose, radius: 16, child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.close_rounded, size: 15, color: look.quiet, semanticLabel: 'Take off $text'))),
              ]),
            ),
          ),
        ),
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
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: size,
              height: size,
              margin: const EdgeInsets.all(5),
              decoration: BoxDecoration(color: c == 0 ? look.card : look.dot(c), shape: BoxShape.circle, border: Border.all(width: chosen == c ? 2.5 : 1, color: chosen == c ? look.ink : c == 0 ? look.quiet : Colors.transparent)),
              child: c == 0 && chosen != 0 ? Icon(Icons.format_color_reset_rounded, size: size * .6, color: look.quiet) : null,
            ),
          ),
        ),
    ]);
  }
}

/// A round search field.
class SearchPill extends StatelessWidget {
  const SearchPill({super.key, required this.hint, this.controller, this.onChanged, this.onTap, this.focus});
  final String hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final FocusNode? focus;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), c = controller;
    return Material(
      color: look.card,
      shape: StadiumBorder(side: look.edged ? BorderSide(color: look.line) : BorderSide.none),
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
                  : TextField(controller: c, focusNode: focus, onChanged: onChanged, textInputAction: TextInputAction.search, style: TextStyle(fontSize: 15, color: look.ink), decoration: InputDecoration(border: InputBorder.none, hintText: hint, hintStyle: TextStyle(fontSize: 15, color: look.quiet))),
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
          if (icon != null) Container(width: 64, height: 64, margin: const EdgeInsets.only(bottom: 14), decoration: BoxDecoration(color: look.some, borderRadius: look.tileShape), child: Icon(icon, size: 30, color: look.accent)),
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
    await showDialog<bool>(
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

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// Today, Yesterday, 12 December, or 12 December 2024 in another year.
String dayName(DateTime d, DateTime now) {
  final l = d.toLocal();
  final days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(l.year, l.month, l.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  return '${l.day} ${_months[l.month - 1]}${l.year == now.year ? '' : ' ${l.year}'}';
}

/// "3 notes, 1 highlight".
String holds(int notes, int marks) {
  if (notes + marks == 0) return 'nothing yet';
  return [
    if (notes > 0) '$notes ${notes == 1 ? 'note' : 'notes'}',
    if (marks > 0) '$marks ${marks == 1 ? 'highlight' : 'highlights'}',
  ].join(', ');
}

/// The buttons at the top of a page. On a phone they stand closer, so its name
/// can be read.
class Tops extends StatelessWidget {
  const Tops(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => IconButtonTheme(
        data: IconButtonThemeData(style: MediaQuery.sizeOf(context).width < 480 ? IconButton.styleFrom(minimumSize: const Size(40, 44), padding: EdgeInsets.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap) : null),
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      );
}
