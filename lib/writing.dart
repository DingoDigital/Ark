import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' hide Rule, Line, Leaf;

import 'along.dart';
import 'ark.dart';
import 'asked.dart';
import 'awake.dart';
import 'follow.dart';
import 'bubble.dart';
import 'finder.dart';
import 'go.dart';
import 'history.dart';
import 'inside.dart';
import 'jw/place.dart' as jw;
import 'look.dart';
import 'loose.dart';
import 'motion.dart';
import 'options.dart';
import 'out/share.dart';
import 'parts.dart';
import 'pasted.dart';
import 'patterns.dart';
import 'player.dart';
import 'points.dart';
import 'reading.dart';
import 'rich.dart';
import 'scripture.dart';
import 'shut.dart';
import 'spell.dart';
import 'under.dart';
import 'study.dart';
import 'twin.dart';
import 'talk.dart';
import 'wrong.dart';
import 'vault/change.dart' show canonical;

export 'ark.dart' show publicationNameOf, putName;

/// Saves by itself: a moment after the last letter, when Ark goes to the
/// background, and when it's closed.
mixin SavesItself<T extends StatefulWidget> on State<T>, WidgetsBindingObserver {
  Timer? _rest;
  Future<void> _last = Future.value();
  ScaffoldMessengerState? _messenger;
  final saved = ValueNotifier<String>('');

  /// What there is to save now, taken at once; null if nothing changed.
  Future<void> Function()? job();

  /// Set by [job]: takes back that it was saved, so the next one has it too.
  VoidCallback? undo;

  /// It's on the disk, and nothing newer waits.
  void kept() {}

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    openWriters.add(_finish);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  /// Call first in dispose, before the words themselves go.
  void lastSave() {
    WidgetsBinding.instance.removeObserver(this);
    openWriters.remove(_finish);
    typedAt = null;
    _going = true;
    saveNow();
    _rest?.cancel();
    _gone = true;
  }

  bool _gone = false, _going = false;

  void touched() {
    _tell('Saving…');
    typedAt = DateTime.now();
    _rest?.cancel();
    _rest = Timer(const Duration(milliseconds: 1500), saveNow);
  }

  Future<void> _finish() async {
    saveNow();
    await _last;
    if (saved.value == 'Not saved') throw StateError('Not saved');
  }

  void _tell(String s) => _gone ? null : saved.value = s;

  /// Something here isn't on the disk yet.
  bool get busy => _going || saved.value == 'Saving…' || saved.value == 'Not saved';

  /// Said once, when [key] really became two while there was writing. That it
  /// says something else now isn't enough: the same one may be open twice here.
  void bothKept(Ark ark, String key) {
    if (ark.becameTwo.remove(key)) _messenger?.showSnackBar(const SnackBar(content: Text('This was changed on another device too. Both versions are kept.')));
  }

  /// One save at a time, so a new note is only made once.
  void saveNow() {
    _rest?.cancel();
    final now = job(), back = undo;
    if (now == null) {
      if (saved.value == 'Saving…') _tell('Saved');
      return kept();
    }
    _last = _last.then((_) => now()).then((_) {
      // Typed on meanwhile: that's still to be saved.
      if (!_gone && !(_rest?.isActive ?? false)) _tell('Saved');
      kept();
    }, onError: (Object e) {
      back?.call();
      final again = saved.value == 'Not saved';
      _tell('Not saved');
      // A full disk or a scanner that holds the file: that passes by itself.
      if (!_gone) _rest = Timer(const Duration(seconds: 10), saveNow);
      if (!again) _messenger?.showSnackBar(SnackBar(content: Text('This couldn\'t be saved yet. ${plainly(e)} Your words are here, and Ark keeps trying.'), duration: const Duration(seconds: 20)));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.hidden) saveNow();
  }
}

extension on TextEditingController {
  void renew(String now) {
    if (now == text) return;
    final end = now.length;
    value = TextEditingValue(text: now, selection: selection.isValid ? TextSelection(baseOffset: selection.baseOffset.clamp(0, end), extentOffset: selection.extentOffset.clamp(0, end)) : selection);
  }
}

/// Whether what's written is safe, and whether other devices can have it.
class SaveState extends StatelessWidget {
  const SaveState({super.key, required this.saved, required this.ark, this.colour});
  final ValueNotifier<String> saved;
  final Ark ark;
  final Color? colour;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([saved, ark.steps]),
        builder: (context, _) {
          final look = Look.of(context), s = saved.value, waits = s == 'Saved' && ark.syncing && ark.offline, c = colour ?? look.quiet, said = s.isEmpty ? 'Saves by itself' : waits ? 'Saved... waiting for connection' : s;
          return Semantics(
            liveRegion: true,
            label: said,
            excludeSemantics: true,
            child: LayoutBuilder(builder: (context, box) => Row(mainAxisSize: MainAxisSize.min, children: [
              Swap(child: Icon(key: ValueKey(s == 'Saved' ? '$waits' : s), s == 'Not saved' ? Icons.error_outline_rounded : waits ? Icons.cloud_off_rounded : s == 'Saved' ? Icons.check_circle_outline_rounded : s.isEmpty ? Icons.edit_outlined : Icons.sync_rounded, size: 16, color: c)),
              // No room for the word: the sign says it.
              if (box.maxWidth > 80) const SizedBox(width: 6),
              if (box.maxWidth > 80) Flexible(child: Text(said, maxLines: 2, style: TextStyle(fontFamily: round, fontSize: 13, height: 1.2, fontWeight: FontWeight.w600, color: c))),
            ])),
          );
        },
      );
}

/// The formatted words being written, and whether they differ from what's kept.
class Sheet {
  Sheet(Rich rich, {bool reading = false, this.home = '', this.onPicture}) : reading = ValueNotifier(reading) {
    final make = home.isEmpty ? QuillController.new : PageControl.new;
    control = make(
      document: Document.fromJson(rich.ops),
      selection: const TextSelection.collapsed(offset: 0),
      config: QuillControllerConfig(
        // ignore: experimental_member_use
        clipboardConfig: QuillClipboardConfig(
            // Ark brings things in itself (pasted.dart).
            // ignore: experimental_member_use
            enableExternalRichPaste: false,
            // ignore: experimental_member_use
            onClipboardPaste: () => paste(control, parts: home.isNotEmpty),
            onImagePaste: onPicture == null
            ? null
            : (bytes) async {
                await onPicture!(bytes);
                return null;
              }),
      ),
    );
    control.addListener(() => _rich = _kept = null);
    _listen();
    _start = _now;
  }
  void _listen() => _news = control.document.changes.listen((c) {
        touched = true;
        _pause?.cancel();
        _pause = Timer(const Duration(milliseconds: 300), () => quiet.value++);
        _correct(c);
        onChange?.call();
      });

  /// Other words from now on, such as those of another device. Nothing was
  /// typed for it, and the cursor stays about where it was.
  void renew(Rich r) {
    final s = control.selection;
    _news.cancel();
    control.document = Document.fromJson(r.ops);
    _listen();
    final end = control.document.length - 1;
    control.updateSelection(TextSelection(baseOffset: s.baseOffset.clamp(0, end), extentOffset: s.extentOffset.clamp(0, end)), ChangeSource.silent);
    settled();
    quiet.value++;
  }

  /// Not saved after all.
  void Function() get undo {
    final was = _start;
    return () {
      _start = was;
      touched = true;
    };
  }
  late final QuillController control;

  /// The study this is, and what to do with a picture that's pasted.
  final String home;
  final Future<void> Function(Uint8List bytes)? onPicture;
  final focus = FocusNode(), scroll = ScrollController(), editor = GlobalKey<EditorState>();

  /// Only read for now; the buttons are there, but start the writing first.
  final ValueNotifier<bool> reading;

  /// The colour of the note it's in; null for a study.
  final colour = ValueNotifier<int?>(null);
  VoidCallback? onChange;

  /// Whether it's kept, for the sign beside the buttons.
  final saved = ValueNotifier('');

  /// Where the note belongs, as it's said on top of its page.
  final where = ValueNotifier('');

  /// The height of what stands between the words and the keyboard.
  double under = 0;

  /// A word with a red line was pressed: what's said about it comes instead of
  /// the editor's own menu.
  bool spelling = false;

  /// The reference that was clicked with the right button: the menu is about it, whatever is chosen.
  ({TextSelection at, Object to})? pointed;
  late StreamSubscription<void> _news;
  late String _start;

  // Going through all of a long note for every letter is what made typing slow:
  // it's done once, when somebody asks, and nobody asks while letters come.
  Rich? _rich;
  String? _kept;
  Rich get rich => _rich ??= Rich.ops(control.document.toDelta().toJson());
  String get _now => _kept ??= rich.kept;

  /// Something was typed or formatted since the last save.
  bool touched = false;
  bool get changed => touched && _now != _start;
  void settled() {
    _start = _now;
    touched = false;
  }

  /// Goes up a moment after the last letter: for what's worked out from the
  /// words.
  final quiet = ValueNotifier(0);
  Timer? _pause;

  /// Puts plain mistakes right, if that's on.
  Speller? words;
  final _leave = <String>{};
  (int, String)? _fixed;
  void _correct(DocChange c) {
    final w = words;
    if (w == null || !w.fixSpelling && !w.fixGrammar || c.source != ChangeSource.local) return;
    final ops = c.change.toList(), last = ops.lastOrNull;
    if (ops.length > 2 || last == null || !last.isInsert || last.data is! String || !RegExp(r'^[ .,;:!?\n]$').hasMatch(last.data! as String)) return;
    final at = ops.length == 2 ? ops.first.length ?? 0 : 0, found = control.document.queryChild(at), line = found.node;
    if (line is! QuillLine) return;
    final text = line.toPlainText(), fix = w.fix(text, found.offset);
    if (fix == null) return;
    final from = at - found.offset + fix.from, was = text.substring(fix.from, fix.to);
    // Put back by hand: then it was meant.
    if (_fixed == (from, was)) _leave.add(was);
    if (_leave.contains(was)) return;
    _fixed = (from, was);
    final cursor = control.selection.extentOffset;
    control.replaceText(from, was.length, fix.put, TextSelection.collapsed(offset: cursor + fix.put.length - was.length));
  }

  /// The cursor goes to where the finger or the mouse was, else to the end.
  void aim(Offset? at) {
    final e = editor.currentState?.renderEditor, end = control.document.length - 1;
    control.updateSelection(TextSelection.collapsed(offset: at == null || e == null ? end : e.getPositionForOffset(at).offset.clamp(0, end)), ChangeSource.local);
    focus.requestFocus();
  }

  void put(Rich r) {
    final d = Document.fromJson(r.ops).toDelta();
    control.replaceText(0, control.document.length - 1, '', const TextSelection.collapsed(offset: 0));
    control.compose(d, const TextSelection.collapsed(offset: 0), ChangeSource.local);
  }

  /// Other words in the place of all of these, in one step back.
  void instead(Rich r) {
    final to = Document.fromJson(r.ops).toDelta()..delete(control.document.length);
    control.compose(to, const TextSelection.collapsed(offset: 0), ChangeSource.local);
  }

  /// The buttons can be on their way out a moment longer than the note: what
  /// they look at stays until they're gone too.
  int _held = 0;
  bool _done = false;
  void hold() => _held++;
  void let() {
    if (--_held == 0 && _done) _free();
  }

  void dispose() {
    _news.cancel();
    _pause?.cancel();
    _done = true;
    if (_held == 0) _free();
  }

  void _free() {
    quiet.dispose();
    control.dispose();
    focus.dispose();
    scroll.dispose();
    reading.dispose();
    colour.dispose();
    saved.dispose();
    where.dispose();
  }
}

/// Whether the buttons are under the words. On a phone they are unless it was
/// chosen otherwise: right over the keyboard, and the page keeps its height.
bool toolsUnder(BuildContext context, Ark ark) {
  if (ark.toolsBelow case final chosen?) return chosen;
  // Half of a window is no phone.
  return MediaQuery.sizeOf(context).shortestSide < 600 && (!Twins.now(context) || MediaQuery.sizeOf(context).height < 600);
}

/// Room after the last line of a page that's written on: a little air, no more,
/// so it ends where its words end.
const airBelow = 44.0;

/// Room under a note between verses while it's written, so the page can go up.
double roomBelow(double view) => (view * .45).clamp(60, 420);

/// Puts the cursor in a title where it was tapped. False if [at] is elsewhere.
bool aimAtTitle(GlobalKey field, TextEditingController words, FocusNode focus, Offset? at) {
  final box = field.currentContext?.findRenderObject();
  if (at == null || box is! RenderBox || !(box.localToGlobal(Offset.zero) & box.size).contains(at)) return false;
  RenderEditable? found;
  void look(RenderObject o) => o is RenderEditable ? found = o : o.visitChildren(look);
  look(box);
  if (found != null) words.selection = TextSelection.collapsed(offset: found!.getPositionForPoint(at).offset);
  focus.requestFocus();
  return true;
}

/// Lines up letter for letter with [RichView], so going from reading to
/// writing moves nothing.
class SheetField extends StatefulWidget {
  const SheetField({super.key, required this.ark, required this.sheet, required this.style, this.hint = '', this.autofocus = false, this.minHeight = 0});
  final Ark ark;
  final Sheet sheet;
  final TextStyle style;
  final String hint;
  final bool autofocus;
  final double minHeight;
  @override
  State<SheetField> createState() => _SheetFieldState();
}

