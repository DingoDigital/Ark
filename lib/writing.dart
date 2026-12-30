import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' hide Rule, Line, Leaf;

import 'ark.dart';
import 'go.dart';
import 'jw/place.dart' as jw;
import 'look.dart';
import 'parts.dart';
import 'reading.dart';
import 'rich.dart';
import 'scripture.dart';
import 'study.dart';

/// Saves by itself: a moment after the last letter, when Ark goes to the
/// background, and when it's closed.
mixin SavesItself<T extends StatefulWidget> on State<T>, WidgetsBindingObserver {
  Timer? _rest;
  Future<void> _last = Future.value();
  ScaffoldMessengerState? _messenger;
  final saved = ValueNotifier<String>('');

  /// What there is to save now, taken at once; null if nothing changed.
  Future<void> Function()? job();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  /// Call first in dispose, before the words themselves go.
  void lastSave() {
    WidgetsBinding.instance.removeObserver(this);
    saveNow();
    _rest?.cancel();
    _gone = true;
  }

  bool _gone = false;

  void touched() {
    _tell('');
    _rest?.cancel();
    _rest = Timer(const Duration(milliseconds: 1500), saveNow);
  }

  void _tell(String s) => _gone ? null : saved.value = s;

  /// One save at a time, so a new note is only made once.
  void saveNow() {
    _rest?.cancel();
    final now = job();
    if (now == null) return;
    _last = _last.then((_) => now()).then((_) => _tell('Saved'), onError: (Object e) {
      _tell('Not saved');
      _messenger?.showSnackBar(SnackBar(content: Text('This couldn\'t be saved. Copy your words somewhere, then open Ark again. ($e)'), duration: const Duration(seconds: 20)));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.hidden) saveNow();
  }
}

/// The formatted words being written, and whether they differ from what's kept.
class Sheet {
  Sheet(Rich rich, VoidCallback onChange) : control = QuillController(document: Document.fromJson(rich.ops), selection: const TextSelection.collapsed(offset: 0)) {
    _news = control.document.changes.listen((_) => onChange());
    _start = _now;
  }
  final QuillController control;
  final focus = FocusNode();
  late final StreamSubscription<void> _news;
  late String _start;

  Rich get rich => Rich.ops(control.document.toDelta().toJson());
  String get _now => rich.kept;
  bool get changed => _now != _start;
  void settled() => _start = _now;

  void put(Rich r) {
    final d = Document.fromJson(r.ops).toDelta();
    control.replaceText(0, control.document.length - 1, '', const TextSelection.collapsed(offset: 0));
    control.compose(d, const TextSelection.collapsed(offset: 0), ChangeSource.local);
  }

  void dispose() {
    _news.cancel();
    control.dispose();
    focus.dispose();
  }
}

class SheetField extends StatelessWidget {
  const SheetField({super.key, required this.sheet, required this.ark, this.hint = '', this.autofocus = false, this.minHeight = 90});
  final Sheet sheet;
  final Ark ark;
  final String hint;
  final bool autofocus;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), size = ark.letters, words = TextStyle(fontFamily: ark.face, fontSize: size, height: ark.spacing, color: look.ink, letterSpacing: 0);
    const none = HorizontalSpacing(0, 0), flat = VerticalSpacing(0, 0);
    DefaultTextBlockStyle block(TextStyle s, [VerticalSpacing v = flat, BoxDecoration? d, HorizontalSpacing h = none]) => DefaultTextBlockStyle(s, h, v, flat, d);
    TextStyle head(int n) => words.copyWith(fontSize: headSize(n, size), fontWeight: FontWeight.w700, height: 1.3);
    return QuillEditor(
      controller: sheet.control,
      focusNode: sheet.focus,
      scrollController: ScrollController(),
      config: QuillEditorConfig(
        scrollable: false,
        autoFocus: autofocus,
        placeholder: hint,
        minHeight: minHeight,
        onTapOutsideEnabled: false,
        customStyleBuilder: (a) => richStyle(a.key, a.value, look, size) ?? const TextStyle(),
        customStyles: DefaultStyles(
          paragraph: block(words),
          h1: block(head(1), const VerticalSpacing(10, 2)),
          h2: block(head(2), const VerticalSpacing(8, 2)),
          h3: block(head(3), const VerticalSpacing(6, 0)),
          placeHolder: block(words.copyWith(color: look.quiet)),
          lists: DefaultListBlockStyle(words, none, flat, flat, null, _Box(look)),
          leading: block(words.copyWith(color: look.accent, fontWeight: FontWeight.w700)),
          quote: block(words, const VerticalSpacing(4, 4), BoxDecoration(border: Border(left: BorderSide(width: 3, color: look.much))), const HorizontalSpacing(8, 0)),
          indent: block(words),
          align: block(words),
          link: TextStyle(color: look.accent),
          sizeSmall: TextStyle(fontSize: size * .82),
          sizeLarge: TextStyle(fontSize: size * 1.25),
          sizeHuge: TextStyle(fontSize: size * 1.6),
        ),
      ),
    );
  }
}

