import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' show BlockEmbed, ChangeSource, EmbedBuilder, EmbedContext, QuillController;

import 'ark.dart';
import 'bubble.dart';
import 'go.dart';
import 'loose.dart';
import 'look.dart';
import 'motion.dart';
import 'near.dart';
import 'options.dart';
import 'parts.dart';
import 'player.dart';
import 'reading.dart';
import 'rich.dart';
import 'slips.dart';

/// What a study holds besides words, to look at and to change: pictures,
/// tables, and studies inside it.
class PartView extends StatelessWidget {
  const PartView(this.part, {super.key, required this.style, this.onChange, this.onDrop, this.home = '', this.at, this.onLook});

  /// While writing: a note the other way, all of it or only a link.
  final VoidCallback? onLook;

  /// Where it stands in what's written.
  final int Function()? at;
  final Part part;
  final TextStyle style;

  /// While writing: the changed one, or that it goes.
  final ValueChanged<Part>? onChange;
  final VoidCallback? onDrop;

  /// The study it's in.
  final String home;

  @override
  Widget build(BuildContext context) => switch (part) {
        final Picture p => _PictureView(p, style: style, onChange: onChange, onDrop: onDrop),
        final TablePart t => _TableView(t, style: style, onChange: onChange, onDrop: onDrop),
        final ClipPart c => Gripped.on(context, ClipCard(id: c.id, onDrop: onDrop)),
        final Bubble b => Gripped.on(context, BubbleView(b, size: style.fontSize!, at: at)),
        final Pin p => PinView(p, size: style.fontSize!, writing: onDrop != null, onLook: onLook),
        final NotePart n => Gripped.on(context, NoteCard(n.id, style: style, writing: onDrop != null, onLook: onLook)),
        Newfangled() => Gripped.on(context, const FromNewer()),
        // It lies elsewhere on the page.
        Placed() => const SizedBox.shrink(),
        final ScrollPart s => Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Gripped.on(context, ScrollLink(id: s.id, home: home, onDrop: onDrop))),
      };
}

/// The same in the editor.
class PartBuilder extends EmbedBuilder {
  const PartBuilder(this.key, {this.home = ''});
  @override
  final String key;
  final String home;

  /// A bubble or a pin stands among the words; the rest has a line to itself.
  @override
  bool get expanded => key != 'bubble' && key != 'pin' && key != 'placed' && key != '';
  @override
  WidgetSpan buildWidgetSpan(Widget widget) => WidgetSpan(alignment: PlaceholderAlignment.middle, child: widget);
  static List<EmbedBuilder> all(String home) => [for (final k in const ['picture', 'table', 'scroll', 'clip', 'bubble', 'pin', 'inside', 'placed']) PartBuilder(k, home: home)];

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final node = embedContext.node, c = embedContext.controller, part = Part.from({node.value.type: node.value.data});
    if (part == null) return const NotKept();
    if (part is Placed) return const SizedBox.shrink();
    void put(Object? with_) {
      final at = node.documentOffset;
      c.replaceText(at, 1, with_ ?? '', TextSelection.collapsed(offset: at));
    }

