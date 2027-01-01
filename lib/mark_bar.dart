import 'package:flutter/material.dart';

import 'bubble.dart' show Carried;
import 'look.dart';
import 'motion.dart';
import 'parts.dart';
import 'rich.dart' show Bubble;

/// The colours that float by the chosen words, and what else can be done.
class MarkBar extends StatelessWidget {
  const MarkBar({super.key, required this.at, required this.moving, required this.now, this.colour, this.onColour, required this.onNote, this.noted = false, this.carry, required this.onCopy, this.onRemove, this.onOpen, this.onScroll, this.onBook, this.booked = false});

  /// The words, on what scrolls; and where that has come to [now].
  final Rect at;
  final Listenable moving;
  final Rect Function() now;

  /// The highlight's own colour; null for words that aren't marked yet.
  final int? colour;

  /// Null: a line, or words that can't be marked. Then only a note goes there.
  final ValueChanged<int>? onColour;
  final VoidCallback onCopy;
  final VoidCallback? onNote, onRemove, onOpen, onScroll, onBook;

  /// Whether the highlight has a note already: then that one opens.
  final bool noted;

  /// Whether this verse or paragraph has a bookmark.
  final bool booked;

  /// What [onScroll] puts in a study, to drag it there.
  final Bubble? carry;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    Widget button(IconData i, String name, VoidCallback f) => IconButton(tooltip: name, icon: Icon(i, size: 22), onPressed: f);
    return CustomSingleChildLayout(
      delegate: _By(at, moving, now),
      child: Arrive(
        child: Material(
          color: look.card,
          elevation: 6,
          shadowColor: Colors.black.withValues(alpha: .35),
          shape: StadiumBorder(side: BorderSide(color: look.line)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedSize(duration: grows(context, 200), curve: Curves.easeOutCubic, child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (onColour != null) ...[
                  Dots(chosen: colour, onPick: onColour!, size: 28),
                  Container(width: 1, height: 26, margin: const EdgeInsets.symmetric(horizontal: 4), color: look.line),
                ],
                if (onNote != null) TextButton.icon(onPressed: onNote, icon: Icon(noted ? Icons.edit_outlined : Icons.add_rounded, size: noted ? 19 : 21, semanticLabel: noted ? 'Edit the' : 'Add a'), label: const Text('Note')),
                button(Icons.copy_rounded, 'Copy', onCopy),
                if (onScroll != null) Carried(what: carry, onDone: () {}, child: button(Icons.bubble_chart_outlined, 'Put it in a study as a bubble', onScroll!)),
                if (onBook != null) button(booked ? Icons.bookmark_rounded : Icons.bookmark_add_outlined, booked ? 'Take the bookmark off' : 'Bookmark this', onBook!),
                if (onOpen != null) button(Icons.open_in_new_rounded, 'Open in JW Library', onOpen!),
                if (onRemove != null) button(Icons.format_color_reset_rounded, 'Take the highlight off', onRemove!),
              ])),
            ),
          ),
        ),
      ),
    );
  }
}

/// Above the words, or under them near the top; never off the screen.
class _By extends SingleChildLayoutDelegate {
  _By(this.at, this.moving, this.now) : super(relayout: moving);
  final Rect at;
  final Listenable moving;
  final Rect Function() now;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(maxWidth: c.maxWidth - 16, maxHeight: c.maxHeight);

  @override
  Offset getPositionForChild(Size size, Size child) {
    final r = now(), above = r.top - child.height - 10;
    // Under the words there's room left for a phone's own handles.
    final y = above >= 6 ? above : r.bottom + 34;
    double within(double v, double most) => v.clamp(8.0, most < 8 ? 8.0 : most);
    return Offset(within(r.center.dx - child.width / 2, size.width - child.width - 8), within(y, size.height - child.height - 8));
  }

  @override
  bool shouldRelayout(_By old) => old.at != at || old.moving != moving;
}
