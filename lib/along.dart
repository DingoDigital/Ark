import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'look.dart';
import 'motion.dart';
import 'notes.dart';
import 'study.dart';
import 'twin.dart';
import 'writing.dart';

/// A note or study that's taken along: which one, and where its writing was.
class Along {
  const Along(this.id, {required this.isNote, this.cursor, this.folder = '', this.under = '', this.put, this.quote = ''});
  final String id, folder, under, quote;
  final bool isNote;
  final TextSelection? cursor;
  final Put? put;
}

/// The very same editor in a small window over whatever page is open. Made
/// small it's a pill with its name; what was being written stays as it is.
class AlongBox extends StatefulWidget {
  const AlongBox({super.key, required this.ark, required this.what, required this.onDone, required this.onWhole});
  final Ark ark;
  final Along what;
  final VoidCallback onDone;
  final ValueChanged<Widget> onWhole;
  @override
  State<AlongBox> createState() => AlongBoxState();
}

class AlongBoxState extends State<AlongBox> with TickerProviderStateMixin {
  static const _bar = 30.0, _pill = Size(204, 50), _edge = 8.0;

  /// Nothing is the window, 1 the pill.
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
  late final _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 220))..forward();
  late final _move = CurvedAnimation(parent: _c, curve: Curves.easeInOutCubic);

  /// From the corner at the bottom right, so it stays there when the window
  /// changes or the keyboard comes.
  Offset _at = const Offset(_edge, _edge), _rest = const Offset(12, 140);
  late Size? _size = switch (widget.ark.choice<Object?>('along', null)) { [final num w, final num h] => Size(w.toDouble(), h.toDouble()), _ => null };

  // The very same one each time, so a drag draws nothing in it anew.
  late final Widget _editor = Afloat(child: widget.what.isNote ? _note() : _study());

  Ark get ark => widget.ark;
  Note? get _noteNow => ark.study.notes.where((n) => n.id == widget.what.id).firstOrNull;

  Widget _note() {
    final w = widget.what, n = _noteNow;
    return NotePage(ark: ark, id: w.id, note: n, put: n == null ? w.put : null, quote: w.quote, cursor: w.cursor, onDone: widget.onDone, onWhole: widget.onWhole);
  }

  Widget _study() {
    final w = widget.what;
    return PageEditor(
      ark: ark,
      id: w.id,
      page: ark.study.page(w.id),
      folder: w.folder,
      under: w.under,
      cursor: w.cursor,
      onDone: widget.onDone,
      onWhole: (now, id, cursor) => widget.onWhole(PageEditor(ark: ark, page: now, id: id, folder: w.folder, under: w.under, cursor: cursor)),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    _in.dispose();
    super.dispose();
  }

  void _turn(bool small) {
    if (small) FocusManager.instance.primaryFocus?.unfocus();
    still(context) ? _c.value = small ? 1 : 0 : _c.animateTo(small ? 1 : 0);
    HapticFeedback.selectionClick().ignore();
  }

  /// Large again, when it's asked for from somewhere else.
  void show() => _turn(false);

  String get _name => widget.what.isNote ? _noteNow?.title.trim() ?? '' : ark.study.page(widget.what.id)?.name ?? '';

  Rect _rect(BoxConstraints box, Size size, Offset from) {
    final x = max(_edge, box.maxWidth - size.width - _edge), y = max(_edge, box.maxHeight - size.height - _edge);
    return Offset((box.maxWidth - size.width - from.dx).clamp(_edge, x), (box.maxHeight - size.height - from.dy).clamp(_edge, y)) & size;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final look = Look.of(context), media = MediaQuery.of(context), most = Size(max(200, box.maxWidth - 2 * _edge), max(160, box.maxHeight - 2 * _edge));
        final size = Size(min(_size?.width ?? 420, most.width), min(media.viewInsets.bottom > 0 || View.of(context).viewInsets.bottom > 0 ? max(_size?.height ?? 0, box.maxHeight * .7) : _size?.height ?? (box.maxHeight * .52).clamp(300, 480), most.height));
        final open = _rect(box, size, _at), shut = _rect(box, _pill, _rest);
        void drag(Offset by) => setState(() => _at = Offset(box.maxWidth - open.right, box.maxHeight - open.bottom) - by);
        // By its corner at the top left: the other one stays where it is.
        void grow(Offset by) => setState(() => _size = Size((size.width - by.dx).clamp(min(280, most.width), open.right - _edge), (size.height - by.dy).clamp(min(240, most.height), open.bottom - _edge)));
        final window = Column(children: [
          SizedBox(
            height: _bar,
            child: Stack(children: [
              Positioned.fill(
                child: MouseRegion(
                  cursor: SystemMouseCursors.move,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    dragStartBehavior: DragStartBehavior.down,
                    onPanUpdate: (d) => drag(d.delta),
                    onDoubleTap: () => _turn(true),
                    child: Center(child: Container(width: 38, height: 4, decoration: BoxDecoration(color: look.quiet.withValues(alpha: .45), borderRadius: BorderRadius.circular(2)))),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeUpLeftDownRight,
                  child: Tooltip(
                    message: 'Drag to change its size',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      dragStartBehavior: DragStartBehavior.down,
                      onPanUpdate: (d) => grow(d.delta),
                      onPanEnd: (_) => ark.chooseQuietly('along', [size.width.round(), size.height.round()]),
                      child: SizedBox(width: 52, height: _bar, child: Icon(Icons.open_in_full_rounded, size: 14, color: look.quiet)),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 6,
                top: 0,
                child: SizedBox(width: 46, height: _bar, child: IconButton(tooltip: 'Make it small', padding: EdgeInsets.zero, iconSize: 20, icon: const Icon(Icons.keyboard_arrow_down_rounded), onPressed: () => _turn(true))),
              ),
            ]),
          ),
          Expanded(
            child: MediaQuery(
              data: media.copyWith(size: Size(size.width, size.height - _bar), padding: EdgeInsets.zero, viewPadding: EdgeInsets.zero, viewInsets: EdgeInsets.zero),
              child: RepaintBoundary(child: _editor),
            ),
          ),
        ]);
        final pill = InkWell(
          onTap: () => _turn(false),
          child: GestureDetector(
            dragStartBehavior: DragStartBehavior.down,
            onPanUpdate: (d) => setState(() => _rest = Offset(box.maxWidth - shut.right, box.maxHeight - shut.bottom) - d.delta),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
              child: Row(children: [
                Icon(widget.what.isNote ? Icons.edit_note_rounded : Icons.history_edu_rounded, size: 21, color: look.accent),
                const SizedBox(width: 9),
                Expanded(child: ListenableBuilder(listenable: ark, builder: (context, _) => Text(_name.isEmpty ? widget.what.isNote ? 'Your note' : 'Your study' : _name, maxLines: 1, overflow: TextOverflow.ellipsis, textScaler: media.textScaler.clamp(maxScaleFactor: 1.3), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: look.ink)))),
                IconButton(tooltip: 'Close', iconSize: 19, icon: const Icon(Icons.close_rounded), onPressed: widget.onDone),
              ]),
            ),
          ),
        );
        return AnimatedBuilder(
          animation: Listenable.merge([_c, _in]),
          builder: (context, _) {
            final t = _move.value, come = still(context) ? 1.0 : Curves.easeOutCubic.transform(_in.value);
            return Stack(children: [
              Positioned.fromRect(
                rect: Rect.lerp(open, shut, t)!,
                child: Opacity(
                  opacity: come,
                  child: Transform.scale(
                    scale: .94 + .06 * come,
                    child: Material(
                      color: look.card,
                      elevation: 12,
                      shadowColor: Colors.black.withValues(alpha: look.dark ? .7 : .35),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(lerpDouble(22, 25, t)!), side: BorderSide(color: look.much)),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(children: [
                        // It stays as it is while it's small: the cursor, Undo, all of it.
                        Positioned.fill(
                          child: Offstage(
                            offstage: t == 1,
                            child: TickerMode(
                              enabled: t < 1,
                              child: ExcludeFocus(
                                excluding: t == 1,
                                child: IgnorePointer(
                                  ignoring: t > 0,
                                  child: Opacity(opacity: (1 - t * 1.5).clamp(0, 1), child: OverflowBox(alignment: Alignment.topCenter, minWidth: size.width, maxWidth: size.width, minHeight: size.height, maxHeight: size.height, child: window)),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (t > 0) Positioned.fill(child: IgnorePointer(ignoring: t < 1, child: Opacity(opacity: (t * 2 - 1).clamp(0, 1), child: OverflowBox(minWidth: _pill.width, maxWidth: _pill.width, minHeight: _pill.height, maxHeight: _pill.height, child: pill)))),
                      ]),
                    ),
                  ),
                ),
              ),
            ]);
          },
        );
      });
}

/// On an editor: takes it along. Not on one that is.
class AlongButton extends StatelessWidget {
  const AlongButton(this.onTap, {super.key});
  final VoidCallback onTap;
  static const icon = Icons.picture_in_picture_alt_rounded, name = 'Take it along';
  @override
  Widget build(BuildContext context) => Afloat.on(context) ? const SizedBox.shrink() : IconButton(tooltip: name, icon: const Icon(icon, size: 20), onPressed: onTap);
}