    final VoidCallback? turn = switch (part) {
      Pin(:final id) => () {
          final at = node.documentOffset;
          c.replaceText(at, c.document.toPlainText().substring(at + 1).startsWith(' ') ? 2 : 1, '', TextSelection.collapsed(offset: at));
          // Under the line it stood in.
          c.updateSelection(TextSelection.collapsed(offset: c.document.toPlainText().indexOf('\n', at)), ChangeSource.local);
          insertPart(c, NotePart(id));
        },
      NotePart(:final id) => () => put(blockOf(Pin(id))),
      _ => null,
    };
    final style = embedContext.textStyle, view = PartView(part, onLook: turn, style: style, home: home, at: () => node.documentOffset, onChange: (p) => put(blockOf(p)), onDrop: () => put(null));
    final page = FlowPage.of(context);
    if (page != null && part is! Pin) {
      final loose = page.loose;
      return Lifted(
        loose: loose,
        child: Gripped(make: (child) => Grip(loose: loose, part: part, at: () => node.documentOffset, onChange: (p) => put(blockOf(p)), onDrop: () => page.control!.unplace(node.documentOffset), child: child), child: PartView(part, onLook: turn, style: style, home: home, at: () => node.documentOffset, onDrop: () => put(null))),
      );
    }
    // Only its name goes along under the finger, except for a bubble or a pin.
    return Movable(
      what: (from: c, at: () => node.documentOffset),
      feedback: switch (part) { Bubble() => BubbleView(part, size: style.fontSize ?? 17, lifted: true), Pin() => PinView(part, size: (style.fontSize ?? 17) * 1.15, writing: true), _ => _Carried(part) },
      child: view,
    );
  }
}

/// What's under the finger while a larger part is dragged.
class _Carried extends StatelessWidget {
  const _Carried(this.part);
  final Part part;
  @override
  Widget build(BuildContext context) => Material(
        elevation: 10,
        borderRadius: BorderRadius.circular(20),
        color: Look.of(context).card,
        child: switch (part) {
          Picture() => const Pill('Picture', icon: Icons.image_outlined),
          TablePart() => const Pill('Table', icon: Icons.table_chart_outlined),
          NotePart() => const Pill('Note', icon: Icons.edit_note_rounded),
          ClipPart() => const Pill('Recording', icon: Icons.graphic_eq_rounded),
          Newfangled() => const FromNewer(),
          _ => const Pill('Study', icon: Icons.history_edu_rounded),
        },
      );
}

/// Where something stands that this Ark can't show yet. It isn't lost.
class FromNewer extends StatelessWidget {
  const FromNewer({super.key});
  @override
  Widget build(BuildContext context) => const Padding(padding: EdgeInsets.symmetric(vertical: 3), child: Pill('Made with a newer Ark', icon: Icons.system_update_rounded));
}

/// A picture from a web page or another program's own thing, pasted along.
class NotKept extends StatelessWidget {
  const NotKept({super.key});
  @override
  Widget build(BuildContext context) => Text('Something here can\'t be kept. Copy the picture itself and paste it.', style: TextStyle(fontFamily: round, fontSize: 14, color: Look.of(context).quiet));
}

BlockEmbed blockOf(Part p) => BlockEmbed(p.op.keys.first, p.op.values.first! as String);

/// Puts [p] on a line of its own where the cursor is, and goes on under it.
void insertPart(QuillController c, Part p) {
  final sel = c.selection, text = c.document.toPlainText(), at = sel.isValid ? sel.end.clamp(0, c.document.length - 1) : c.document.length - 1;
  var to = at;
  // Before what lies free there, which belongs to the words after it.
  if (c is PageControl) to = c.before(to);
  if (to > 0 && text[to - 1] != '\n') {
    c.document.insert(to, '\n');
    to++;
  }
  c.document.insert(to, blockOf(p));
  if (to < at || to + 1 >= c.document.length - 1 || text.substring(at, at + 1) != '\n') c.document.insert(to + 1, '\n');
  c.updateSelection(TextSelection.collapsed(offset: (to + 2).clamp(0, c.document.length - 1)), ChangeSource.local);
}

void lookAt(BuildContext context, Picture p) {
  final ark = Go.of(context).ark;
  Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black87,
        barrierDismissible: true,
        pageBuilder: (context, _, _) => Stack(children: [
          Positioned.fill(child: InteractiveViewer(maxScale: 6, child: Center(child: _Shown(ark, p, BoxFit.contain)))),
          SafeArea(child: Align(alignment: Alignment.topRight, child: Padding(padding: const EdgeInsets.all(12), child: IconButton.filledTonal(tooltip: 'Close', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded))))),
        ]),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ));
}

