import 'dart:math';

import 'package:flutter/material.dart';

import 'ark.dart';

import 'look.dart';
import 'motion.dart';
import 'parts.dart';
import 'rich.dart' show Part;

/// What the second half of the window is for.
enum Half { reads, writes }

/// Two things beside each other: what's read on the left, what's written on
/// the right. One half is the tab that's open, the other ([SecondHalf]) has pages of
/// its own.
class Twins extends InheritedWidget {
  const Twins({super.key, required this.roomy, required this.second, required this.open, required super.child});

  /// The window is wide enough for it.
  final bool roomy;

  /// What the second half is for, while it's there.
  final Half? second;
  final ValueChanged<Half> open;
  bool get on => roomy && second != null;
  static Twins? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Twins>();
  static bool now(BuildContext context) => context.getInheritedWidgetOfExactType<Twins>()?.on ?? false;
  @override
  bool updateShouldNotify(Twins old) => old.roomy != roomy || old.second != second;
}

/// On a page: opens the other half beside it. Nothing where there's no room,
/// or where it's there already.
class BesideButton extends StatelessWidget {
  const BesideButton(this.half, {super.key});
  final Half half;
  @override
  Widget build(BuildContext context) {
    final t = Twins.of(context);
    if (t == null || !t.roomy || t.second != null) return const SizedBox.shrink();
    return IconButton(tooltip: half == Half.reads ? 'Read beside it' : 'Write beside it', icon: Icon(half == Half.reads ? Icons.menu_book_outlined : Icons.edit_note_rounded, size: half == Half.reads ? 22 : 26), onPressed: () => t.open(half));
  }
}

/// The two halves and the line between them, which can be dragged.
class Halves extends StatefulWidget {
  const Halves({super.key, required this.ark, required this.second, required this.main, required this.pane});
  final Ark ark;
  final Half? second;

  /// The very same ones each time: what's open in them stays.
  final Widget main;
  final Widget? pane;

  static const line = 14.0, least = 300.0;

  /// The two are at least this wide together.
  static const room = least * 2 + line;
  @override
  State<Halves> createState() => _HalvesState();
}

class _HalvesState extends State<Halves> with SingleTickerProviderStateMixin {
  late double _share = widget.ark.choice<num>('halves', .5).toDouble();

  /// Where the line is while it's dragged: the pages only follow when it's let
  /// go of, as laying both out at every picture is too much for a tablet.
  double? _at;
  late final _come = AnimationController(vsync: this, duration: const Duration(milliseconds: 260), value: widget.pane == null ? 0 : 1);

  @override
  void didUpdateWidget(Halves old) {
    super.didUpdateWidget(old);
    if ((old.pane == null) != (widget.pane == null)) widget.pane == null || still(context) ? _come.value = widget.pane == null ? 0 : 1 : _come.forward(from: 0);
  }

  @override
  void dispose() {
    _come.dispose();
    super.dispose();
  }