class _SheetFieldState extends State<SheetField> with WidgetsBindingObserver {
  Sheet get sheet => widget.sheet;
  int _at = -1, _long = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    _long = sheet.control.document.length;
    sheet.control.addListener(_moved);
    sheet.words = widget.ark.words;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    sheet.control.removeListener(_moved);
    super.dispose();
  }

  void _moved() {
    final long = sheet.control.document.length, typed = long != _long;
    _long = long;
    if (_at == (_at = sheet.control.selection.extentOffset)) return;
    _show(typed: typed);
  }

  Rect? get _caret {
    final e = mounted ? sheet.editor.currentState?.renderEditor : null;
    if (e == null || !e.attached || !e.hasSize || !sheet.focus.hasFocus) return null;
    return e.getLocalRectForCaret(TextPosition(offset: sheet.control.selection.extentOffset.clamp(0, sheet.control.document.length - 1)));
  }

  /// How far the page went since it was last laid out: the phone can say more
  /// than once in a frame how high the keyboard is.
  double _ahead = 0;

  /// What stands between the page and the keyboard, as it was laid out last.
  double _between = 0;
  double get _taken {
    final v = View.of(context);
    return max(v.viewInsets.bottom, v.viewPadding.bottom) / v.devicePixelRatio;
  }

  double get _tall => View.of(context).physicalSize.height / View.of(context).devicePixelRatio;

  /// Where the page ends on the screen.
  double? get _low => switch (mounted ? Scrollable.maybeOf(context)?.context.findRenderObject() : null) {
        final RenderBox b when b.attached && b.hasSize => b.localToGlobal(Offset(0, b.size.height)).dy,
        _ => null,
      };
  void _measure() => switch (_low) { final e? => _between = max(sheet.under, _tall - _taken - e), null => null };

  /// The keyboard comes up a little with each frame. The page goes with it in
  /// that same frame, from when it would cover the cursor and never before:
  /// so the cursor stays put, or rides up on the keyboard, and never jumps.
  @override
  void didChangeMetrics() {
    final r = _caret, at = Scrollable.maybeOf(context)?.position, e = sheet.editor.currentState?.renderEditor;
    if (r == null || e == null || at == null || !at.hasPixels) return;
    if (View.of(context).viewInsets.bottom > 0) {
      final over = e.localToGlobal(r.bottomLeft).dy + 26 - _ahead - (_tall - _taken - _between);
      if (over > 0) {
        at.correctPixels(at.pixels + over);
        _ahead += over;
      }
    }
    // Only this moves the page while the keyboard moves: two that each find
    // their own right place make it shake.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ahead = 0;
      if (!mounted) return;
      _measure();
      final r = _caret, edge = _low;
      if (r != null && edge != null && (sheet.editor.currentState?.renderEditor.localToGlobal(r.bottomLeft).dy ?? 0) + 8 > edge) _show(still: true);
    });
  }

  /// Scrolls the page just as far as the cursor needs, and usually not at all.
  /// While something's [typed] the page goes up under it: the line being
  /// written keeps some room below, however long the text gets.
  void _show({bool typed = false, bool still = false}) => WidgetsBinding.instance.addPostFrameCallback((_) {
        final r = _caret, e = sheet.editor.currentState?.renderEditor;
        if (r == null || e == null) return;
        final view = typed ? Scrollable.maybeOf(context)?.position.viewportDimension ?? 0 : 0.0;
        e.showOnScreen(rect: Rect.fromLTRB(0, r.top - 6, 1, r.bottom + max(14, min(150, view * .3))), duration: Duration(milliseconds: still ? 0 : typed ? 160 : 90), curve: Curves.easeOutCubic);
      });

  @override
  Widget build(BuildContext context) {
    // Said out loud: in the editor it wouldn't come from the theme.
    final style = widget.style.copyWith(leadingDistribution: TextLeadingDistribution.even), hint = widget.hint, autofocus = widget.autofocus, minHeight = widget.minHeight;
    final look = Look.of(context), size = style.fontSize!;
    const none = HorizontalSpacing(0, 0), flat = VerticalSpacing(0, 0);
    DefaultTextBlockStyle block(TextStyle s, [VerticalSpacing v = flat, BoxDecoration? d]) => DefaultTextBlockStyle(s, none, v, flat, d);
    DefaultTextBlockStyle head(int n) => block(style.copyWith(fontSize: headSize(n, size), fontWeight: FontWeight.w700, height: 1.3), VerticalSpacing(headRoom(n).top, headRoom(n).bottom));
    HorizontalSpacing room(Block b, BuildContext _, int _, LeadingBlockNumberPointWidth _) {
      final a = b.style.attributes, more = size * ((a['indent']?.value as int?) ?? 0);
      return HorizontalSpacing(a.containsKey('blockquote') ? 15 : more + (a.containsKey('list') ? size * 1.5 : 0), 0);
    }

    final written = Underlined(ark: widget.ark, sheet: sheet, child: QuillEditor(
      controller: sheet.control,
      focusNode: sheet.focus,
      scrollController: sheet.scroll,
      config: QuillEditorConfig(
        customShortcuts: const {SingleActivator(LogicalKeyboardKey.keyK, control: true): _Link()},
        customActions: {_Link: CallbackAction<_Link>(onInvoke: (_) => putLink(context, sheet))},
        editorKey: sheet.editor,
        scrollable: false,
        autoFocus: autofocus,
        placeholder: hint,
        minHeight: minHeight,
        onTapOutsideEnabled: false,
        textSpanBuilder: citedSpan,
        // ignore: experimental_member_use
        customLeadingBlockBuilder: (node, c) {
          if (node is! QuillLine || c.attribute.key != 'list') return null;
          final deep = (c.attrs['indent']?.value as int?) ?? 0;
          return Padding(
            padding: EdgeInsets.only(left: size * deep),
            child: ListSign(c.attribute.value, number: c.attribute.value == 'ordered' ? numberOf(node) : 1, deep: deep, style: style, id: (sheet, node.documentOffset), onTick: Ask.isAsk(c.attribute.value) ? () => sheet.control.formatText(node.documentOffset, 0, ListAttribute(ticked(c.attribute.value))) : c.lineSize == null || c.enabled == false ? null : () => c.onCheckboxTap(!c.value)),
          );
        },
        // The menu's own place is gone by the time one of these is done.
        contextMenuBuilder: (_, s) {
          if (sheet.spelling) {
            WidgetsBinding.instance.addPostFrameCallback((_) => s.mounted ? s.hideToolbar(false) : null);
            return const SizedBox.shrink();
          }
          // On a reference the menu is about that one.
          final chosen = sheet.control.selection, on = chosen.isValid ? refOn(widget.ark, sheet.control.document.toPlainText(), (chosen.start + chosen.end) ~/ 2) : null;
          final ref = sheet.pointed ?? (on != null && chosen.start >= on.at.start && chosen.end <= on.at.end ? on : null);
          return WordMenu(s.contextMenuAnchors, [
          // Without anything chosen there's nothing to cut or copy.
          for (final i in s.contextMenuButtonItems) if (!sheet.control.selection.isCollapsed || (i.type != ContextMenuButtonType.cut && i.type != ContextMenuButtonType.copy)) i,
        ], gone: () => s.mounted ? s.hideToolbar(false) : null, first: [
            if (ref != null) Opt(Icons.picture_in_picture_alt_rounded, 'Open', () {
              s.hideToolbar();
              Go.of(context).open(ref.to);
            }),
          ], more: [
          if (ref != null)
            Opt(Icons.edit_location_alt_outlined, 'Edit the reference', () {
              s.hideToolbar();
              editRef(context, sheet, ref.at.start, ref.at.end - ref.at.start, ref.to);
            }),
          if (ref == null && !sheet.control.selection.isCollapsed) Opt(Icons.link_rounded, 'Link a reference', () {
            s.hideToolbar();
            putLink(context, sheet);
          }),
          ]);
        },
        embedBuilders: PartBuilder.all(sheet.home),
        unknownEmbedBuilder: const PartBuilder(''),
        customStyleBuilder: (a) => richStyle(a.key, a.value, look, size) ?? const TextStyle(),
        customStyles: DefaultStyles(
          paragraph: block(style),
          h1: head(1),
          h2: head(2),
          h3: head(3),
          placeHolder: block(style.copyWith(color: look.ink.withValues(alpha: .55))),
          lists: DefaultListBlockStyle(style, none, flat, flat, null, null, indentWidthBuilder: room, numberPointWidthBuilder: (_, _) => size * 1.5),
          leading: block(style.copyWith(color: look.accent, fontWeight: FontWeight.w700)),
          quote: block(style, flat, BoxDecoration(border: Border(left: BorderSide(width: 3, color: look.much)))),
          indent: block(style),
          align: block(style),
          link: TextStyle(color: look.accent),
          sizeSmall: TextStyle(fontSize: size * .82),
          sizeLarge: TextStyle(fontSize: size * 1.25),
          sizeHuge: TextStyle(fontSize: size * 1.6),
        ),
      ),
    ));
    // Word by word past the last word: to its end, not to the top of the page.
    final typed = Actions(
      actions: {
        ExtendSelectionToNextWordBoundaryIntent: _ToTheEnd<ExtendSelectionToNextWordBoundaryIntent>(sheet.control),
        ExtendSelectionToNextWordBoundaryOrCaretLocationIntent: _ToTheEnd<ExtendSelectionToNextWordBoundaryOrCaretLocationIntent>(sheet.control),
        DeleteToNextWordBoundaryIntent: _ToTheEnd<DeleteToNextWordBoundaryIntent>(sheet.control),
      },
      child: Listener(onPointerDown: _down, onPointerUp: _up, child: written),
    );
    if (sheet.home.isEmpty) return typed;
    // Where something that's dragged would come to stand.
    return FlowPage(loose: (sheet.control as PageControl).loose, style: style, home: sheet.home, focus: sheet.focus, child: DragTarget<Object>(
      onWillAcceptWithDetails: (d) => switch (d.data) { final Moving m => identical(m.from, sheet.control), Small() => true, _ => false },
      onMove: (d) => _over(d.offset, d.data),
      onLeave: (_) => _rest(),
      onAcceptWithDetails: (d) {
        final to = _drop;
        _rest();
        if (to == null) return;
        switch (d.data) {
          case final Moving m:
            movePart(sheet.control, m.at(), to);
          // From the half beside this one.
          case final Small p:
            sheet.control.updateSelection(TextSelection.collapsed(offset: to), ChangeSource.local);
            insertBubbles(sheet.control, [p]);
        }
      },
      builder: (context, over, _) => Stack(children: [
        typed,
        if (_line case final Rect r) Positioned.fromRect(rect: r, child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(color: look.accent, borderRadius: BorderRadius.circular(2))))),
      ]),
    ));
  }

  // A word held while nothing was being written yet: the editor marks it but
  // shows no menu, so it's asked for here.
  Offset? _held;
  void _down(PointerDownEvent e) => _held = e.kind != PointerDeviceKind.mouse && !sheet.focus.hasFocus ? e.position : null;
  void _up(PointerUpEvent e) {
    final h = _held;
    _held = null;
    if (h == null || (e.position - h).distance > kTouchSlop) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => WidgetsBinding.instance.addPostFrameCallback((_) {
          // A tap only leaves a cursor.
          if (!mounted || sheet.control.selection.isCollapsed) return;
          sheet.focus.requestFocus();
          WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? sheet.editor.currentState?.showToolbar() : null);
          WidgetsBinding.instance.ensureVisualUpdate();
        }));
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  int? _drop;
  Rect? _line;
  EdgeDraggingAutoScroller? _edge;

  void _rest() {
    _edge?.stopAutoScroll();
    if (mounted) setState(() => _drop = _line = null);
  }

  void _over(Offset at, Object what) {
    final e = sheet.editor.currentState?.renderEditor, me = context.findRenderObject();
    if (e == null || !e.attached || me is! RenderBox) return;
    final to = e.getPositionForOffset(at).offset.clamp(0, sheet.control.document.length - 1), caret = e.getLocalRectForCaret(TextPosition(offset: to));
    final top = me.globalToLocal(e.localToGlobal(caret.topLeft));
    if (to != _drop) HapticFeedback.selectionClick();
    setState(() {
      _drop = to;
      _line = what is! Moving || partAt(sheet.control, what.at()) is Small ? Rect.fromLTWH(top.dx - 1.5, top.dy, 3, caret.height) : Rect.fromLTWH(0, top.dy + (caret.height > 60 ? 0 : caret.height), me.size.width, 3);
    });
    final s = Scrollable.maybeOf(context);
    if (s != null) (_edge ??= EdgeDraggingAutoScroller(s, velocityScalar: 24)).startAutoScrollIfNecessary(Rect.fromCenter(center: at, width: 40, height: 90));
  }
}

/// Ctrl+K: the finder, in place of the editor's own box for a web address.
class _Link extends Intent {
  const _Link();
}

/// The editor itself looks for the next word past the last one, finds none and
/// starts again at the top. Everywhere else its own way is right.
class _ToTheEnd<T extends DirectionalTextEditingIntent> extends Action<T> {
  _ToTheEnd(this.c);
  final QuillController c;
  @override
  Object? invoke(T intent) {
    final s = c.selection, text = c.document.toPlainText(), end = text.length - 1;
    if (!intent.forward || !s.isValid || text.substring(s.extentOffset.clamp(0, text.length)).trim().isNotEmpty) return callingAction?.invoke(intent);
    if (intent is DeleteToNextWordBoundaryIntent) {
      if (!s.isCollapsed) return callingAction?.invoke(intent);
      if (s.extentOffset < end) c.replaceText(s.extentOffset, end - s.extentOffset, '', TextSelection.collapsed(offset: s.extentOffset));
      return null;
    }
    final move = intent is ExtendSelectionToNextWordBoundaryIntent && intent.collapseSelection;
    c.updateSelection(TextSelection(baseOffset: move ? end : s.baseOffset, extentOffset: end), ChangeSource.local);
    return null;
  }
}