/// A picture that's opened once and held while it's near the screen, and not
/// drawn out larger than it's shown: [wide] of the page, or all of it.
class _Shown extends StatefulWidget {
  const _Shown(this.ark, this.p, this.fit, {this.wide});
  final Ark ark;
  final Picture p;
  final BoxFit fit;
  final double? wide;
  @override
  State<_Shown> createState() => _ShownState();
}

class _ShownState extends State<_Shown> {
  Uint8List? _bytes;
  var _missing = false, _asking = false;

  @override
  void initState() {
    super.initState();
    widget.ark.addListener(_again);
    _open();
  }

  @override
  void didUpdateWidget(_Shown old) {
    super.didUpdateWidget(old);
    if (old.p.file == widget.p.file) return;
    _bytes = null;
    _missing = _asking = false;
    _open();
  }

  @override
  void dispose() {
    widget.ark.removeListener(_again);
    super.dispose();
  }

  // It may have come from the other device by now.
  void _again() => _missing && !_asking ? _open() : null;

  void _open() {
    final file = widget.p.file;
    _asking = true;
    void done(Uint8List? b) {
      if (!mounted || widget.p.file != file) return;
      _asking = false;
      if (b == null && _missing) return;
      setState(() => (_bytes = b, _missing = b == null));
    }

    widget.ark.picture(file).then(done, onError: (_) => done(null));
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), b = _bytes, wide = widget.wide;
    if (b == null) return ColoredBox(color: look.soft, child: _missing ? Center(child: Padding(padding: const EdgeInsets.all(12), child: Text('On its way from your other device', textAlign: TextAlign.center, style: TextStyle(fontFamily: round, fontSize: 14, color: look.quiet)))) : null);
    // In steps, so pulling it larger doesn't draw it out anew each time.
    final dots = wide == null ? null : ((wide * MediaQuery.devicePixelRatioOf(context)) / 200).ceil() * 200;
    return Image.memory(b, fit: widget.fit, cacheWidth: dots != null && dots < widget.p.w ? dots : null, gaplessPlayback: true, semanticLabel: widget.p.caption.isEmpty ? 'Picture' : widget.p.caption);
  }
}

/// The same on a page: only while it's near the screen.
Widget _onPage(BuildContext context, Ark ark, Picture p, double wide) => Near(builder: (context, near) => near ? _Shown(ark, p, BoxFit.cover, wide: wide) : ColoredBox(color: Look.of(context).soft));

/// Gives back the changed picture, true to take it out, or null.
Future<Object?> askPicture(BuildContext context, Picture p, {bool sizes = true}) => pop<Object>(context: context, builder: (_) => _PictureSheet(p, sizes));

/// Something that lies free on the page: as wide as it's given, without room
/// of its own around it.
class LaidView extends StatelessWidget {
  const LaidView(this.part, {super.key, required this.style, this.home = '', this.wide = true});
  final Part part;
  final TextStyle style;
  final String home;

  /// Whether it has a width of its own; if not it's as wide as it needs.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), ark = Go.maybeOf(context)?.ark;
    if (ark == null) return const SizedBox.shrink();
    switch (part) {
      case final Picture p:
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          GestureDetector(
            onTap: () => lookAt(context, p),
            child: ClipRRect(borderRadius: BorderRadius.circular(14), child: AspectRatio(aspectRatio: p.w / p.h, child: _onPage(context, ark, p, MediaQuery.sizeOf(context).width))),
          ),
          if (p.caption.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(2, 6, 2, 0), child: Text(p.caption, style: style.copyWith(fontSize: style.fontSize! * .82, fontStyle: FontStyle.italic, color: look.quiet))),
        ]);
      case final TablePart t:
        return _TableView(t, style: style, tight: true);
      case final Bubble b:
        final view = BubbleView(b, size: style.fontSize!);
        return wide ? FittedBox(fit: BoxFit.fitWidth, child: view) : view;
      case ScrollPart(:final id):
        return ScrollLink(id: id, home: home);
      default:
        return PartView(part, style: style, home: home);
    }
  }
}