class _Box extends QuillCheckboxBuilder {
  _Box(this.look);
  final Look look;
  @override
  Widget build({required BuildContext context, required bool isChecked, required ValueChanged<bool> onChanged}) =>
      InkResponse(onTap: () => onChanged(!isChecked), radius: 18, child: Icon(isChecked ? Icons.check_circle_rounded : Icons.circle_outlined, size: 21, color: look.accent, semanticLabel: isChecked ? 'Done' : 'To do'));
}

/// The formatting buttons. Colours open under them, in place.
class Tools extends StatefulWidget {
  const Tools({super.key, required this.sheet, this.full = false});
  final Sheet sheet;
  final bool full;
  @override
  State<Tools> createState() => _ToolsState();
}

class _ToolsState extends State<Tools> {
  String _open = '';
  QuillController get c => widget.sheet.control;

  void _set(Attribute<Object?> a) {
    final on = c.getSelectionStyle().attributes[a.key]?.value == a.value;
    c.formatSelection(on ? Attribute.clone(a, null) : a);
  }

  void _clear() {
    for (final a in c.getSelectionStyle().attributes.values) {
      c.formatSelection(Attribute.clone(a, null));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final look = Look.of(context), now = c.getSelectionStyle().attributes, full = widget.full;
          Widget button(IconData icon, String name, VoidCallback? act, {bool on = false}) => Padding(
                padding: const EdgeInsets.all(1),
                child: IconButton(
                  tooltip: name,
                  isSelected: on,
                  icon: Icon(icon, size: 21),
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  style: IconButton.styleFrom(foregroundColor: on ? look.railOnInk : look.ink, backgroundColor: on ? look.railOn : Colors.transparent, disabledForegroundColor: look.quiet.withValues(alpha: .4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  onPressed: act,
                ),
              );
          Widget set(IconData icon, String name, Attribute<Object?> a) => button(icon, name, () => _set(a), on: now[a.key]?.value == a.value);
          Widget tray(IconData icon, String name, String id, {bool on = false}) => button(icon, name, () => setState(() => _open = _open == id ? '' : id), on: on || _open == id);
          final gap = Container(width: 1, height: 22, margin: const EdgeInsets.symmetric(horizontal: 6), color: look.line);
          final row = [
            button(Icons.undo_rounded, 'Undo', c.hasUndo ? c.undo : null),
            button(Icons.redo_rounded, 'Redo', c.hasRedo ? c.redo : null),
            gap,
            if (full) set(Icons.title_rounded, 'Heading', Attribute.h1),
            set(full ? Icons.text_fields_rounded : Icons.title_rounded, full ? 'Smaller heading' : 'Heading', Attribute.h2),
            set(Icons.format_bold_rounded, 'Bold', Attribute.bold),
            set(Icons.format_italic_rounded, 'Italic', Attribute.italic),
            set(Icons.format_underlined_rounded, 'Underline', Attribute.underline),
            if (full) set(Icons.format_strikethrough_rounded, 'Strike through', Attribute.strikeThrough),
            tray(Icons.border_color_rounded, 'Highlight', 'background', on: now.containsKey('background')),
            tray(Icons.format_color_text_rounded, 'Letter colour', 'color', on: now.containsKey('color')),
            if (full) tray(Icons.format_size_rounded, 'Size and letters', 'size', on: now.containsKey('size') || now.containsKey('font')),
            gap,
            set(Icons.format_list_bulleted_rounded, 'List', Attribute.ul),
            set(Icons.format_list_numbered_rounded, 'Numbered list', Attribute.ol),
            set(Icons.checklist_rounded, 'To do', Attribute.unchecked),
            set(Icons.format_quote_rounded, 'Quote', Attribute.blockQuote),
            if (full) ...[
              gap,
              button(Icons.format_indent_decrease_rounded, 'Less indent', () => c.indentSelection(false)),
              button(Icons.format_indent_increase_rounded, 'More indent', () => c.indentSelection(true)),
              set(Icons.format_align_center_rounded, 'Centre', Attribute.centerAlignment),
              set(Icons.format_align_right_rounded, 'To the right', Attribute.rightAlignment),
            ],
            button(Icons.format_clear_rounded, 'Plain again', _clear),
          ];
          Widget dot(String key, String? hex, Color show, String name) => Semantics(
                button: true,
                label: name,
                child: InkResponse(
                  radius: 20,
                  onTap: () => c.formatSelection(Attribute.fromKeyValue(key, hex)),
                  child: Container(width: 26, height: 26, margin: const EdgeInsets.all(6), decoration: BoxDecoration(color: show, shape: BoxShape.circle, border: Border.all(width: now[key]?.value == hex ? 2.5 : 1, color: now[key]?.value == hex ? look.ink : look.line)), child: hex == null ? Icon(Icons.format_color_reset_rounded, size: 15, color: look.quiet) : null),
                ),
              );
          return ExcludeFocus(
            child: Material(
              color: full ? look.card : look.card.withValues(alpha: .6),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: look.line)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: LayoutBuilder(
                  builder: (context, box) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    if (box.maxWidth > 560) Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: row) else SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: row)),
                    if (_open == 'background') Wrap(children: [dot('background', null, look.card, 'No highlight'), for (final (i, h) in paints.indexed) dot('background', h, look.dot(i + 1), colourNames[i])]),
                    if (_open == 'color') Wrap(children: [dot('color', null, look.card, 'Usual colour'), for (final (i, h) in inks.indexed) dot('color', h, richStyle('color', h, look, 1)!.color!, const ['Purple', 'Blue', 'Green', 'Rust', 'Rose', 'Grey'][i])]),
                    if (_open == 'size')
                      Padding(
                        padding: const EdgeInsets.all(6),
                        child: Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final (name, v) in const [('Small', 'small'), ('Normal', null), ('Large', 'large'), ('Huge', 'huge')]) Pill(name, on: now['size']?.value == v, onTap: () => c.formatSelection(Attribute.fromKeyValue('size', v))),
                          for (final (name, v) in const [('Gentium', serif), ('Noto', sans), ('Nunito', round)]) Pill(name, on: now['font']?.value == v, onTap: () => c.formatSelection(Attribute.fromKeyValue('font', now['font']?.value == v ? null : v))),
                        ]),
                      ),
                  ]),
                ),
              ),
            ),
          );
        },
      );
}