/// How many numbered lines there are up to this one, at its own depth.
int numberOf(QuillLine line) {
  int deep(QuillLine l) => (l.style.attributes['indent']?.value as int?) ?? 0;
  QuillLine? before(QuillLine l) {
    final p = l.previous ?? (l.parent is Block ? l.parent!.previous : null);
    return switch (p) { final QuillLine q => q, final Block b when b.isNotEmpty => switch (b.last) { final QuillLine q => q, _ => null }, _ => null };
  }

  final own = deep(line);
  var n = 1;
  for (var l = before(line); l != null && l.style.attributes['list']?.value == 'ordered' && deep(l) >= own; l = before(l)) {
    if (deep(l) == own) n++;
  }
  return n;
}

/// The colour a new note starts with: its highlight's, or the one chosen for
/// new ones.
int firstColour(Ark ark, Put? put) => put?.mark != null || (put?.colour ?? 0) > 0 ? put!.colour : ark.choice('note colour', 0);

/// Every formatting button by a name that's kept, in the order they come in.
/// The second list is only in studies.
const _toolNames = <String, (IconData, String)>{
  'big': (Icons.title_rounded, 'Heading'),
  'head': (Icons.text_fields_rounded, 'Smaller heading'),
  'bold': (Icons.format_bold_rounded, 'Bold'),
  'italic': (Icons.format_italic_rounded, 'Italic'),
  'under': (Icons.format_underlined_rounded, 'Underline'),
  'strike': (Icons.format_strikethrough_rounded, 'Strike through'),
  'mark': (Icons.border_color_rounded, 'Highlight'),
  'colour': (Icons.format_color_text_rounded, 'Letter colour'),
  'size': (Icons.format_size_rounded, 'Size and letters'),
  'list': (Icons.format_list_bulleted_rounded, 'List'),
  'numbers': (Icons.format_list_numbered_rounded, 'Numbered list'),
  'todo': (Icons.checklist_rounded, 'To do'),
  'ask': (Icons.question_mark_rounded, 'To look up'),
  'quote': (Icons.format_quote_rounded, 'Quote'),
  'less': (Icons.format_indent_decrease_rounded, 'Less indent'),
  'more': (Icons.format_indent_increase_rounded, 'More indent'),
  'centre': (Icons.format_align_center_rounded, 'Centre'),
  'right': (Icons.format_align_right_rounded, 'To the right'),
  'plain': (Icons.format_clear_rounded, 'Plain again'),
};
const _onlyStudies = {'big', 'strike', 'size', 'less', 'more', 'centre', 'right'};

/// As chosen on this device. One that's new since then comes after the rest.
List<String> toolOrder(Ark? ark) {
  final own = [for (final n in (ark?.choice('tools order', '') ?? '').split(',')) if (_toolNames.containsKey(n)) n];
  return [...own, for (final n in _toolNames.keys) if (!own.contains(n)) n];
}

/// Settings, Notes and writing: which buttons come first.
class ToolOrder extends StatelessWidget {
  const ToolOrder({super.key, required this.ark});
  final Ark ark;
  @override
  Widget build(BuildContext context) => Follow(
        to: ark,
        builder: (context, _) {
          final look = Look.of(context), all = toolOrder(ark);
          return Scaffold(
            appBar: AppBar(title: const Whole(Text('Order of the buttons')), actions: [
              if (ark.choice('tools order', '').isNotEmpty) TextButton(onPressed: () => ark.choose('tools order', ''), child: const Text('As it was')),
              const SizedBox(width: 8),
            ]),
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ReorderableListView(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                  buildDefaultDragHandles: false,
                  header: Padding(padding: const EdgeInsets.fromLTRB(18, 4, 18, 12), child: Text('Drag what you use most to the top. The first ones show without scrolling. Link and add always stay in front.', style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet))),
                  proxyDecorator: (child, _, _) => Material(color: look.some, elevation: 6, shape: Look.bend(18), child: child),
                  onReorderItem: (from, to) {
                    final now = [...all]..removeAt(from);
                    ark.choose('tools order', (now..insert(to, all[from])).join(','));
                  },
                  children: [
                    for (final (i, n) in all.indexed)
                      Line(
                        key: ValueKey(n),
                        icon: _toolNames[n]!.$1,
                        title: _toolNames[n]!.$2,
                        under: _onlyStudies.contains(n) ? 'Only in studies' : null,
                        end: ReorderableDragStartListener(index: i, child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.drag_handle_rounded, color: look.quiet, semanticLabel: 'Move ${_toolNames[n]!.$2}'))),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      );
}

/// The formatting buttons: a slip of the note's own paper that floats over
/// it, as wide as its buttons and never wider than the words. Colours take the
/// buttons' place for as long as one is picked.
class Tools extends StatefulWidget {
  const Tools({super.key, required this.sheet, this.full = false, this.inside = false, this.most = 860, this.adds, this.ark, this.onClose});
  final Sheet sheet;
  final bool full;

  /// On the note's own page, which has all of its colour.
  final bool inside;

  /// As wide as the words get.
  final double most;

  /// Under the words they also say whether it's kept, for [ark], and close it.
  final Ark? ark;
  final VoidCallback? onClose;

  /// What can be put in besides words.
  final List<(IconData, String, VoidCallback)>? adds;
  static const height = 62.0;
  @override
  State<Tools> createState() => _ToolsState();
}

class _ToolsState extends State<Tools> {
  String _open = '';
  QuillController get c => widget.sheet.control;

  // Drawn again only when a button would look different, not for each letter.
  late String _was = _state;
  String get _state => '${widget.sheet.colour.value} ${c.hasUndo} ${c.hasRedo} ${[for (final a in c.getSelectionStyle().attributes.values) '${a.key}=${a.value}']}';
  void _look() {
    if (_was == (_was = _state)) return;
    setState(() {});
  }

  void _hear(Sheet s) {
    s.hold();
    s.control.addListener(_look);
    s.colour.addListener(_look);
  }

  void _drop(Sheet s) {
    s.control.removeListener(_look);
    s.colour.removeListener(_look);
    s.let();
  }

  @override
  void initState() {
    super.initState();
    _was = _state;
    _hear(widget.sheet);
  }

  @override
  void didUpdateWidget(Tools old) {
    super.didUpdateWidget(old);
    if (old.sheet == widget.sheet) return;
    _drop(old.sheet);
    _hear(widget.sheet);
  }

  @override
  void dispose() {
    _drop(widget.sheet);
    super.dispose();
  }

  void _set(Attribute<Object?> a) {
    final on = c.getSelectionStyle().attributes[a.key]?.value == a.value;
    c.formatSelection(on ? Attribute.clone(a, null) : a);
  }

  void _clear() {
    for (final a in c.getSelectionStyle().attributes.values) {
      c.formatSelection(Attribute.clone(a, null));
    }
  }

  /// The paper it lies on: the note's own, a little lighter.
  Color _paper(Look look) => look.over(switch (widget.sheet.colour.value) { null => look.card, final c => widget.inside ? look.wash(c) : look.paper(c) });

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), now = c.getSelectionStyle().attributes, full = widget.full, paper = _paper(look), ark = Go.maybeOf(context)?.ark;
    final ink = look.ink;
    Widget button(IconData icon, String name, VoidCallback? act, {bool on = false, bool strong = false}) => IconButton(
          tooltip: name,
          isSelected: on,
          icon: Icon(icon, size: 21),
          constraints: const BoxConstraints.tightFor(width: 40, height: 40),
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            foregroundColor: strong ? look.accent : ink,
            backgroundColor: on ? look.ink.withValues(alpha: look.dark ? .2 : .12) : Colors.transparent,
            disabledForegroundColor: look.ink.withValues(alpha: .25),
            shape: const CircleBorder(),
          ),
          onPressed: act,
        );
    Widget set(IconData icon, String name, Attribute<Object?> a) => button(icon, name, () => _set(a), on: now[a.key]?.value == a.value);
    Widget opens(IconData icon, String name, String id, {bool on = false}) => button(icon, name, () => setState(() => _open = _open == id ? '' : id), on: on || _open == id);
    final gap = Container(width: 1, height: 20, margin: const EdgeInsets.symmetric(horizontal: 5), color: look.ink.withValues(alpha: .14));
    List<Widget> row() => [
          if (widget.adds != null) opens(Icons.add_circle_outline_rounded, 'Put something in', 'add'),
          ...() {
            final own = ark?.choice('tools order', '').isNotEmpty ?? false, order = toolOrder(ark);
            // The thin lines stand between kinds, as long as those are together.
            return [
              for (final n in order) ...[
                if (!own && (n == 'list' || full && n == 'less')) gap,
                if (full || !_onlyStudies.contains(n))
                  switch (n) {
                    'big' => set(Icons.title_rounded, 'Heading', Attribute.h1),
                    'head' => set(full ? Icons.text_fields_rounded : Icons.title_rounded, full ? 'Smaller heading' : 'Heading', Attribute.h2),
                    'bold' => set(Icons.format_bold_rounded, 'Bold', Attribute.bold),
                    'italic' => set(Icons.format_italic_rounded, 'Italic', Attribute.italic),
                    'under' => set(Icons.format_underlined_rounded, 'Underline', Attribute.underline),
                    'strike' => set(Icons.format_strikethrough_rounded, 'Strike through', Attribute.strikeThrough),
                    'mark' => opens(Icons.border_color_rounded, 'Highlight', 'background', on: now.containsKey('background')),
                    'colour' => opens(Icons.format_color_text_rounded, 'Letter colour', 'color', on: now.containsKey('color')),
                    'size' => opens(Icons.format_size_rounded, 'Size and letters', 'size', on: now.containsKey('size') || now.containsKey('font')),
                    'list' => set(Icons.format_list_bulleted_rounded, 'List', Attribute.ul),
                    'numbers' => set(Icons.format_list_numbered_rounded, 'Numbered list', Attribute.ol),
                    'todo' => set(Icons.checklist_rounded, 'To do', Attribute.unchecked),
                    'ask' => button(Icons.question_mark_rounded, 'To look up', () => _set(Ask.isAsk(now['list']?.value) ? ListAttribute(now['list']!.value as String) : const ListAttribute('ask')), on: Ask.isAsk(now['list']?.value)),
                    'quote' => set(Icons.format_quote_rounded, 'Quote', Attribute.blockQuote),
                    'less' => button(Icons.format_indent_decrease_rounded, 'Less indent', () => c.indentSelection(false)),
                    'more' => button(Icons.format_indent_increase_rounded, 'More indent', () => c.indentSelection(true)),
                    'centre' => set(Icons.format_align_center_rounded, 'Centre', Attribute.centerAlignment),
                    'right' => set(Icons.format_align_right_rounded, 'To the right', Attribute.rightAlignment),
                    _ => button(Icons.format_clear_rounded, 'Plain again', _clear),
                  },
              ],
            ];
          }(),
        ];
    Widget dot(String key, String? hex, Color show, String name) {
      final on = now[key]?.value == hex;
      return Semantics(
        button: true,
        label: name,
        child: InkResponse(
          radius: 20,
          onTap: () => c.formatSelection(Attribute.fromKeyValue(key, hex)),
          child: AnimatedContainer(
            duration: takes(context, 180),
            width: 30,
            height: 30,
            margin: const EdgeInsets.all(5),
            padding: EdgeInsets.all(on ? 3.5 : 2),
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 2, color: look.ink.withValues(alpha: on ? .8 : 0))),
            child: DecoratedBox(decoration: BoxDecoration(color: show, shape: BoxShape.circle, border: hex == null ? Border.all(color: look.quiet) : null), child: hex == null ? Icon(Icons.format_color_reset_rounded, size: 14, color: look.quiet) : null),
          ),
        ),
      );
    }

    Widget pill(Widget child) => Padding(padding: const EdgeInsets.only(right: 6), child: child);
    List<Widget> tray() => switch (_open) {
          'add' => [
              for (final (icon, name, act) in widget.adds ?? const <(IconData, String, VoidCallback)>[])
                pill(Pill(name, icon: icon, onTap: () {
                  setState(() => _open = '');
                  act();
                })),
            ],
          'background' => [dot('background', null, look.card, 'No highlight'), for (final (i, h) in paints.indexed) dot('background', h, look.dot(i + 1), colourNames[i])],
          'color' => [dot('color', null, look.card, 'Usual colour'), for (final (i, h) in inks.indexed) dot('color', h, richStyle('color', h, look, 1)!.color!, const ['Purple', 'Blue', 'Green', 'Rust', 'Rose', 'Grey'][i])],
          _ => [
              for (final (name, v) in const [('Small', 'small'), ('Normal', null), ('Large', 'large'), ('Huge', 'huge')]) pill(Pill(name, on: now['size']?.value == v, onTap: () => c.formatSelection(Attribute.fromKeyValue('size', v)))),
              gap,
              for (final (name, v) in const [('Gentium', serif), ('Noto', sans), ('Nunito', round)]) pill(Pill(name, on: now['font']?.value == v, onTap: () => c.formatSelection(Attribute.fromKeyValue('font', now['font']?.value == v ? null : v)))),
            ],
        };
    final back = _open.isNotEmpty, paperless = paper.withValues(alpha: 0);
    // The ends fade into the paper: more can be scrolled to.
    Widget end(bool left) => Positioned(
          left: left ? 0 : null,
          right: left ? null : 0,
          top: 0,
          bottom: 0,
          width: 12,
          child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: left ? [paper, paperless] : [paperless, paper])))),
        );
    return ExcludeFocus(
      child: SizedBox(
          height: Tools.height,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: widget.most),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: RepaintBoundary(
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: paper, borderRadius: BorderRadius.circular(24), border: Border.all(color: look.ink.withValues(alpha: look.dark ? .12 : .06)), boxShadow: look.lifted),
                    child: SizedBox(
                      height: 46,
                      child: Material(
                          type: MaterialType.transparency,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Flexible(child: Row(mainAxisSize: MainAxisSize.min, children: [
                              if (back)
                                button(Icons.arrow_back_rounded, 'All the buttons', () => setState(() => _open = ''))
                              else if (ark != null)
                                button(Icons.add_link_rounded, 'Link a scripture or publication', () => link(context), strong: true),
                              Flexible(
                                child: Stack(children: [
                                  Morph(
                                    child: SingleChildScrollView(
                                      key: ValueKey(_open),
                                      scrollDirection: Axis.horizontal,
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      child: Row(children: back ? tray() : row()),
                                    ),
                                  ),
                                  end(true),
                                  end(false),
                                ]),
                              ),
                              button(Icons.undo_rounded, 'Undo', c.hasUndo ? c.undo : null),
                              AnimatedSize(duration: grows(context, 200), curve: Curves.easeInOutCubic, child: c.hasRedo ? button(Icons.redo_rounded, 'Redo', c.redo) : const SizedBox(height: 40)),
                              ])),
                              if (widget.ark case final a?) SizedBox(width: 30, child: Center(child: SaveState(saved: widget.sheet.saved, ark: a, colour: look.ink.withValues(alpha: .7)))),
                              if (widget.onClose case final f?) button(Icons.close_rounded, 'Close', f),
                            ]),
                          ),
                        ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ),
    );
  }

  Future<void> link(BuildContext context) => putLink(context, widget.sheet);
}