class _PictureView extends StatelessWidget {
  const _PictureView(this.p, {required this.style, this.onChange, this.onDrop});
  final Picture p;
  final TextStyle style;
  final ValueChanged<Part>? onChange;
  final VoidCallback? onDrop;

  static const _sizes = {'small': .34, 'half': .62, 'full': 1.0};

  Future<void> _change(BuildContext context) async {
    final did = await askPicture(context, p);
    if (did is Picture) onChange!(did);
    if (did == true) onDrop!();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), ark = Go.maybeOf(context)?.ark;
    if (ark == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(builder: (context, box) {
        // Never blown up past its own size, nor taller than a screen.
        final most = MediaQuery.sizeOf(context).height * .75, w = [box.maxWidth * (_sizes[p.size] ?? 1), p.w, most * p.w / p.h].reduce((a, b) => a < b ? a : b);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(children: [
            Gripped.on(context, GestureDetector(
              onTap: () => lookAt(context, p),
              child: ClipRRect(borderRadius: BorderRadius.circular(14), child: SizedBox(width: w, height: w * p.h / p.w, child: _onPage(context, ark, p, w))),
            )),
            if (onChange != null) Positioned(top: 6, right: 6, child: _Change('Change the picture', () => _change(context))),
          ]),
          if (p.caption.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(2, 6, 2, 0), child: Text(p.caption, style: style.copyWith(fontSize: style.fontSize! * .82, fontStyle: FontStyle.italic, color: look.quiet))),
        ]);
      }),
    );
  }
}

class _Change extends StatelessWidget {
  const _Change(this.name, this.tap);
  final String name;
  final VoidCallback tap;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return IconButton(tooltip: name, style: IconButton.styleFrom(backgroundColor: look.card.withValues(alpha: .92), foregroundColor: look.accent), icon: const Icon(Icons.tune_rounded, size: 20), onPressed: tap);
  }
}

class _PictureSheet extends StatefulWidget {
  const _PictureSheet(this.p, this.sizes);
  final Picture p;

  /// Lying free it's made larger by its corners.
  final bool sizes;
  @override
  State<_PictureSheet> createState() => _PictureSheetState();
}

class _PictureSheetState extends State<_PictureSheet> {
  late final _words = TextEditingController(text: widget.p.caption);
  late var _size = widget.p.size;

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Picture'),
        content: SizedBox(
          width: 380,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (widget.sizes) ...[Segments<String>(all: const [('small', 'Small', null), ('half', 'Medium', null), ('full', 'Full', null)], chosen: _size, onPick: (s) => setState(() => _size = s)),
            const SizedBox(height: 14)],
            TextField(contextMenuBuilder: wordMenu, controller: _words, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: 'Words under it', border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Take out')),
          FilledButton(onPressed: () => Navigator.pop(context, widget.p.sized(_size).says(_words.text.trim())), child: const Text('Done')),
        ],
      );
}

class _TableView extends StatelessWidget {
  const _TableView(this.t, {required this.style, this.onChange, this.onDrop, this.tight = false});
  final TablePart t;

  /// Lying free, as narrow as it was made, and without room around it.
  final bool tight;
  final TextStyle style;
  final ValueChanged<Part>? onChange;
  final VoidCallback? onDrop;