/// Type and pick, right where it is: never a list of everything.
class TypeAhead extends StatefulWidget {
  const TypeAhead({super.key, required this.hint, required this.offers, required this.onPick, this.onNew, this.autofocus = false, this.onLeave, this.icon});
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
  final _words = TextEditingController(), _focus = FocusNode();
  bool _on = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!mounted) return;
      setState(() => _on = _focus.hasFocus);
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
      child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Container(
          constraints: const BoxConstraints(minWidth: 104, maxWidth: 260, minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: _on ? look.accent : look.much)),
          child: IntrinsicWidth(
            child: Row(children: [
              if (widget.icon != null) Padding(padding: const EdgeInsets.only(right: 6), child: Icon(widget.icon, size: 17, color: look.quiet)),
              Expanded(
                child: TextField(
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
        ),
        for (final (name, v) in all) Pill(name, onTap: () => _pick(name, v)),
        if (fresh) Pill('New: $typed', icon: Icons.add_rounded, onTap: () => _enter(typed)),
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
  Widget build(BuildContext context) => Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final t in tags) Pill(t, onClose: () => onChanged({...tags}..remove(t))),
        TypeAhead(
          hint: 'Add a tag',
          offers: (typed) {
            final q = typed.toLowerCase(), all = {...ark.study.tags, for (final r in ark.records.of('tag')) r.id}.where((t) => !tags.contains(t));
            final first = all.where((t) => t.toLowerCase().startsWith(q)), then = all.where((t) => !t.toLowerCase().startsWith(q) && t.toLowerCase().contains(q));
            return [for (final t in [...first, ...then].take(5)) (t, null)];
          },
          onPick: (t, _) => onChanged({...tags, t}),
          onNew: (t) => onChanged({...tags, t}),
        ),
      ]);
}