/// Whether it's kept, at the foot of the page, where the buttons don't say it.
class Foot extends StatelessWidget {
  const Foot({super.key, required this.sheet, required this.ark});
  final Sheet sheet;
  final Ark ark;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 8), child: Center(child: SaveState(saved: sheet.saved, ark: ark)));
}

/// Only there while there's writing to do: it comes and goes softly. [folds]:
/// its room goes too; else that's kept, so the words don't jump when a tap in
/// them starts the writing.
class WhileWriting extends StatelessWidget {
  const WhileWriting({super.key, required this.sheet, required this.child, this.folds = false});
  final Sheet sheet;
  final bool folds;
  final Widget child;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: sheet.reading,
        child: child,
        builder: (context, reading, child) => TweenAnimationBuilder(
          tween: Tween<double>(end: reading ? 0 : 1),
          duration: takes(context, 240),
          curve: Curves.easeInOutCubic,
          child: IgnorePointer(ignoring: reading, child: ExcludeSemantics(excluding: reading, child: child)),
          builder: (context, n, child) => folds
              ? ClipRect(child: Align(alignment: Alignment.topCenter, heightFactor: n, child: Opacity(opacity: n, child: n == 0 ? const SizedBox(height: Tools.height) : child)))
              : Opacity(opacity: n, child: Transform.translate(offset: Offset(0, (n - 1) * 10), child: child)),
        ),
      );
}

/// The buttons under the words, only while there's writing to do.
class ToolsBelow extends StatelessWidget {
  const ToolsBelow({super.key, required this.sheet, required this.child});
  final Sheet sheet;
  final Widget child;
  @override
  Widget build(BuildContext context) => WhileWriting(sheet: sheet, folds: true, child: child);
}

/// Type and pick, right where it is: never a list of everything.
class TypeAhead extends StatefulWidget {
  const TypeAhead({super.key, this.before = const [], this.last, required this.hint, required this.offers, required this.onPick, this.onNew, this.autofocus = false, this.onLeave, this.icon});

  /// What stands on the same line before it, and a last thing to offer.
  final List<Widget> before;
  final Widget? last;
  final String hint;

  /// At most a handful, for what's typed so far.
  final List<(String, Object?)> Function(String typed) offers;
  final void Function(String name, Object? value) onPick;
  final ValueChanged<String>? onNew;
  final bool autofocus;
  final VoidCallback? onLeave;
  final IconData? icon;
  @override
  State<TypeAhead> createState() => _TypeAheadState();
}

class _TypeAheadState extends State<TypeAhead> {
  final _words = TextEditingController(), _focus = FocusNode(), _field = GlobalKey();
  bool _on = false;

  /// As wide as it can get on its line, so it never goes to the next one while
  /// it's typed in.
  double? _room;
  void _measure() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_on) return;
        final all = context.findRenderObject(), f = _field.currentContext?.findRenderObject();
        if (all is! RenderBox || f is! RenderBox || !f.hasSize) return;
        final left = all.size.width - f.localToGlobal(Offset.zero, ancestor: all).dx;
        if (left != _room) setState(() => _room = left);
      });

  @override
  void didUpdateWidget(TypeAhead old) {
    super.didUpdateWidget(old);
    if (old.before.length == widget.before.length) return;
    _room = null;
    _measure();
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!mounted) return;
      setState(() {
        _on = _focus.hasFocus;
        _room = null;
      });
      _measure();
      if (!_focus.hasFocus) widget.onLeave?.call();
    });
  }

  @override
  void dispose() {
    _words.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _pick(String name, Object? v) {
    _words.clear();
    widget.onPick(name, v);
    setState(() {});
    _focus.requestFocus();
  }

  void _enter(String raw) {
    final t = raw.replaceAll(',', '').trim();
    if (t.isEmpty) return _focus.unfocus();
    final all = widget.offers(t), same = all.where((o) => o.$1.toLowerCase() == t.toLowerCase()).firstOrNull;
    if (same != null) return _pick(same.$1, same.$2);
    if (widget.onNew != null) {
      _words.clear();
      widget.onNew!(t);
      setState(() {});
      _focus.requestFocus();
    } else if (all.isNotEmpty) {
      _pick(all.first.$1, all.first.$2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), typed = _words.text.trim(), all = _on ? widget.offers(typed).take(6).toList() : const <(String, Object?)>[];
    final fresh = widget.onNew != null && typed.isNotEmpty && !all.any((o) => o.$1.toLowerCase() == typed.toLowerCase());
    return TapRegion(
      groupId: _focus,
      onTapOutside: (_) => _focus.unfocus(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [...widget.before, Container(
          key: _field,
          constraints: BoxConstraints(maxWidth: (_room ?? 260).clamp(70, 260), minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: _on ? look.accent : On.edge(context))),
          child: IntrinsicWidth(
            child: Row(children: [
              if (widget.icon != null) Padding(padding: const EdgeInsets.only(right: 6), child: Icon(widget.icon, size: 17, color: look.quiet)),
              Expanded(
                child: TextField(contextMenuBuilder: wordMenu, 
                  controller: _words,
                  focusNode: _focus,
                  autofocus: widget.autofocus,
                  groupId: _focus,
                  onChanged: (v) => v.endsWith(',') ? _enter(v) : setState(() {}),
                  onSubmitted: _enter,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: look.ink),
                  decoration: InputDecoration(isDense: true, border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(vertical: 8), hintText: widget.hint, hintStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: look.quiet)),
                ),
              ),
            ]),
          ),
        )]),
        // Under it, so what's typed in stays where it is.
        AnimatedSize(
          duration: grows(context, 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: !_on || (all.isEmpty && !fresh && widget.last == null) ? const SizedBox(width: double.infinity) : Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final (name, v) in all) Pill(name, onTap: () => _pick(name, v)),
              if (fresh) Pill('New: $typed', icon: Icons.add_rounded, onTap: () => _enter(typed)),
              ?widget.last,
            ]),
          ),
        ),
      ]),
    );
  }
}

/// The tags it has, and a place to type another.
class TagLine extends StatelessWidget {
  const TagLine({super.key, required this.ark, required this.tags, required this.onChanged});
  final Ark ark;
  final Set<String> tags;
  final ValueChanged<Set<String>> onChanged;
  @override
  Widget build(BuildContext context) => TypeAhead(
          before: [for (final t in tags) Tag(t, onClose: () => onChanged({...tags}..remove(t)))],
          last: Pill('All tags', icon: Icons.tag_rounded, onTap: () => pickTags(context, ark, tags, onChanged)),
          hint: 'Add a tag',
          offers: (typed) {
            final q = typed.toLowerCase(), all = {...ark.study.tags, for (final r in ark.records.of('tag')) r.id}.where((t) => !tags.contains(t));
            final first = all.where((t) => t.toLowerCase().startsWith(q)), then = all.where((t) => !t.toLowerCase().startsWith(q) && t.toLowerCase().contains(q));
            return [for (final t in [...first, ...then].take(5)) (t, null)];
          },
          onPick: (t, _) => onChanged({...tags, t}),
          onNew: (t) => onChanged({...tags, t}),
        );
}

/// Every tag there is, to put on and take off.
Future<void> pickTags(BuildContext context, Ark ark, Set<String> on, ValueChanged<Set<String>> onChanged) => pop<void>(context: context, builder: (_) => _AllTags(ark, on, onChanged));

class _AllTags extends StatefulWidget {
  const _AllTags(this.ark, this.on, this.onChanged);
  final Ark ark;
  final Set<String> on;
  final ValueChanged<Set<String>> onChanged;
  @override
  State<_AllTags> createState() => _AllTagsState();
}

class _AllTagsState extends State<_AllTags> {
  final _words = TextEditingController();
  late Set<String> _on = {...widget.on};
  late final Set<String> _made = {...widget.on};

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  void _turn(String t) {
    setState(() => _on = _on.contains(t) ? ({..._on}..remove(t)) : {..._on, t});
    widget.onChanged(_on);
  }

  @override
  Widget build(BuildContext context) {
    final typed = _words.text.trim(), q = typed.toLowerCase(), every = {...widget.ark.tagUse.keys, ..._made}.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final all = every.where((t) => t.toLowerCase().contains(q)).toList(), fresh = typed.isNotEmpty && !every.any((t) => t.toLowerCase() == q);
    void make() {
      _made.add(typed);
      _words.clear();
      _on.contains(typed) ? setState(() {}) : _turn(typed);
    }

    return AlertDialog(
      title: const Text('All tags'),
      contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      content: SizedBox(
        width: 460,
        height: 290,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SearchPill(inset: true, hint: 'Find a tag, or type a new one', controller: _words, onChanged: (_) => setState(() {}), onSubmitted: (_) => fresh ? make() : all.length == 1 ? _turn(all.single) : null),
          const SizedBox(height: 14),
          Expanded(
            child: SingleChildScrollView(
              child: Wrap(spacing: 7, runSpacing: 7, children: [
                for (final t in all) Pill(t, on: _on.contains(t), onTap: () => _turn(t)),
                if (fresh) Pill('New: $typed', icon: Icons.add_rounded, onTap: make),
              ]),
            ),
          ),
        ]),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
    );
  }
}

/// The colour of a note behind one button.
class PaletteButton extends StatelessWidget {
  const PaletteButton({super.key, required this.chosen, required this.none, required this.onPick, this.compact = false});
  final int chosen;
  final bool none, compact;
  final ValueChanged<int> onPick;
  @override
  Widget build(BuildContext context) => OptButton(tooltip: 'Colour of the note', icon: Icons.palette_outlined, size: 22, compact: compact, all: () => [OptColours(chosen, onPick, none: none)]);
}

/// Places for what's typed: a verse, a chapter, or an article Ark knows.
List<(String, Object?)> placesFor(Ark ark, String typed) {
  final out = <(String, Object?)>[], q = typed.toLowerCase();
  if (RegExp(r'^\s*(.*?\D)\s*(\d{1,3})(?:\s*:\s*(\d{1,3})(?:\s*[-–,].*)?)?\s*$').firstMatch(typed) case final m?) {
    final c = int.parse(m[2]!), v = m[3] == null ? null : int.parse(m[3]!);
    final meant = bookNamed(m[1]!), name = m[1]!.trim().toLowerCase().replaceAll('.', '').replaceAll(' ', '');
    for (final b in [if (meant != null) books[meant - 1], ...books.where((b) => b.number != meant && b.name.toLowerCase().replaceAll(' ', '').startsWith(name))]) {
      if (c < 1 || c > b.chapters) continue;
      if (v != null && ark.bible != null && !ark.bible!.chapter(b.number, c).containsKey(v)) continue;
      final p = Put(jw.Place.verse(b.number, c), block: v == null ? null : [2, v]);
      out.add((putName(p), p));
    }
  }
  final seen = <int>{};
  for (final (at, title) in [for (final r in ark.reading) (r.at, r.title), for (final t in ark.study.titles.entries) (jw.Place.parse(t.key), t.value)]) {
    if (at.document == null || at.isBible || !'$title ${publicationNameOf(at)}'.toLowerCase().contains(q) || !seen.add(at.document!)) continue;
    out.add((title, Put(at, title: title)));
    if (out.length >= 5) break;
  }
  return [...out.take(5), if (q.isEmpty || 'on its own'.contains(q)) ('On its own', const Put(null))];
}

/// A JW Library note, written in place. Formatting stays in Ark; JW Library
/// gets the plain words (docs/NOTES.md).
class NoteForm extends StatefulWidget {
  const NoteForm({super.key, required this.ark, required this.id, this.note, this.put, this.sheet, this.quote = '', this.tapped, required this.onDone, this.big = false, this.low = false, this.foot = true, this.jot = false, this.onColour, this.cursor, this.onWhole});
  final Ark ark;
  final String id;
  final Note? note;
  final Put? put;