  /// As if its half were the window, so that it looks as on a narrow one.
  Widget _half(BuildContext context, double width, bool first, bool on, Widget child) {
    final m = MediaQuery.of(context);
    return MediaQuery(
      data: !on ? m : m.copyWith(size: Size(width, m.size.height), padding: first ? m.padding.copyWith(right: 0) : m.padding.copyWith(left: 0), viewPadding: first ? m.viewPadding.copyWith(right: 0) : m.viewPadding.copyWith(left: 0)),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth, on = widget.pane != null && wide >= Halves.room, free = wide - Halves.line, look = Look.of(context);
        double within(double v) => v.clamp(min(Halves.least, free / 2), max(free - Halves.least, free / 2));
        final left = on ? within(free * _share).roundToDouble() : wide, line = _at ?? left, mainFirst = widget.second != Half.reads;
        final right = wide - left - Halves.line;
        Widget place(bool first, Widget child, Key key, {bool away = false}) => Positioned(
              key: key,
              left: first || !on ? 0 : left + Halves.line,
              width: !on ? wide : first ? left : right,
              top: 0,
              bottom: 0,
              child: _half(context, first ? left : right, first, on, child),
            );
        return Stack(children: [
          place(mainFirst, widget.main, const ValueKey('main half')),
          if (widget.pane case final p?)
            // On a window that's too narrow now it waits, with what was written in it.
            place(!mainFirst, Offstage(offstage: !on, child: TickerMode(enabled: on, child: FadeTransition(opacity: _come.drive(CurveTween(curve: Curves.easeOut)), child: p))), const ValueKey('second half')),
          if (on)
            Positioned(
              left: line - 5,
              width: Halves.line + 10,
              top: 0,
              bottom: 0,
              child: Semantics(
                label: 'The line between the two halves',
                slider: true,
                onIncrease: () => _keep((_share + .1).clamp(.2, .8)),
                onDecrease: () => _keep((_share - .1).clamp(.2, .8)),
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeColumn,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onDoubleTap: () => _keep(.5),
                    onHorizontalDragStart: (_) => setState(() => _at = left),
                    onHorizontalDragUpdate: (d) => setState(() => _at = within(_at! + d.delta.dx)),
                    onHorizontalDragEnd: (_) => _keep(_at! / free),
                    onHorizontalDragCancel: () => _at == null ? null : setState(() => _at = null),
                    child: Center(
                      child: AnimatedContainer(
                        duration: takes(context, 140),
                        width: _at == null ? 5 : 7,
                        height: _at == null ? 54 : 96,
                        decoration: BoxDecoration(color: _at == null ? look.much : look.accent, borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]);
      });

  void _keep(double share) {
    setState(() {
      _share = share;
      _at = null;
    });
    widget.ark.chooseQuietly('halves', (share * 1000).round() / 1000);
  }
}

/// The second half: a small bar with where to start, and its own pages.
class SecondHalf extends StatelessWidget {
  const SecondHalf({super.key, required this.nav, required this.half, required this.at, required this.onAt, required this.onNew, required this.onClose, required this.start});
  final GlobalKey<NavigatorState> nav;
  final Half half;

  /// Which of the first pages: the Bible or the library.
  final ValueNotifier<int> at;
  final ValueChanged<int> onAt;
  final VoidCallback onNew, onClose;
  final Widget Function(int at) start;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return ColoredBox(
      color: look.page,
      child: Column(children: [
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 6, 0),
            child: Row(children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: half == Half.reads
                      ? ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 280),
                          child: ValueListenableBuilder(valueListenable: at, builder: (context, now, _) => Segments(all: const [(0, 'Bible', Icons.menu_book_outlined), (1, 'Library', Icons.auto_stories_outlined)], chosen: now, onPick: onAt)),
                        )
                      : Row(children: [
                          Flexible(child: Pill('Notes', icon: Icons.sticky_note_2_outlined, onTap: () => onAt(0))),
                          const SizedBox(width: 8),
                          Flexible(child: Pill('New study', icon: Icons.add_rounded, onTap: onNew)),
                        ]),
                ),
              ),
              IconButton(tooltip: 'Close this half', icon: const Icon(Icons.close_rounded), onPressed: onClose),
            ]),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: HeroMode(
              enabled: false,
              child: NotificationListener<NavigationNotification>(
                // Going back is told apart by the window, not by each half.
                onNotification: (_) => true,
                child: Navigator(key: nav, onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => ValueListenableBuilder(valueListenable: at, builder: (context, now, _) => start(now)))),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// The study that's open in the other half, if there is one: puts something in
/// it where it's being written.
final besideStudies = <State, bool Function(Part)>{};

/// Puts [p] there. False if none is open.
bool putBeside(BuildContext context, Part p) {
  if (!Twins.now(context)) return false;
  for (final MapEntry(key: s, value: put) in besideStudies.entries.toList().reversed) {
    if (s.mounted && (ModalRoute.of(s.context)?.isCurrent ?? false) && TickerMode.valuesOf(s.context).enabled) return put(p);
  }
  return false;
}