String putName(Put p) {
  final at = p.place;
  if (at == null) return 'On its own';
  if (at.isBible) return '${books[at.book! - 1].name}${at.chapter == null ? '' : ' ${at.chapter}'}${p.block == null ? '' : ':${p.block![1]}'}';
  return p.title.isEmpty ? publicationNameOf(at) : p.title;
}

String publicationNameOf(jw.Place at) => jw.publicationName(at.publication);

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
  const NoteForm({super.key, required this.ark, required this.id, this.note, this.put, required this.onDone, this.actions = const [], this.big = false, this.onColour});
  final Ark ark;
  final String id;
  final Note? note;
  final Put? put;
  final VoidCallback onDone;
  final List<Widget> actions;

  /// On its own page or pane, not between verses.
  final bool big;
  final ValueChanged<int>? onColour;
  @override
  State<NoteForm> createState() => _NoteFormState();
}

class _NoteFormState extends State<NoteForm> with WidgetsBindingObserver, SavesItself {
  late bool _fresh = widget.note == null;
  late final _title = TextEditingController(text: widget.note?.title)..addListener(_typed);
  late final Sheet _sheet;
  late String _hadTitle = widget.note?.title ?? '', _hadText = widget.note?.text ?? '';
  late Set<String> _tags = {...?widget.note?.tags}, _hadTags = _tags;
  late int _colour = widget.note?.colour ?? widget.put?.colour ?? 0, _hadColour = _colour;
  late String? _mark = widget.note?.mark ?? widget.put?.mark;
  late Put? _put = widget.put, _hadPut = widget.put;
  late bool _wasRich = widget.note?.kept != null;
  late final Map<String, int> _knowing = widget.ark.records.seen;
  late bool _carried;
  late String? _before = widget.note?.before;
  bool _placing = false, _deleted = false;
  late bool _reading = widget.big && widget.note != null;

  Ark get ark => widget.ark;

  @override
  void initState() {
    super.initState();
    final had = widget.note?.rich ?? (rich: Rich.plain(''), changed: false);
    _carried = had.changed;
    if (_carried) _before = widget.note!.kept;
    _sheet = Sheet(had.rich, _typed);
  }

  void _typed() {
    if (_title.text != _hadTitle || _sheet.changed) touched();
  }

  @override
  void dispose() {
    lastSave();
    _title.dispose();
    _sheet.dispose();
    super.dispose();
  }

  @override
  Future<void> Function()? job() {
    if (_deleted) return null;
    final title = _title.text.trim(), wrote = _sheet.changed, rich = wrote ? _sheet.rich : null;
    if (_fresh && title.isEmpty && (rich?.text ?? '').isEmpty) return null;
    // Only the look changed: the words stay exactly as JW Library has them.
    final text = rich != null && rich.text != _hadText.replaceAll('\r\n', '\n').trimRight() ? rich.text : null;
    final add = _tags.difference(_hadTags), drop = _hadTags.difference(_tags), moved = !identical(_put, _hadPut);
    if (!_fresh && title == _hadTitle && rich == null && add.isEmpty && drop.isEmpty && _colour == _hadColour && !moved) return null;
    final fresh = _fresh, colour = _colour != _hadColour || (moved && widget.note?.mark != null) ? _colour : null, mark = _mark, put = fresh || moved ? _put : null, newTitle = title == _hadTitle ? null : title;
    final keep = _carried && rich != null ? _before : null, knowing = _knowing;
    // Plain words need no second copy, unless there was one to replace.
    final kept = rich == null || (rich.isPlain && !_wasRich) ? null : rich.kept;
    _fresh = false;
    _hadTitle = title;
    _hadText = text ?? _hadText;
    _hadTags = {..._tags};
    _hadColour = _colour;
    _hadPut = _put;
    _wasRich |= kept != null;
    if (rich != null) _sheet.settled();
    return () => ark.saveNote(widget.id, title: newTitle, text: text, rich: kept, before: keep, colour: colour, mark: mark, put: put, add: add, drop: drop, knowing: knowing);
  }