  /// Its words, when the buttons are elsewhere on the screen. The form tidies
  /// it away.
  final Sheet? sheet;

  /// The highlighted words it's about, and where on the screen it was tapped.
  final String quote;
  final Offset? tapped;
  final VoidCallback onDone;

  /// On its own page or pane, not between verses.
  final bool big;

  /// With little height, such as a phone on its side.
  final bool low;

  /// Says itself whether it's kept, and has the button to close it: false
  /// where the buttons under the page do.
  final bool foot;

  /// In a small window of its own, over something else.
  final bool jot;
  final ValueChanged<int>? onColour;

  /// Where the writing goes on.
  final TextSelection? cursor;

  /// Goes on with it on a page of its own. Told what was saved so far, where a
  /// new one goes, and where the cursor was.
  final void Function(Note? now, Put? put, TextSelection cursor)? onWhole;

  static Sheet sheetFor(Ark ark, Note? n, {bool reading = false, Put? put}) => Sheet(n?.rich.rich ?? Rich.plain(''), reading: reading)
    ..colour.value = n?.colour ?? firstColour(ark, put)
    ..saved.value = n == null ? '' : 'Saved'
    ..where.value = put != null ? putName(put) : n?.where ?? 'On its own';
  @override
  State<NoteForm> createState() => NoteFormState();
}

/// What's done from the bar of its page is done here: [delete], [versions],
/// [move], [openPlace], [whole] and [read].
class NoteFormState extends State<NoteForm> with WidgetsBindingObserver, SavesItself, KeepsAwake {
  @override
  Awake get awake => widget.ark.awake;
  late bool _fresh = widget.note == null;
  late final _title = TextEditingController(text: widget.note?.title)..addListener(_typed);
  final _titleFocus = FocusNode(), _titleKey = GlobalKey();
  late final Sheet _sheet = widget.sheet ?? NoteForm.sheetFor(widget.ark, widget.note, put: widget.put);
  late String _hadTitle = (widget.note?.title ?? '').trim(), _hadText = widget.note?.text ?? '';
  late Set<String> _tags = {...?widget.note?.tags}, _hadTags = {...?widget.note?.tags};
  late int _colour = widget.note?.colour ?? firstColour(widget.ark, widget.put), _hadColour = widget.note?.colour ?? widget.put?.colour ?? 0;
  late String? _mark = widget.note?.mark ?? widget.put?.mark;
  late Put? _put = widget.put, _hadPut = widget.put;
  late bool _wasRich = widget.note?.kept != null;
  /// What was known when these words were last looked at. Taken at the start
  /// and not at the first save: what came from another device in between was
  /// never seen here.
  late Map<String, int> _knowing;
  late (String, String, String?) _held;
  late bool _carried;
  late String? _before = widget.note?.before;
  late bool _titled = widget.big || widget.note == null || widget.note!.title.isNotEmpty;
  bool _deleted = false;

  /// The title is only the highlighted words: the quotation stands for it,
  /// until it gets one of its own.
  late bool _echo = widget.note != null && Echo.of(widget.note!.title, widget.quote) == Echo.same;
  void _retitle() {
    setState(() => _titled = !(_echo = false));
    _title.selection = TextSelection(baseOffset: 0, extentOffset: _title.text.length);
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _titleFocus.requestFocus() : null);
  }

  Ark get ark => widget.ark;

  @override
  void initState() {
    super.initState();
    final n = widget.note;
    _knowing = ark.records.seen;
    _held = (n?.title ?? '', n?.text ?? '', n?.kept);
    ark.addListener(kept);
    WidgetsBinding.instance.addPostFrameCallback((_) => kept());
    _carried = n != null && n.rich.changed;
    if (_carried) _before = n!.kept;
    if (n != null) saved.value = 'Saved';
    saved.addListener(() => _sheet.saved.value = saved.value);
    _sheet.colour.value = _colour;
    _sheet.onChange = _typed;
    if ((n != null || widget.cursor != null) && !_sheet.reading.value) _write(widget.tapped, true);
  }

  void _typed() {
    if (_title.text.trim() != _hadTitle || _sheet.touched) touched();
  }

  /// Nothing waits here to be saved, so what's there now can show: it may have
  /// come from another device, or from the same note open elsewhere.
  @override
  void kept() {
    if (!mounted || _deleted || _fresh || busy) return;
    final r = ark.records['note/${widget.id}'];
    if (r == null || r.gone) return;
    bothKept(ark, r.key);
    final now = ('${r['title'] ?? ''}', '${r['text'] ?? ''}', r['rich'] as String?), n = ark.study.notes.where((n) => n.id == widget.id).firstOrNull;
    if (n == null) return;
    _knowing = ark.records.seen;
    final words = now != _held, colour = n.colour != _hadColour && _colour == _hadColour, tags = !setEquals(n.tags.toSet(), _hadTags);
    if (!words && !colour && !tags) return;
    setState(() {
      if (words) {
        _held = now;
        _hadTitle = n.title.trim();
        _hadText = n.text;
        _wasRich = n.kept != null;
        final rich = n.rich;
        _before = (_carried = rich.changed) ? n.kept : n.before;
        _title.renew(n.title);
        _titled |= n.title.isNotEmpty;
        _echo &= Echo.of(n.title, _quote) == Echo.same;
        if (rich.rich.kept != _sheet.rich.kept) {
          _sheet.renew(rich.rich);
        }
      }
      if (colour) _sheet.colour.value = _colour = _hadColour = n.colour;
      if (tags) _tags = {..._hadTags = n.tags.toSet()};
    });
    if (colour) widget.onColour?.call(_colour);
  }

  /// The words stay where they are; the cursor goes to where it was tapped.
  /// [inside]: [tap] is said from the corner of the note, not of the screen.
  void _write([Offset? tap, bool inside = false]) {
    if (_sheet.reading.value) setState(() => _sheet.reading.value = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final at = tap == null || !inside ? tap : (context.findRenderObject()! as RenderBox).localToGlobal(tap);
      if (aimAtTitle(_titleKey, _title, _titleFocus, at)) return;
      _sheet.aim(at);
      final to = widget.cursor, end = _sheet.control.document.length - 1;
      if (at == null && to != null && to.start >= 0) _sheet.control.updateSelection(TextSelection(baseOffset: to.baseOffset.clamp(0, end), extentOffset: to.extentOffset.clamp(0, end)), ChangeSource.local);
    });
  }

  /// Back from there.
  void goOn(TextSelection cursor) {
    if (ark.records['note/${widget.id}'] case final r? when !r.gone) _fresh = false;
    kept();
    final end = _sheet.control.document.length - 1;
    _sheet.control.updateSelection(TextSelection(baseOffset: cursor.baseOffset.clamp(0, end), extentOffset: cursor.extentOffset.clamp(0, end)), ChangeSource.local);
    _sheet.focus.requestFocus();
  }

  /// All that's written is on its way to the disk; done when it's there.
  Future<void> keep() {
    saveNow();
    return _last;
  }

  Put? get putNow => _put;

  /// It went to another place.
  bool get moved => !identical(_put, widget.put);

  @override
  void dispose() {
    lastSave();
    ark.removeListener(kept);
    widget.ark.wrote();
    _title.dispose();
    _titleFocus.dispose();
    _sheet.dispose();
    super.dispose();
  }

  @override
  Future<void> Function()? job() {
    if (_deleted) return null;
    final title = _title.text.trim(), forget = _forget, wrote = _sheet.changed || forget, rich = wrote ? _sheet.rich : null;
    if (_fresh && title.isEmpty && (rich?.text ?? '').isEmpty) return null;
    // Only the look changed: the words stay exactly as JW Library has them.
    final text = rich != null && rich.text != Rich.tidy(_hadText) ? rich.text : null;
    final add = _tags.difference(_hadTags), drop = _hadTags.difference(_tags), moved = !identical(_put, _hadPut);
    if (!_fresh && title == _hadTitle && rich == null && add.isEmpty && drop.isEmpty && _colour == _hadColour && !moved) return null;
    _forget = false;
    final fresh = _fresh, colour = _colour != _hadColour || (moved && widget.note?.mark != null) ? _colour : null, mark = _mark, put = fresh || moved ? _put : null, newTitle = title == _hadTitle ? null : title;
    final keep = _carried && rich != null ? _before : null, knowing = _knowing;
    // Plain words need no second copy, unless there was one to replace.
    final kept = rich == null || (rich.isPlain && !_wasRich) ? null : rich.kept;
    final had = (_fresh, _hadTitle, _hadText, _hadTags, _hadColour, _hadPut, _wasRich, _held), sheet = _sheet.undo;
    undo = () {
      _forget |= forget;
      _fresh = had.$1;
      _hadTitle = had.$2;
      _hadText = had.$3;
      _hadTags = had.$4;
      _hadColour = had.$5;
      _hadPut = had.$6;
      _wasRich = had.$7;
      _held = had.$8;
      if (rich != null && !_gone) sheet();
    };
    _held = (newTitle ?? _held.$1, text ?? _held.$2, kept ?? _held.$3);
    _fresh = false;
    _hadTitle = title;
    _hadText = text ?? _hadText;
    _hadTags = {..._tags};
    _hadColour = _colour;
    _hadPut = _put;
    _wasRich |= kept != null;
    if (rich != null) _sheet.settled();
    return () => ark.saveNote(widget.id, title: newTitle, text: text, rich: kept, before: keep, forget: forget, colour: colour, mark: mark, put: put, add: add, drop: drop, knowing: knowing);
  }

  void _set(VoidCallback f) {
    setState(f);
    touched();
  }

  String get _where => _put == null ? (widget.note?.where ?? 'On its own') : putName(_put!);
  bool get placed => (_put == null ? widget.note?.at : _put!.place) != null;
  bool get _bible => (_put == null ? widget.note?.at : _put!.place)?.isBible ?? false;
  String get openName => _bible ? 'Open in the Bible' : 'Open the article';

  /// To another place: found in the same window as something to link to.
  Future<void> move() async {
    final stays = _mark != null && ark.hasWords(_mark!) ? ' Its highlight stays there.' : '';
    final to = await placeNote(context, ark, colour: _colour, about: placed ? 'It\'s at $_where.$stays' : '');
    if (to == null || !mounted) return;
    _set(() {
      _put = to.put;
      _mark = to.put.mark;
      _quote = to.quote;
      if (_colour == 0 && to.put.mark != null) _sheet.colour.value = _colour = to.put.colour;
      _echo = false;
      _sheet.where.value = _where;
    });
    widget.onColour?.call(_colour);
  }

  /// The highlighted words it's about.
  late String _quote = widget.quote;

  /// A highlight always has a colour, so its note does too.
  bool get plain => _mark == null || !ark.hasWords(_mark!);
  void paint(int c) {
    _set(() => _sheet.colour.value = _colour = c);
    widget.onColour?.call(c);
  }
  void read(bool on) => on ? setState(() => _sheet.reading.value = true) : _write();

  /// Its earlier versions. It closes first: what's brought back is there when
  /// it's opened again.
  Future<void> share() async {
    saveNow();
    await _last;
    final n = mounted ? ark.study.notes.where((n) => n.id == widget.id).firstOrNull : null;
    if (!mounted) return;
    if (n == null) return say(context, 'Nothing is written here yet.');
    await shareNote(context, ark, n);
  }

  Future<void> versions() async {
    final nav = Navigator.of(context);
    saveNow();
    await _last;
    if (!mounted) return;
    final r = ark.records['note/${widget.id}'];
    if (r == null) return say(context, 'Nothing is written here yet.');
    widget.onDone();
    nav.push(MaterialPageRoute<void>(builder: (_) => Versions(ark: ark, of: r))).ignore();
  }

  Future<void> whole() async {
    saveNow();
    await _last;
    // Not saved: it stays here, where the words are.
    if (!mounted || saved.value == 'Not saved') return;
    Grow.leave(widget.big ? Scaffold.of(context).context : context);
    widget.onWhole!(ark.study.notes.where((n) => n.id == widget.id).firstOrNull, _put, _sheet.control.selection);
  }

  void delete() {
    _deleted = true;
    final had = !_fresh, messenger = ScaffoldMessenger.of(context), a = ark, id = widget.id;
    widget.onDone();
    if (!had) return;
    _last.then((_) => a.delete('note', id));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: const Text('Note deleted.'), duration: const Duration(seconds: 8), persist: false, action: SnackBarAction(label: 'Undo', onPressed: () => a.restore('note', id))));
  }

  void openPlace() {
    final n = widget.note, at = _put?.place ?? n?.at, block = _put?.block, go = Go.of(context);
    if (at == null) return;
    if (at.isBible) return go.verse(at.book!, at.chapter ?? 1, block?[1] ?? n?.verse);
    at.document == null ? go.publication(at.publication) : go.document(at.publication, at.document!, paragraph: block?[1] ?? n?.paragraph);
  }

  @override
  Widget build(BuildContext context) => Refers(sheet: _sheet, child: Builder(builder: _built));

  Widget _built(BuildContext context) {
    final look = Look.of(context), note = widget.note, big = widget.big, reading = _sheet.reading.value;
    final size = big ? ark.noteLetters : ark.noteLetters * .9, face = ark.noteFace;
    final words = big ? TextStyle(fontFamily: face, fontSize: size, height: ark.spacing, color: look.ink, letterSpacing: 0) : noteWords(face, size, look);
    final head = big ? words.copyWith(fontSize: size * 1.25, height: 1.25, fontWeight: FontWeight.w700) : noteTitle(face, size, look);

    final tags = TagLine(ark: ark, tags: _tags, onChanged: (t) => _set(() => _tags = t));

    final sheet = [
      if (_quote.isNotEmpty)
        ListenableBuilder(
          listenable: _title,
          builder: (context, _) => Echo.of(_title.text, _quote) == Echo.more ? const SizedBox.shrink() : GestureDetector(onTap: _echo && !reading ? _retitle : null, child: Quoted(_quote, colour: _colour, size: size, face: face)),
        ),
      if (_titled && !_echo)
        IgnorePointer(
          key: _titleKey,
          ignoring: reading,
          child: TextField(contextMenuBuilder: wordMenu, 
            controller: _title,
            focusNode: _titleFocus,
            readOnly: reading,
            selectAllOnFocus: false,
            maxLines: null,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _sheet.focus.requestFocus(),
            textCapitalization: TextCapitalization.sentences,
            style: head,
            decoration: InputDecoration.collapsed(hintText: 'Title', hintStyle: head.copyWith(color: look.ink.withValues(alpha: .55))),
          ),
        ),
      if (big) const SizedBox(height: 6),
      if (reading) ListenableBuilder(listenable: _sheet.quiet, builder: (context, _) => RichView(_sheet.rich, style: words)) else SheetField(ark: ark, sheet: _sheet, style: words, hint: 'Your note', autofocus: note == null && widget.tapped == null, minHeight: note == null ? 84 : 0),
      ListenableBuilder(listenable: Listenable.merge([_title, _sheet.quiet]), builder: (context, _) => Cites('${_title.text}\n${_sheet.rich.text}')),
      if (_before != null) _changedElsewhere(look),
    ];

    if (!big) {
      return Panel(
        colour: look.paper(_colour),
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          if (widget.jot)
            Row(children: [
              Icon(Icons.place_outlined, size: 17, color: look.accent),
              const SizedBox(width: 6),
              Expanded(child: Text(_where, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: look.accent))),
              IconButton(tooltip: 'Close', visualDensity: VisualDensity.compact, icon: const Icon(Icons.close_rounded, size: 21), onPressed: widget.onDone),
            ]),
          ...sheet,
          Arrive(
            unfold: true,
            child: RepaintBoundary(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(height: 10),
              Divider(height: 1, color: look.ink.withValues(alpha: .14)),
              const SizedBox(height: 10),
              tags,
              const SizedBox(height: 4),
              Row(children: [
                Expanded(child: widget.foot ? SaveState(saved: saved, ark: ark, colour: look.ink.withValues(alpha: .75)) : const SizedBox.shrink()),
                if (widget.jot) Lists(sheet: _sheet),
                PaletteButton(chosen: _colour, none: plain, onPick: paint, compact: widget.jot),
                if (widget.onWhole != null) IconButton(tooltip: 'Write on the whole screen', icon: const Icon(Icons.open_in_full_rounded, size: 21), onPressed: whole),
                More([
                  if (!_titled || _echo) (Icons.title_rounded, 'Add a title', _retitle),
                  (Icons.drive_file_move_outlined, 'Move to another place', move),
                  (Icons.ios_share_rounded, 'Print or share', share),
                  (Icons.history_rounded, 'Earlier versions', versions),
                  (Icons.delete_outline_rounded, 'Delete note', delete),
                ]),
              ]),
            ])),
          ),
        ]),
      );
    }

    // On its own page the whole page has the note's colour already. The words
    // come first; what's about them after.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        GestureDetector(
          key: const ValueKey('sheet'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _write(d.globalPosition),
          child: ConstrainedBox(constraints: BoxConstraints(minHeight: widget.low ? 120 : 240), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: sheet)),
        ),
        const SizedBox(height: 14),
        Divider(height: 1, color: look.ink.withValues(alpha: .12)),
        const SizedBox(height: 12),
        tags,
      ]),
    );
  }

  /// The words from before JW Library changed them aren't kept beside these
  /// any more; Earlier versions still has them.
  bool _forget = false;
  void _settle() {
    _set(() {
      _before = null;
      _carried = false;
      _forget = true;
    });
    saveNow();
  }

  /// His own words again. Undo brings back JW Library's, and the question.
  void _asBefore() {
    final old = Rich.parse(_before), now = _sheet.rich, had = _before;
    if (old == null) return _settle();
    _sheet.put(old);
    _settle();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: const Text('Your words from before are back.'),
        duration: const Duration(seconds: 8),
        persist: false,
        action: SnackBarAction(label: 'Undo', onPressed: () {
          if (!mounted) return;
          _sheet.put(now);
          _set(() {
            _before = had;
            _carried = true; // so that it's kept along again
          });
        }),
      ));
  }

  Widget _changedElsewhere(Look look) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
        decoration: BoxDecoration(color: look.card, borderRadius: BorderRadius.circular(16)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text('These words come from JW Library.', style: TextStyle(fontSize: 14, color: look.ink))),
              TextButton(onPressed: _asBefore, child: const Text('Use mine from before')),
            ]),
          ),
          IconButton(tooltip: 'Keep these words', visualDensity: VisualDensity.compact, icon: const Icon(Icons.close_rounded, size: 20), onPressed: () => _settle()),
        ]),
      );
}