  Future<void> _change(BuildContext context) async {
    final did = await editTable(context, t);
    if (did is TablePart) onChange!(did);
    if (did == true) onDrop!();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), size = style.fontSize! * .92, words = style.copyWith(fontSize: size, height: 1.35);
    final table = LayoutBuilder(builder: (context, box) {
      final n = t.rows.first.length, least = n * MediaQuery.textScalerOf(context).scale(size) * (tight ? 3.4 : 6.2), wide = least > box.maxWidth ? least : box.maxWidth;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: wide,
          child: Table(
            border: TableBorder.symmetric(inside: BorderSide(color: look.line)),
            children: [
              for (final (i, r) in t.rows.indexed)
                TableRow(
                  decoration: BoxDecoration(color: i == 0 && t.head ? look.some : null),
                  children: [for (final c in r) Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), child: RichView(Rich.plain(c), style: i == 0 && t.head ? words.copyWith(fontWeight: FontWeight.w700) : words))],
                ),
            ],
          ),
        ),
      );
    });
    final framed = Container(
      clipBehavior: Clip.antiAlias,
      foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: look.much)),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12)),
      child: table,
    );
    if (tight) return framed;
    if (onChange == null) return Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Gripped.on(context, framed));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Semantics(button: true, label: 'Change the table', child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _change(context), child: AbsorbPointer(child: framed))),
    );
  }
}

/// Gives back the changed table, true to take it out, or null.
Future<Object?> editTable(BuildContext context, TablePart t, {bool fresh = false}) => pop<Object>(context: context, barrierDismissible: false, builder: (_) => _TableSheet(t, fresh));

class _TableSheet extends StatefulWidget {
  const _TableSheet(this.t, this.fresh);
  final TablePart t;
  final bool fresh;
  @override
  State<_TableSheet> createState() => _TableSheetState();
}

class _TableSheetState extends State<_TableSheet> {
  late final _cells = [for (final r in widget.t.rows) [for (final c in r) TextEditingController(text: c)]];
  late bool _head = widget.t.head;
  final _gone = <TextEditingController>[];
  TablePart get _now => TablePart([for (final r in _cells) [for (final c in r) c.text.trim()]], head: _head);
  late final _was = jsonEncode(_now.op);

  @override
  void initState() {
    super.initState();
    _was;
  }

  /// Back can be a slip, or meant for the keyboard: not all of it is thrown
  /// away for that.
  Future<void> _back(bool gone, Object? _) async {
    if (gone) return;
    if (jsonEncode(_now.op) == _was || await ask(context, 'Leave the table as it was?', 'What you typed in it just now goes.', yes: 'Leave it', no: 'Go on typing')) {
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    for (final c in [..._cells.expand((r) => r), ..._gone]) {
      c.dispose();
    }
    super.dispose();
  }

  void _row(int? drop) => setState(() => drop == null ? _cells.add([for (final _ in _cells.first) TextEditingController()]) : _gone.addAll(_cells.removeAt(drop)));
  void _column(int? drop) => setState(() {
        for (final r in _cells) {
          drop == null ? r.add(TextEditingController()) : _gone.add(r.removeAt(drop));
        }
      });
  void _move(int from, int to) => setState(() => _cells.insert(to, _cells.removeAt(from)));

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), big = MediaQuery.textScalerOf(context).scale(10) / 10, cell = 132.0 * big;
    Widget menu(String name, List<(String, VoidCallback?)> all) => OptButton(tooltip: name, size: 18, colour: look.quiet, all: () => [for (final (n, f) in all) if (f != null) Opt(null, n, f)]);
    return PopScope<Object>(canPop: false, onPopInvokedWithResult: _back, child: Dialog(
      insetPadding: const EdgeInsets.all(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900, maxHeight: 720),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 10, 4),
            child: Row(children: [
              Expanded(child: Text('Table', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: look.ink))),
              if (!widget.fresh) IconButton(tooltip: 'Take the table out', icon: const Icon(Icons.delete_outline_rounded), onPressed: () => Navigator.pop(context, true)),
              IconButton(tooltip: 'Leave it as it was', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(context)),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    for (var x = 0; x < _cells.first.length; x++) SizedBox(width: cell + 6, child: Align(alignment: Alignment.center, child: menu('Column ${x + 1}', [('Take this column out', _cells.first.length > 1 ? () => _column(x) : null)]))),
                  ]),
                  for (final (y, r) in _cells.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(children: [
                        for (final (x, c) in r.indexed)
                          Container(
                            key: ObjectKey(c),
                            width: cell,
                            margin: const EdgeInsets.only(right: 6),
                            child: TextField(contextMenuBuilder: wordMenu, 
                              controller: c,
                              autofocus: widget.fresh && x == 0 && y == 0,
                              minLines: 1,
                              maxLines: 4,
                              textInputAction: TextInputAction.next,
                              textCapitalization: TextCapitalization.sentences,
                              style: TextStyle(fontSize: 15, fontWeight: y == 0 && _head ? FontWeight.w800 : FontWeight.w500, color: look.ink),
                              decoration: InputDecoration(isDense: true, filled: true, fillColor: y == 0 && _head ? look.some : look.soft, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10)),
                            ),
                          ),
                        menu('Row ${y + 1}', [('Move up', y > 0 ? () => _move(y, y - 1) : null), ('Move down', y < _cells.length - 1 ? () => _move(y, y + 1) : null), ('Take this row out', _cells.length > 1 ? () => _row(y) : null)]),
                      ]),
                    ),
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 16, 14),
            child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 6, children: [
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                TextButton.icon(onPressed: _cells.length < 200 ? () => _row(null) : null, icon: const Icon(Icons.table_rows_outlined, size: 18), label: const Text('Add a row')),
                TextButton.icon(onPressed: _cells.first.length < 12 ? () => _column(null) : null, icon: const Icon(Icons.view_column_outlined, size: 18), label: const Text('Add a column')),
                TextButton.icon(onPressed: () => setState(() => _head = !_head), icon: Icon(_head ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, size: 18), label: const Text('Names on top')),
              ]),
              FilledButton(onPressed: () => Navigator.pop(context, _now), child: const Text('Done')),
            ]),
          ),
        ]),
      ),
    ));
  }
}