  void _set(VoidCallback f) {
    setState(f);
    touched();
  }

  void _delete() {
    _deleted = true;
    final had = !_fresh, messenger = ScaffoldMessenger.of(context), a = ark, id = widget.id;
    widget.onDone();
    if (!had) return;
    _last.then((_) => a.delete('note', id));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: const Text('Note deleted.'), duration: const Duration(seconds: 8), persist: false, action: SnackBarAction(label: 'Undo', onPressed: () => a.restore('note', id))));
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), note = widget.note, big = widget.big;
    final where = _put == null ? (note?.place ?? 'On its own') : putName(_put!);
    final tools = Tools(sheet: _sheet);
    final hint = TextStyle(fontFamily: ark.face, fontSize: ark.letters * 1.2, fontWeight: FontWeight.w700, color: look.ink.withValues(alpha: .55));
    void write() {
      if (_reading) setState(() => _reading = false);
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _sheet.focus.requestFocus() : null);
    }

    final place = _placing
              ? TypeAhead(
                  hint: 'A verse or article',
                  autofocus: true,
                  icon: Icons.place_outlined,
                  offers: (t) => placesFor(ark, t),
                  onLeave: () => mounted ? setState(() => _placing = false) : null,
                  onPick: (_, p) => _set(() {
                    _put = p! as Put;
                    _mark = null;
                    _placing = false;
                  }),
                )
              : Tooltip(message: 'Where it belongs', child: Pill(where, icon: Icons.place_outlined, onTap: () => setState(() => _placing = true)));
    final buttons = Row(mainAxisSize: MainAxisSize.min, children: [
      ...widget.actions,
      if (big) ReadOrWrite(reading: _reading, onChanged: (r) => r ? setState(() => _reading = true) : write()),
      IconButton(tooltip: 'Delete note', icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete),
      IconButton(tooltip: 'Done', icon: const Icon(Icons.check_rounded), onPressed: widget.onDone),
    ]);
    // Side by side when there's room, or the buttons above the place.
    final head = LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 460 * MediaQuery.textScalerOf(context).scale(1)
          ? Row(children: [Expanded(child: Align(alignment: Alignment.centerLeft, child: place)), buttons])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Align(alignment: Alignment.centerRight, child: FittedBox(fit: BoxFit.scaleDown, child: buttons)), Align(alignment: Alignment.centerLeft, child: place)]),
    );
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      head,
      if (_placing && note?.mark != null && _mark != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('It leaves its highlight, which stays where it is.', style: TextStyle(fontSize: 13, color: look.ink))),
      const SizedBox(height: 8),
      if (_reading) ...[
        ReadView(ark: ark, title: _title.text, tags: _tags, rich: _sheet.rich, onWrite: write, minHeight: 260),
      ] else ...[
      TagLine(ark: ark, tags: _tags, onChanged: (t) => _set(() => _tags = t)),
      TextField(
        controller: _title,
        maxLines: null,
        textInputAction: TextInputAction.next,
        textCapitalization: TextCapitalization.sentences,
        style: hint.copyWith(color: look.ink),
        decoration: InputDecoration(border: InputBorder.none, hintText: 'Title', hintStyle: hint, contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 6)),
      ),
      if (!ark.toolsBelow) Padding(padding: const EdgeInsets.only(bottom: 10), child: tools),
      if (_before != null) _changedElsewhere(look),
      SheetField(sheet: _sheet, ark: ark, hint: 'Your note', autofocus: note == null, minHeight: big ? 260 : 80),
      if (ark.toolsBelow) Padding(padding: const EdgeInsets.only(top: 10), child: tools),
      ],
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: Dots(chosen: _colour, none: _mark == null, onPick: (c) {
          _set(() => _colour = c);
          widget.onColour?.call(c);
        })),
        ValueListenableBuilder(valueListenable: saved, builder: (context, s, _) => Text(s, style: TextStyle(fontSize: 13, color: look.ink))),
      ]),
    ]);
    // On its own page the whole page has the note's colour already.
    if (big) return Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: body);
    return Panel(colour: look.paper(_colour), padding: const EdgeInsets.fromLTRB(14, 12, 14, 12), child: body);
  }

  Widget _changedElsewhere(Look look) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
        decoration: BoxDecoration(color: look.card, borderRadius: BorderRadius.circular(16)),
        child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Its words were changed in JW Library.', style: TextStyle(fontSize: 14, color: look.ink)),
          TextButton(
            onPressed: () {
              final now = _sheet.rich.kept, old = Rich.parse(_before);
              if (old == null) return;
              _sheet.put(old);
              _set(() {
                _before = now;
                _carried = true;
              });
            },
            child: const Text('Swap with the version from before'),
          ),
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
            child: Material(
              color: reading == r ? look.fill : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: () => onChanged(r), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8), child: Icon(icon, size: 20, color: reading == r ? Colors.white : look.accent))),
            ),
          ),
        );
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(color: look.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: look.line)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [half(Icons.visibility_outlined, 'Read', true), half(Icons.edit_rounded, 'Write', false)]),
    );
  }
}