/// Read, with everything in it to tap; or write. One tap from one to the other.
class ReadOrWrite extends StatelessWidget {
  const ReadOrWrite({super.key, required this.reading, required this.onChanged});
  final bool reading;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    Widget half(IconData icon, String name, bool r) => Tooltip(
          message: name,
          child: Semantics(
            button: true,
            selected: reading == r,
            child: InkWell(
              borderRadius: BorderRadius.circular(19),
              onTap: () => onChanged(r),
              child: SizedBox(width: 48, height: 38, child: TweenAnimationBuilder(tween: ColorTween(end: reading == r ? Colors.white : look.accent), duration: takes(context, 220), builder: (_, c, _) => Icon(icon, size: 20, color: c))),
            ),
          ),
        );
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 6),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: On.fill(context, plain: look.card), borderRadius: BorderRadius.circular(22), border: look.edged ? Border.all(color: look.line) : null),
      child: Stack(children: [
        // The coloured part glides over to what's on.
        Positioned.fill(child: AnimatedAlign(duration: takes(context, 240), curve: Curves.easeOutCubic, alignment: Alignment(reading ? -1 : 1, 0), child: FractionallySizedBox(widthFactor: .5, heightFactor: 1, child: DecoratedBox(decoration: BoxDecoration(color: look.fill, borderRadius: BorderRadius.circular(19)))))),
        Row(mainAxisSize: MainAxisSize.min, children: [half(Icons.visibility_outlined, 'Read', true), half(Icons.edit_rounded, 'Write', false)]),
      ]),
    );
  }
}

/// "Talks/Public talks" as it's shown.
String folderName(String path) => path.replaceAll('/', ' › ');

/// Asks for a folder. An empty answer is no folder; null, nothing was picked.
Future<String?> pickFolder(BuildContext context, Ark ark, String now, {String title = 'Which folder?'}) => pop<String>(
      context: context,
      builder: (context) => ListenableBuilder(
        listenable: ark,
        builder: (context, _) {
          final look = Look.of(context), all = ark.folders;
          Future<void> make([String under = '']) async {
            final name = await askWords(context, under.isEmpty ? 'New folder' : 'New folder in $under', hint: under.isEmpty ? 'Talks' : 'Public talks', yes: 'Make it');
            if (name == null) return;
            final path = Ark.tidyFolder('${under.isEmpty ? '' : '$under/'}${name.replaceAll('/', ' ')}');
            await ark.addFolder(path);
            if (context.mounted) Navigator.pop(context, path);
          }

          Widget row(IconData icon, String name, VoidCallback tap, {bool on = false, double left = 0, Widget? end}) => Padding(
                padding: EdgeInsets.only(left: left, bottom: 2),
                child: Material(color: on ? look.some : Colors.transparent, borderRadius: BorderRadius.circular(14), clipBehavior: Clip.antiAlias, child: Line(icon: icon, title: name, end: end, onTap: tap)),
              );
          return AlertDialog(
            title: Text(title),
            contentPadding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  row(Icons.folder_off_outlined, 'No folder', () => Navigator.pop(context, ''), on: now.isEmpty),
                  for (final f in all)
                    row(Icons.folder_outlined, f.split('/').last, () => Navigator.pop(context, f), on: f == now, left: f.contains('/') ? 26 : 0, end: f.contains('/') ? null : IconButton(tooltip: 'New folder in $f', icon: const Icon(Icons.create_new_folder_outlined, size: 20), onPressed: () => make(f))),
                ]),
              ),
            ),
            actions: [TextButton.icon(onPressed: make, icon: const Icon(Icons.add_rounded, size: 20), label: const Text('New folder')), TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
          );
        },
      ),
    );

/// A study, with everything the note form has and more.
class PageEditor extends StatefulWidget {
  const PageEditor({super.key, required this.ark, this.page, this.id, this.under = '', this.folder = '', this.sticky = false, this.onDone, this.onKept, this.onWhole, this.cursor});
  final Ark ark;
  final Leaf? page;

  /// What a new one will be known by, if that's decided already.
  final String? id;

  /// Where a new one goes: the study it's in, and the folder.
  final String under, folder;

  /// A small one: a title, a few points to tick off, and a colour.
  final bool sticky;

  /// Beside a list: what to do when it's deleted. Else it closes itself.
  final VoidCallback? onDone;

  /// Beside a list: goes on with the window to itself. Told what's kept so
  /// far, and where the cursor was if it was being written.
  final void Function(Leaf? now, String id, TextSelection? cursor)? onWhole;

  /// Where the writing goes on.
  final TextSelection? cursor;

  /// A new one has something in it for the first time.
  final VoidCallback? onKept;
  @override
  State<PageEditor> createState() => _PageEditorState();
}

/// A note in a small window over whatever's open, to jot something down and go
/// on. [put] is where a new one goes.
Future<void> openJot(BuildContext context, Ark ark, {Note? note, Put? put, String? id, String quote = '', VoidCallback? onKept}) async {
  final to = note?.id ?? id ?? Ark.newId();
  await pop<void>(
    context: context,
    under: true,
    builder: (inside) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Go.pass(context, NoteForm(ark: ark, id: to, note: note, put: note == null ? put ?? const Put(null) : null, quote: quote, jot: true, onDone: () => Navigator.of(inside).maybePop())),
        ),
      ),
    ),
  );
  // What was written shows at once, so it's known by now whether there's anything.
  await Future<void>.delayed(Duration.zero);
  if (note == null && ark.study.notes.any((n) => n.id == to)) onKept?.call();
}

/// Where a note on a scripture goes: its first verse.
Put putAt(Cite c) => Put(jw.Place.verse(c.book, c.chapter), block: c.verses.isEmpty ? null : [2, c.first]);

/// The two lists a small note can have.
class Lists extends StatelessWidget {
  const Lists({super.key, required this.sheet});
  final Sheet sheet;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return ListenableBuilder(
      listenable: sheet.control,
      builder: (context, _) {
        final now = sheet.control.getSelectionStyle().attributes['list']?.value;
        Widget list(IconData icon, String name, Attribute<Object?> a, bool on) => IconButton(tooltip: name, isSelected: on, icon: Icon(icon), color: on ? look.accent : null, visualDensity: VisualDensity.compact, style: IconButton.styleFrom(backgroundColor: on ? look.ink.withValues(alpha: .1) : null), onPressed: () => sheet.control.formatSelection(on ? Attribute.clone(a, null) : a));
        return Row(mainAxisSize: MainAxisSize.min, children: [
          list(Icons.format_list_bulleted_rounded, 'List', Attribute.ul, now == 'bullet'),
          list(Icons.checklist_rounded, 'To do', Attribute.unchecked, now == 'unchecked' || now == 'checked'),
        ]);
      },
    );
  }
}

/// Sticky notes open over whatever page is on the screen.
Future<void> openSticky(BuildContext context, Ark ark, {Leaf? page, String folder = '', String? id, VoidCallback? onKept}) => pop<void>(
      context: context,
      under: true,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: PageEditor(ark: ark, page: page, folder: folder, id: id, onKept: onKept, sticky: true)),
      ),
    );

class _PageEditorState extends State<PageEditor> with WidgetsBindingObserver, SavesItself, KeepsAwake {
  @override
  Awake get awake => widget.ark.awake;
  late bool _fresh = widget.page == null;
  late final String _id = widget.page?.id ?? widget.id ?? Ark.newId();
  late final _title = TextEditingController(text: widget.page?.title)..addListener(_typed);
  final _titleFocus = FocusNode(), _titleKey = GlobalKey();
  late final Sheet _sheet = Sheet(widget.page?.rich ?? (widget.sticky ? Rich([RichLine([], const {'list': 'unchecked'})]) : Rich.plain('')), reading: widget.page != null && widget.cursor == null, home: _id, onPicture: widget.sticky ? null : _picture)
    ..onChange = _typed;
  late String _hadTitle = widget.page?.title.trim() ?? '', _section = widget.page?.section ?? widget.folder, _hadSection = widget.page?.section ?? widget.folder;
  late Set<String> _tags = {...?widget.page?.tags}, _hadTags = {...?widget.page?.tags};
  late int _colour = widget.page?.colour ?? (widget.sticky ? widget.ark.choice('sticky colour', 1) : 0);
  late int _hadColour = widget.page?.colour ?? (widget.sticky ? widget.ark.choice('sticky colour', 1) : 0);
  late Map<String, int> _knowing;
  late (String, String, String?) _held;
  bool _deleted = false;