/// A study inside another one: tap it and you're in it.
class ScrollLink extends StatelessWidget {
  const ScrollLink({super.key, required this.id, this.home = '', this.onDrop});
  final String id, home;
  final VoidCallback? onDrop;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), go = Go.maybeOf(context);
    if (go == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: go.ark,
      builder: (context, _) {
        final ark = go.ark, p = ark.study.page(id), gone = ark.records['page/$id']?.gone ?? false, n = p == null ? 0 : ark.study.within(id).length, shut = !gone && switch (ark.records['page/$id']) { final r? => ark.hides(r), _ => false };
        return Material(
          color: look.soft,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: look.line)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: gone ? () => ark.restore('page', id) : () => go.page(p, id: id, under: home, folder: ark.study.page(home)?.section ?? ''),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              child: Row(children: [
                Icon(shut ? Icons.lock_rounded : gone ? Icons.delete_outline_rounded : Icons.history_edu_rounded, size: 21, color: gone ? look.quiet : look.accent),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(shut ? 'In a locked folder' : gone ? 'A deleted study' : p?.name ?? 'An empty study', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: round, fontSize: 16, fontWeight: FontWeight.w800, color: look.ink)),
                    Text(shut ? 'Tap to open it' : gone ? 'Tap to bring it back' : p == null ? 'Tap to write in it' : [if (p.title.isNotEmpty && p.plain.trim().isNotEmpty) glance(p.plain), if (n > 0) n == 1 ? '1 study in it' : '$n studies in it'].join('  '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: round, fontSize: 13, color: look.quiet)),
                  ]),
                ),
                if (onDrop != null && !shut && (gone || p == null)) IconButton(tooltip: 'Take this line out', icon: const Icon(Icons.close_rounded, size: 18), onPressed: onDrop) else Icon(Icons.chevron_right_rounded, color: look.quiet),
              ]),
            ),
          ),
        );
      },
    );
  }
}