/// The words to read; a tap beside a link goes on writing.
class ReadView extends StatelessWidget {
  const ReadView({super.key, required this.ark, required this.title, required this.tags, required this.rich, required this.onWrite, this.head = 1.2, this.minHeight = 0});
  final Ark ark;
  final String title;
  final Set<String> tags;
  final Rich rich;
  final VoidCallback onWrite;
  final double head, minHeight;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), words = TextStyle(fontFamily: ark.face, fontSize: ark.letters, height: ark.spacing, color: look.ink, letterSpacing: 0);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onWrite,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (tags.isNotEmpty) Wrap(spacing: 6, runSpacing: 6, children: [for (final t in tags) Pill(t)]),
          if (title.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(0, 12, 0, 8), child: Text(title, style: words.copyWith(fontSize: ark.letters * head, height: 1.25, fontWeight: FontWeight.w700))),
          RichView(rich, style: words),
        ]),
      ),
    );
  }
}

/// A page of Ark's own, with everything the note form has and more.
class PageEditor extends StatefulWidget {
  const PageEditor({super.key, required this.ark, this.page, this.onDone});
  final Ark ark;
  final Leaf? page;

  /// Beside a list: what to do when it's deleted. Else it closes itself.
  final VoidCallback? onDone;
  @override
  State<PageEditor> createState() => _PageEditorState();
}

class _PageEditorState extends State<PageEditor> with WidgetsBindingObserver, SavesItself {
  late bool _fresh = widget.page == null;
  late final String _id = widget.page?.id ?? Ark.newId();
  late final _title = TextEditingController(text: widget.page?.title)..addListener(_typed);
  late final Sheet _sheet = Sheet(widget.page?.rich ?? Rich.plain(''), _typed);
  late String _hadTitle = widget.page?.title ?? '', _section = widget.page?.section ?? '', _hadSection = _section;
  late Set<String> _tags = {...?widget.page?.tags}, _hadTags = _tags;
  late final Map<String, int> _knowing = widget.ark.records.seen;
  final _cites = ValueNotifier<List<Cite>>(const []);
  bool _deleted = false, _sectioning = false;
  late bool _reading = widget.page != null;

  @override
  void initState() {
    super.initState();
    _look();
  }

  void _look() => _cites.value = widget.ark.cites('${_title.text}\n${_sheet.rich.text}').toSet().take(12).toList();

  void _typed() {
    if (_title.text == _hadTitle && !_sheet.changed) return;
    touched();
    _look();
  }

  @override
  void dispose() {
    lastSave();
    _title.dispose();
    _sheet.dispose();
    _cites.dispose();
    super.dispose();
  }

  @override
  Future<void> Function()? job() {
    if (_deleted) return null;
    final title = _title.text.trim(), rich = _sheet.changed ? _sheet.rich : null, section = _section;
    if (_fresh && title.isEmpty && (rich?.text ?? '').isEmpty) return null;
    final add = _tags.difference(_hadTags), drop = _hadTags.difference(_tags);
    if (!_fresh && title == _hadTitle && rich == null && section == _hadSection && add.isEmpty && drop.isEmpty) return null;
    final newTitle = _fresh || title != _hadTitle ? title : null, newSection = _fresh || section != _hadSection ? section : null;
    _fresh = false;
    _hadTitle = title;
    _hadSection = section;
    _hadTags = {..._tags};
    if (rich != null) _sheet.settled();
    return () => widget.ark.savePage(_id, title: newTitle, text: rich?.text, rich: rich?.kept, section: newSection, add: add, drop: drop, knowing: _knowing);
  }