  /// A new study can start from a pattern (patterns.dart), until something is
  /// written in it.
  late bool _starts = widget.page == null && !widget.sticky;
  Pattern? _pattern;
  String? _given;
  bool get _asGiven => _given == null ? _sheet.control.document.length <= 1 : _sheet.rich.kept == _given;
  void _start(Pattern? p) {
    setState(() => _pattern = p);
    p == null ? _sheet.control.replaceText(0, _sheet.control.document.length - 1, '', const TextSelection.collapsed(offset: 0)) : _sheet.put(p.rich);
    _given = p == null ? null : _sheet.rich.kept;
    // The first place to write.
    final text = _sheet.control.document.toPlainText(), at = text.indexOf('\n') + 1;
    if (p != null && at < text.length) _sheet.control.updateSelection(TextSelection.collapsed(offset: at), ChangeSource.local);
    _sheet.focus.requestFocus();
  }

  void _pen() {
    if (_starts && !_asGiven && mounted) setState(() => _starts = false);
  }

  Ark get ark => widget.ark;

  @override
  void initState() {
    super.initState();
    if (_starts) _sheet.quiet.addListener(_pen);
    _knowing = ark.records.seen;
    _held = (widget.page?.title ?? '', widget.page?.text ?? '', widget.page?.kept);
    ark.addListener(kept);
    WidgetsBinding.instance.addPostFrameCallback((_) => kept());
    if (!widget.sticky) {
      openScrolls[_id] = _added;
      besideStudies[this] = _here;
    }
    if (widget.page != null) saved.value = _sheet.saved.value = 'Saved';
    saved.addListener(() => _sheet.saved.value = saved.value);
    final to = widget.cursor;
    if (to == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final end = _sheet.control.document.length - 1;
      _sheet.aim(null);
      if (to.start >= 0) _sheet.control.updateSelection(TextSelection(baseOffset: to.baseOffset.clamp(0, end), extentOffset: to.extentOffset.clamp(0, end)), ChangeSource.local);
    });
  }

  Future<void> _whole() async {
    saveNow();
    await _last;
    if (!mounted || saved.value == 'Not saved') return;
    Grow.leave(context);
    widget.onWhole!(ark.study.page(_id), _id, _sheet.reading.value ? null : _sheet.control.selection);
  }

  void _typed() {
    if (_title.text.trim() != _hadTitle || _sheet.touched) touched();
  }

  void _write([Offset? at]) {
    if (_sheet.reading.value) setState(() => _sheet.reading.value = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !aimAtTitle(_titleKey, _title, _titleFocus, at)) _sheet.aim(at);
    });
  }

  /// As for a note: what's there now can show.
  @override
  void kept() {
    if (!mounted || _deleted || _fresh || busy) return;
    final r = ark.records['page/$_id'];
    if (r == null || r.gone) return;
    bothKept(ark, r.key);
    final now = ('${r['title'] ?? ''}', '${r['text'] ?? ''}', r['rich'] as String?), p = ark.study.page(_id);
    if (p == null) return;
    _knowing = ark.records.seen;
    final words = now != _held, colour = p.colour != _hadColour && _colour == _hadColour, tags = !setEquals(p.tags.toSet(), _hadTags), section = p.section != _hadSection && _section == _hadSection;
    if (!words && !colour && !tags && !section) return;
    setState(() {
      if (words) {
        _held = now;
        _hadTitle = p.title.trim();
        _title.renew(p.title);
        final rich = p.rich;
        if (rich.kept != _sheet.rich.kept) {
          _sheet.renew(rich);
        }
      }
      if (colour) _colour = _hadColour = p.colour;
      if (section) _section = _hadSection = p.section;
      if (tags) _tags = {..._hadTags = p.tags.toSet()};
    });
  }

  /// Put here from somewhere else in Ark: at the end, and kept at once.
  void _added(Part p) {
    final c = _sheet.control;
    c.updateSelection(TextSelection.collapsed(offset: c.document.length - 1), ChangeSource.local);
    p is Small ? insertBubbles(c, [p]) : insertPart(c, p);
    setState(() {});
    saveNow();
  }

  /// From the half beside it: where it's being written, or else at the end.
  bool _here(Part p) {
    if (_sheet.reading.value || !_sheet.control.selection.isValid) {
      _added(p);
    } else {
      p is Small ? insertBubbles(_sheet.control, [p]) : insertPart(_sheet.control, p);
      saveNow();
    }
    return true;
  }

  /// A note goes in with everything in it, or as a link, as was last chosen.
  void _slip(String id) => ark.choice('notes opened', true) ? insertPart(_sheet.control, NotePart(id)) : insertBubbles(_sheet.control, [Pin(id)]);

  /// One that's there already, or a new one: that's pinned as soon as there's
  /// something in it.
  Future<void> _pin() async {
    final to = await pickSticky(context, ark);
    if (to == null || !mounted) return;
    if (to.isNotEmpty) return _slip(to);
    final id = Ark.newId();
    Go.of(context).sticky(null, id: id, folder: _section, onKept: () {
      if (mounted) _slip(id);
    });
  }

  /// An ordinary note, one that's there or a new one.
  Future<void> _note() async {
    final to = await pickNote(context, ark);
    if (to == null || !mounted) return;
    if (to.isNotEmpty) return _slip(to);
    final id = Ark.newId();
    openJot(context, ark, id: id, put: const Put(null), onKept: () {
      if (mounted) _slip(id);
    }).ignore();
  }

  Future<void> _clip() async {
    final id = await pickClip(context, ark);
    if (id != null && mounted) _add(ClipPart(id));
  }

  /// Records right here: the recording stands in the study from the first
  /// second, and can be played there as soon as it's kept.
  Future<void> _record() async {
    final t = ark.tape;
    if (!t.going) {
      if (ark.player.playing) await ark.player.hold();
      final name = ark.study.page(_id)?.name ?? _title.text.trim();
      final wrong = await t.start(of: name);
      if (!mounted) return;
      if (wrong != null) return say(context, wrong);
    }
    if (_sheet.rich.lines.any((l) => switch (l.part) { ClipPart(:final id) => id == t.id, _ => false })) return say(context, 'This recording stands here already.');
    _add(ClipPart(t.id));
    saveNow();
  }

  /// What stands here now, kept, for what's done with a whole study.
  Future<Leaf?> _now() async {
    saveNow();
    await _last;
    final p = ark.study.page(_id);
    if (mounted && p == null) say(context, 'Nothing is written here yet.');
    return mounted ? p : null;
  }

  /// Goes along in a small window: the page it's on makes room.
  Future<void> _along() async {
    saveNow();
    await _last;
    if (!mounted || saved.value == 'Not saved') return;
    final go = Go.of(context), to = Along(_id, isNote: false, cursor: _sheet.reading.value ? null : _sheet.control.selection, folder: _section, under: widget.under);
    widget.onDone == null ? Navigator.of(context).pop() : widget.onDone!();
    go.along?.call(to);
  }

  Future<void> _share() async {
    final p = await _now();
    if (p != null && mounted) await shareLeaf(context, ark, p);
  }

  Future<void> _talk() async {
    final p = await _now();
    if (p != null && mounted) await giveTalk(context, ark, p);
  }

  /// Its points, to move one, take it out or go there.
  Future<void> _points() async {
    if (pointsOf(_sheet.rich).length < 2) return say(context, 'It has no points yet. A heading begins one.');
    await showPoints(context, own: setTimes(ark, _id), now: () => _sheet.rich, put: (r) {
      _sheet.instead(r);
      _sheet.quiet.value++;
      saveNow();
    }, go: (p, nth) {
      final words = p.rich.lines.first.words.trim();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final found = <Element>[];
        void walk(Element e) => switch (e.widget) { RichText(:final text) when words.isNotEmpty && text.toPlainText().trim() == words => found.add(e), _ => e.visitChildren(walk) };
        context.visitChildElements(walk);
        if (found.isEmpty) return;
        Scrollable.ensureVisible(found[min(nth, found.length - 1)], alignment: .06, duration: takes(context, 300), curve: Curves.easeInOutCubic).ignore();
      });
    });
  }

  Future<void> _copy() async {
    final p = await _now();
    if (p != null && mounted) await copyStudy(context, ark, p);
  }

  Future<void> _patternOf() async {
    final p = await _now();
    if (p != null && mounted) await makePattern(context, ark, p);
  }

  /// Its earlier versions. If one is brought back, that's what stands here.
  Future<void> _history() async {
    saveNow();
    await _last;
    final r = ark.records['page/$_id'], seen = ark.records.seen;
    if (!mounted) return;
    if (r == null) return say(context, 'Nothing is written here yet.');
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Versions(ark: ark, of: r)));
    final p = ark.study.page(_id);
    if (!mounted || p == null || (p.title.trim() == _hadTitle && p.rich.kept == _sheet.rich.kept)) return;
    if (canonical(seen) == canonical(ark.records.seen)) return;
    _sheet.put(p.rich);
    _sheet.settled();
    _hadTitle = p.title.trim();
    _title.text = p.title;
    _knowing = ark.records.seen;
    setState(() {});
  }

  void _add(Part p) {
    if (_sheet.reading.value) setState(() => _sheet.reading.value = false);
    insertPart(_sheet.control, p);
  }

  Future<void> _picture(Uint8List bytes) async {
    try {
      final p = await ark.addPicture(bytes);
      if (mounted) _add(p);
    } catch (e) {
      if (mounted) say(context, plainly(e));
    }
  }

  /// Whether it's to come from the camera; null if neither.
  Future<bool?> _photoFrom() => lift<bool>(
        context: context,
        builder: (context) => SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Line(title: 'Photos', under: 'One that\'s on this device', icon: Icons.photo_library_outlined, tone: 1, onTap: () => Navigator.pop(context, false)),
            Line(title: 'Camera', under: 'Take one now', icon: Icons.photo_camera_outlined, tone: 3, onTap: () => Navigator.pop(context, true)),
            const SizedBox(height: 12),
          ]),
        ),
      );

  Future<void> _pickPicture() async {
    try {
      final from = ark.native.camera ? await _photoFrom() : null;
      if (ark.native.camera && from == null) return;
      final b = from == null ? await ark.native.pickPicture() : await ark.native.photo(camera: from);
      if (b != null) await _picture(b);
    } on PlatformException catch (e) {
      if (mounted) say(context, e.message ?? 'That didn\'t work.');
    }
  }

  Future<void> _table() async {
    final t = await editTable(context, TablePart(List.generate(3, (_) => List.filled(3, ''))), fresh: true);
    if (t is TablePart && mounted) _add(t);
  }

  @override
  void dispose() {
    lastSave();
    ark.removeListener(kept);
    widget.ark.wrote();
    if (openScrolls[_id] == _added) openScrolls.remove(_id);
    besideStudies.remove(this);
    _title.dispose();
    _titleFocus.dispose();
    _sheet.dispose();
    super.dispose();
  }

  @override
  Future<void> Function()? job() {
    if (_deleted) return null;
    final title = _title.text.trim(), rich = _sheet.changed ? _sheet.rich : null, section = _section, fresh = _fresh;
    // Only looked at what there is to start from.
    if (fresh && title.isEmpty && _pattern != null && _asGiven) return null;
    if (fresh && title.isEmpty && (rich == null || rich.lines.every((l) => l.part == null && l.words.trim().isEmpty && l.pieces.every((p) => p.part == null)))) return null;
    final add = _tags.difference(_hadTags), drop = _hadTags.difference(_tags);
    if (!fresh && title == _hadTitle && rich == null && section == _hadSection && _colour == _hadColour && add.isEmpty && drop.isEmpty) return null;
    final newTitle = fresh || title != _hadTitle ? title : null, newSection = fresh || section != _hadSection ? section : null, colour = (fresh && widget.sticky) || _colour != _hadColour ? _colour : null;
    // The last save comes while the window goes: nothing may be drawn then.
    if (fresh && widget.onKept != null) Future.microtask(widget.onKept!);
    final had = (_fresh, _hadTitle, _hadSection, _hadColour, _hadTags, _held), sheet = _sheet.undo, knowing = _knowing;
    undo = () {
      _fresh = had.$1;
      _hadTitle = had.$2;
      _hadSection = had.$3;
      _hadColour = had.$4;
      _hadTags = had.$5;
      _held = had.$6;
      if (rich != null && !_gone) sheet();
    };
    _held = (newTitle ?? _held.$1, rich?.text ?? _held.$2, rich?.kept ?? _held.$3);
    _fresh = false;
    _hadTitle = title;
    _hadSection = section;
    _hadColour = _colour;
    _hadTags = {..._tags};
    if (rich != null) _sheet.settled();
    return () => ark.savePage(_id, title: newTitle, text: rich?.text, rich: rich?.kept, section: newSection, under: fresh && widget.under.isNotEmpty ? widget.under : null, sticky: fresh && widget.sticky ? true : null, colour: colour, add: add, drop: drop, knowing: knowing);
  }

  void _set(VoidCallback f) {
    setState(f);
    touched();
  }

  Future<void> _folder() async {
    final to = await pickFolder(context, ark, _section);
    if (to != null && mounted) _set(() => _section = to);
  }

  void _delete() {
    _deleted = true;
    final had = !_fresh, messenger = ScaffoldMessenger.of(context), a = ark, id = _id, what = widget.sticky ? 'Sticky note' : 'Study';
    widget.onDone == null ? Navigator.of(context).pop() : widget.onDone!();
    if (!had) return;
    _last.then((_) => a.delete('page', id));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$what deleted.'), duration: const Duration(seconds: 8), persist: false, action: SnackBarAction(label: 'Undo', onPressed: () => a.restore('page', id))));
  }

  Widget _titleField(TextStyle style, bool reading) => IgnorePointer(
        key: _titleKey,
        ignoring: reading,
        child: TextField(contextMenuBuilder: wordMenu, 
          controller: _title,
          focusNode: _titleFocus,
          readOnly: reading,
          selectAllOnFocus: false,
          autofocus: widget.sticky && widget.page == null,
          maxLines: null,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _sheet.focus.requestFocus(),
          textCapitalization: TextCapitalization.sentences,
          style: style,
          decoration: InputDecoration.collapsed(hintText: 'Title', hintStyle: style.copyWith(color: Look.of(context).ink.withValues(alpha: .5))),
        ),
      );

  /// Ticks a line off while it's read.
  void _tick(int i) {
    final l = _sheet.rich.lines.elementAtOrNull(i), lines = [for (final n in _sheet.control.document.root.children) ...switch (n) { final QuillLine l => [l], final QuillBlock b => b.children.whereType<QuillLine>(), _ => const <QuillLine>[] }], at = lines.elementAtOrNull(i);
    if (l == null || at == null || at.style.attributes['list']?.value != l.block['list']) return;
    _sheet.control.formatText(at.documentOffset, 0, ListAttribute(ticked(l.block['list'])));
    _sheet.quiet.value++; // the words are struck through with the tick, not after the pause for typing
    saveNow();
  }

  Widget _switch() => ReadOrWrite(reading: _sheet.reading.value, onChanged: (r) => r ? setState(() => _sheet.reading.value = true) : _write());

  /// Opened to read, so what can be tapped in it opens at once. A tap anywhere
  /// else starts the writing, until it's closed.
  Widget _sticky(BuildContext context) {
    final reading = _sheet.reading.value, look = Look.of(context), words = noteWords(ark.noteFace, ark.noteLetters * .95, look);
    return Panel(
      colour: Color.alphaBlend(look.paper(_colour), look.card),
      padding: const EdgeInsets.fromLTRB(18, 14, 10, 8),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Flexible(
          child: SingleChildScrollView(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: reading ? (d) => _write(d.globalPosition) : null,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _titleField(noteTitle(ark.noteFace, ark.noteLetters, look), reading),
                const SizedBox(height: 8),
                if (reading)
                  ConstrainedBox(constraints: const BoxConstraints(minHeight: 90), child: ListenableBuilder(listenable: _sheet.quiet, builder: (context, _) => RichView(_sheet.rich, style: words, home: _id, onTick: _tick)))
                else
                  SheetField(ark: ark, sheet: _sheet, style: words, minHeight: 90),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 10),
        ..._pinned(),
        Row(children: [
          Expanded(child: SaveState(saved: saved, ark: ark, colour: look.ink.withValues(alpha: .75))),
          if (!reading) Lists(sheet: _sheet),
          PaletteButton(chosen: _colour, none: true, compact: true, onPick: (c) => _set(() => _colour = c)),
          IconButton(visualDensity: VisualDensity.compact, tooltip: _section.isEmpty ? 'Put it in a folder' : folderName(_section), icon: Icon(_section.isEmpty ? Icons.create_new_folder_outlined : Icons.folder_rounded), onPressed: _folder),
          IconButton(visualDensity: VisualDensity.compact, tooltip: 'Delete sticky note', icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete),
          IconButton(visualDensity: VisualDensity.compact, tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop()),
        ]),
      ]),
    );
  }

  /// The studies this sticky note is pinned in, to go there.
  List<Widget> _pinned() {
    final marks = [for (final p in [Pin(_id), NotePart(_id)]) jsonEncode(p.op)], all = ark.study.pages.where((p) => !p.sticky && marks.any((m) => p.kept?.contains(m) ?? false)).take(3).toList();
    if (all.isEmpty) return const [];
    return [
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final p in all)
          Tooltip(message: 'Pinned in this study', child: Pill(p.name, icon: Icons.push_pin_rounded, onTap: () {
            final go = Go.of(context);
            Navigator.of(context).pop();
            // Under this window already, if it's open.
            if (!openScrolls.containsKey(p.id)) go.page(p);
          })),
      ]),
      const SizedBox(height: 10),
    ];
  }

  @override
  Widget build(BuildContext context) => Shut(ark: ark, section: () => _section, small: widget.sticky, onDone: widget.onDone, child: Refers(sheet: _sheet, child: Builder(builder: _built)));

  Widget _built(BuildContext context) {
    if (widget.sticky) return _sticky(context);
    final look = Look.of(context), size = ark.noteLetters, reading = _sheet.reading.value, below = toolsUnder(context, ark);
    _sheet.under = below ? Tools.height : 40;
    final wide = MediaQuery.sizeOf(context).width >= 700, side = wide ? 28.0 : 18.0;
    final words = TextStyle(fontFamily: ark.noteFace, fontSize: size, height: ark.spacing, color: look.ink, letterSpacing: 0);
    final tools = Tools(sheet: _sheet, full: true, most: ark.sheet, ark: below ? ark : null, adds: [(Icons.push_pin_outlined, 'Sticky note', _pin), (Icons.edit_note_rounded, 'Note', _note), (Icons.mic_rounded, 'Record', _record), (Icons.graphic_eq_rounded, 'Recording', _clip), (Icons.image_outlined, 'Picture', _pickPicture), (Icons.table_chart_outlined, 'Table', _table)]);
    final up = ark.study.page(widget.page?.under ?? widget.under);
    final still = !Platform.isWindows;
    final page = DragTarget<Small>(onWillAcceptWithDetails: (_) => reading, onAcceptWithDetails: (d) => _added(d.data), builder: (context, _, _) => Scaffold(
      appBar: Afloat.snug(context) ? null : AppBar(
        automaticallyImplyLeading: widget.onDone == null,
        titleSpacing: widget.onDone == null ? 0 : 16,
        title: Align(alignment: Alignment.centerLeft, child: Pill(_section.isEmpty ? 'Folder' : folderName(_section), icon: _section.isEmpty ? Icons.create_new_folder_outlined : Icons.folder_rounded, onTap: _folder)),
        actions: [
          _switch(),
          Tops([
            const BesideButton(Half.reads),
            AlongButton(_along),
            if (widget.onWhole != null) IconButton(tooltip: 'The whole screen', icon: const Icon(Icons.open_in_full_rounded, size: 21), onPressed: _whole),
            More([(Icons.slideshow_rounded, 'Give the talk', _talk), (Icons.toc_rounded, 'Its points', _points), (Icons.ios_share_rounded, 'Print or share', _share), (Icons.file_copy_outlined, 'Make a copy', _copy), (Icons.dashboard_customize_outlined, 'Make a pattern of this', _patternOf), (Icons.history_rounded, 'Earlier versions', _history), (Icons.delete_outline_rounded, 'Delete study', _delete)]),
            if (widget.onDone case final f?) IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: f),
          ]),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(children: [
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: ark.sheet),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(wide ? 16 : 10, 10, wide ? 16 : 10, 10),
                  child: Panel(
                    padding: EdgeInsets.zero,
                    child: LayoutBuilder(
                      builder: (context, box) => Glide(
                        builder: (scroll) => CustomScrollView(controller: scroll, slivers: [
                          if (!below) RibbonTop(sheet: _sheet, child: tools),
                          SliverPadding(
                          padding: EdgeInsets.fromLTRB(side, 8, side, reading ? 28 : airBelow),
                          sliver: SliverToBoxAdapter(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            if (!Afloat.snug(context)) Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                              if (up != null) Tooltip(message: 'The study it\'s in', child: Pill(up.name, icon: Icons.subdirectory_arrow_left_rounded, onTap: () => widget.under.isNotEmpty ? Navigator.of(context).pop() : Go.of(context).page(up))),
                              TagLine(ark: ark, tags: _tags, onChanged: (t) => _set(() => _tags = t)),
                            ]),
                            AnimatedSize(
                              duration: grows(context, 240),
                              curve: Curves.easeOutCubic,
                              alignment: Alignment.topCenter,
                              child: _starts && !reading && !Afloat.snug(context) ? Padding(padding: const EdgeInsets.only(top: 10), child: PatternRow(ark: ark, now: _pattern, onPick: _start)) : const SizedBox(width: double.infinity),
                            ),
                            SizedBox(height: Afloat.snug(context) ? 4 : 16),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapUp: (d) => _write(d.globalPosition),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(minHeight: (box.maxHeight - (below ? 130 : 130 + Tools.height)).clamp(0, double.infinity)),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                  _titleField(words.copyWith(fontSize: size * 1.6, height: 1.25, fontWeight: FontWeight.w700), reading),
                                  const SizedBox(height: 12),
                                  if (reading) ListenableBuilder(listenable: _sheet.quiet, builder: (context, _) => RichView(_sheet.rich, style: words, home: _id, onTick: _tick)) else SheetField(ark: ark, sheet: _sheet, style: words, hint: 'Write. A verse such as Romans 12:2 can be tapped later.', autofocus: widget.page == null, minHeight: widget.page == null ? 200 : 0),
                                  ListenableBuilder(listenable: Listenable.merge([_title, _sheet.quiet]), builder: (context, _) => Cites('${_title.text}\n${_sheet.rich.written}')),
                                  ListenableBuilder(listenable: Listenable.merge([ark, _sheet.quiet]), builder: (context, _) => _others(look)),
                                ]),
                              ),
                            ),
                          ])),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          below ? ToolsBelow(sheet: _sheet, child: tools) : Foot(sheet: _sheet, ark: ark),
        ]),
      ),
    ));
    if (still) return page;
    return DropTarget(
      onDragDone: (d) async {
        final all = [for (final f in d.files) if (RegExp(r'\.(png|jpe?g|webp|gif|bmp|heic)$', caseSensitive: false).hasMatch(f.name)) f], told = ScaffoldMessenger.of(context);
        if (all.length > 3) say(context, 'Putting in ${all.length} pictures. Stay on this page until they\'re there.');
        for (final (i, f) in all.indexed) {
          // Closed meanwhile: they'd be kept without being in anything.
          if (!mounted) {
            told.showSnackBar(SnackBar(content: Text('The study was closed, so ${all.length - i == 1 ? 'the last picture wasn\'t' : '${all.length - i} of the ${all.length} pictures weren\'t'} put in.')));
            return;
          }
          await _picture(await f.readAsBytes());
        }
      },
      child: page,
    );
  }

  /// Scrolls in this one that no line in it leads to any more.
  Widget _others(Look look) {
    final led = {for (final p in _sheet.rich.parts) if (p case ScrollPart(:final id)) id}, all = ark.study.within(_id).where((p) => !led.contains(p.id));
    if (all.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Padding(padding: EdgeInsets.only(top: 18), child: Heading('Also in this study', flush: true)),
      for (final p in all) Padding(padding: const EdgeInsets.only(bottom: 8), child: ScrollLink(id: p.id, home: _id)),
    ]);
  }
}

/// The bar with the buttons at the top of what scrolls. It goes up with the
/// page; once it's out of sight, and there's writing to do, it fades down and
/// stays. Back at the top it is simply in its own place again.
class RibbonTop extends StatelessWidget {
  const RibbonTop({super.key, required this.sheet, required this.child});
  final Sheet sheet;
  final Widget child;
  @override
  Widget build(BuildContext context) => SliverPersistentHeader(pinned: true, delegate: _RibbonPlace(sheet, WhileWriting(sheet: sheet, child: child)));
}

class _RibbonPlace extends SliverPersistentHeaderDelegate {
  const _RibbonPlace(this.sheet, this.child);
  final Sheet sheet;
  final Widget child;
  @override
  double get minExtent => Tools.height;
  @override
  double get maxExtent => Tools.height;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => _Ribbon(sheet: sheet, gone: shrinkOffset, child: child);
  @override
  bool shouldRebuild(_RibbonPlace old) => old.sheet != sheet || old.child != child;
}

class _Ribbon extends StatefulWidget {
  const _Ribbon({required this.sheet, required this.gone, required this.child});
  final Sheet sheet;

  /// How far its own place has scrolled up, to its height and no further.
  final double gone;
  final Widget child;
  @override
  State<_Ribbon> createState() => _RibbonState();
}

class _RibbonState extends State<_Ribbon> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  late final _down = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
  bool _pinned = false;

  @override
  void initState() {
    super.initState();
    widget.sheet.reading.addListener(_look);
  }

  @override
  void didUpdateWidget(_Ribbon old) {
    super.didUpdateWidget(old);
    if (old.sheet != widget.sheet) {
      old.sheet.reading.removeListener(_look);
      widget.sheet.reading.addListener(_look);
    }
    _look();
  }

  void _look() {
    // Between the two it stays as it is, so a small move never makes it blink.
    final pin = !widget.sheet.reading.value && (widget.gone >= Tools.height || _pinned && widget.gone > 0);
    if (pin == _pinned) return;
    _pinned = pin;
    // At the top both places are one: nothing to show.
    if (widget.gone == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted && !_pinned ? _c.value = 0 : null);
      return;
    }
    _c.duration = still(context) ? Duration.zero : const Duration(milliseconds: 220);
    pin ? _c.forward() : _c.reverse();
  }

  @override
  void dispose() {
    widget.sheet.reading.removeListener(_look);
    _down.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _down,
        child: widget.child,
        builder: (context, child) {
          final home = -widget.gone, down = (_down.value - 1) * Tools.height * .5, own = widget.gone < Tools.height && _down.value == 0;
          return IgnorePointer(
            ignoring: !own && _down.value < .5,
            child: Transform.translate(
              offset: Offset(0, own ? home : down),
              child: Opacity(
                opacity: own || widget.gone == 0 ? 1 : _down.value,
                child: child,
              ),
            ),
          );
        },
      );
}