  void _set(VoidCallback f) {
    setState(f);
    touched();
  }

  void _inSection(String s) => _set(() {
        _section = s;
        _sectioning = false;
      });

  void _delete() {
    _deleted = true;
    final had = !_fresh, messenger = ScaffoldMessenger.of(context), a = widget.ark, id = _id;
    widget.onDone == null ? Navigator.of(context).pop() : widget.onDone!();
    if (!had) return;
    _last.then((_) => a.delete('page', id));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: const Text('Page deleted.'), duration: const Duration(seconds: 8), persist: false, action: SnackBarAction(label: 'Undo', onPressed: () => a.restore('page', id))));
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), ark = widget.ark, size = ark.letters;
    final wide = MediaQuery.sizeOf(context).width >= 700, side = wide ? 28.0 : 18.0;
    final tools = Padding(padding: EdgeInsets.symmetric(horizontal: wide ? 16 : 10), child: Tools(sheet: _sheet, full: true));
    final title = TextStyle(fontFamily: ark.face, fontSize: size * 1.6, height: 1.25, fontWeight: FontWeight.w700, color: look.ink);
    void write() {
      if (_reading) setState(() => _reading = false);
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _sheet.focus.requestFocus() : null);
    }

    final sections = {for (final p in ark.study.pages) p.section}.where((s) => s.isNotEmpty && s != _section).toList()..sort();
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: widget.onDone == null,
        title: ValueListenableBuilder(valueListenable: saved, builder: (context, s, _) => Text(s, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: look.quiet))),
        actions: [ReadOrWrite(reading: _reading, onChanged: (r) => r ? setState(() => _reading = true) : write()), IconButton(tooltip: 'Delete page', icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete), const SizedBox(width: 12)],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: ark.sheet),
            child: Column(children: [
              if (!ark.toolsBelow && !_reading) tools,
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(wide ? 16 : 10, 10, wide ? 16 : 10, 10),
                  child: Panel(
                    padding: EdgeInsets.zero,
                    child: LayoutBuilder(
                      builder: (context, box) => GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: write,
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(side, 18, side, 28),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: box.maxHeight - 46),
                            child: _reading ? ReadView(ark: ark, title: _title.text, tags: _tags, rich: _sheet.rich, onWrite: write, head: 1.6) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                                if (_section.isNotEmpty && !_sectioning)
                                  Pill(_section, icon: Icons.folder_outlined, onTap: () => setState(() => _sectioning = true), onClose: () => _set(() => _section = ''))
                                else
                                  TypeAhead(
                                    key: const ValueKey('section'),
                                    hint: 'Section',
                                    icon: Icons.folder_outlined,
                                    autofocus: _sectioning,
                                    offers: (t) => [for (final s in sections.where((s) => s.toLowerCase().contains(t.toLowerCase())).take(5)) (s, null)],
                                    onLeave: () => mounted && _sectioning ? setState(() => _sectioning = false) : null,
                                    onPick: (s, _) => _inSection(s),
                                    onNew: (s) => _inSection(s),
                                  ),
                                TagLine(ark: ark, tags: _tags, onChanged: (t) => _set(() => _tags = t)),
                              ]),
                              TextField(controller: _title, maxLines: null, textInputAction: TextInputAction.next, textCapitalization: TextCapitalization.sentences, style: title, decoration: InputDecoration(border: InputBorder.none, hintText: 'Title', hintStyle: title.copyWith(color: look.quiet))),
                              ValueListenableBuilder(
                                valueListenable: _cites,
                                builder: (context, all, _) => all.isEmpty
                                    ? const SizedBox.shrink()
                                    : Padding(
                                        padding: const EdgeInsets.only(bottom: 10),
                                        child: Wrap(spacing: 6, runSpacing: 6, children: [for (final c in all) Pill(c.name, icon: Icons.menu_book_rounded, onTap: () => Go.maybeOf(context)?.cite(c))]),
                                      ),
                              ),
                              SheetField(sheet: _sheet, ark: ark, hint: 'Write. A verse such as Romans 12:2 becomes a link.', autofocus: widget.page == null, minHeight: 200),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (ark.toolsBelow && !_reading) Padding(padding: const EdgeInsets.only(bottom: 8), child: tools),
            ]),
          ),
        ),
      ),
    );
  }
}
