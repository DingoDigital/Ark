import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ark.dart';
import '../look.dart';
import '../motion.dart';
import '../parts.dart';
import '../rich.dart';
import '../study.dart';
import '../jw/place.dart' show isOwnPlace;
import 'given.dart';
import 'pdf.dart';
import 'words.dart';

/// Prints a study or sticky note, or makes a file of it.
Future<void> shareLeaf(BuildContext context, Ark ark, Leaf p) => _share(context, ark, p.name, p.title, p.rich);

Future<void> shareNote(BuildContext context, Ark ark, Note n) {
  final where = sharedPlace(n);
  return _share(context, ark, n.title.isEmpty ? where : n.title, n.title, n.rich.rich, about: [if (where.isNotEmpty && n.at != null) where]);
}

/// Where a note stands, as others may know it: a file of his own isn't named.
String sharedPlace(Note n) => n.at != null && isOwnPlace(n.at!.publication) ? 'From a file of mine' : n.where;

Future<void> _share(BuildContext context, Ark ark, String name, String title, Rich rich, {List<String> about = const []}) => lift<void>(context: context, builder: (_) => ShareSheet(ark: ark, name: name, title: title, rich: rich, about: about));

/// The kinds of file, and what each is good for.
enum Kind {
  pdf('PDF', 'pdf', 'Looks the same everywhere. For printing and reading.'),
  word('Word', 'docx', 'To go on writing in Word or Google Docs.'),
  page('Web page', 'html', 'Opens in any browser, on a phone as well.'),
  text('Text', 'txt', 'Only the words, for a message or anywhere else.');

  const Kind(this.name, this.type, this.about);
  final String name, type, about;
}

class ShareSheet extends StatefulWidget {
  const ShareSheet({super.key, required this.ark, required this.name, required this.title, required this.rich, this.about = const []});
  final Ark ark;
  final String name, title;
  final Rich rich;
  final List<String> about;
  @override
  State<ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<ShareSheet> {
  late Kind _kind = Kind.values[widget.ark.choice('share as', 0).clamp(0, 3)];
  late int _size = widget.ark.choice('share size', 0).clamp(0, 2);

  /// What's being done, while it is.
  String _busy = '';
  Ark get ark => widget.ark;

  Future<Uint8List> _file(Kind k) async {
    final g = await give(ark, widget.title, widget.rich, about: widget.about);
    return switch (k) {
      Kind.pdf => await asPdf(g, scale: const [1.0, 1.25, 1.6][_size]),
      Kind.word => await wordFile(g),
      Kind.page => await pageFile(g),
      Kind.text => utf8.encode(asText(g)),
    };
  }

  Future<void> _do(String what, Future<bool> Function() work, [String done = '']) async {
    if (_busy.isNotEmpty) return;
    setState(() => _busy = what);
    final page = Navigator.of(context), told = ScaffoldMessenger.of(context);
    String? wrong;
    var well = false;
    try {
      well = await work();
    } on PlatformException catch (e) {
      wrong = e.message ?? 'That didn\'t work.';
    } catch (_) {
      wrong = 'The file couldn\'t be made.';
    }
    if (mounted) setState(() => _busy = '');
    if (wrong != null || well && done.isNotEmpty) {
      told
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(wrong ?? done)));
    }
    if (well && mounted) page.pop();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), quiet = TextStyle(fontSize: 14, height: 1.4, color: look.quiet), name = fileName(widget.name), phone = ark.native.shares;
    final stays = widget.rich.lines.any((l) => [l.part, ...l.pieces.map((p) => p.part)].any((p) => p is Pin || p is NotePart || p is ScrollPart || p is ClipPart));
    Widget spin(String what, IconData icon) => _busy == what ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.4)) : Icon(icon, size: 20);
    final save = _busy.isEmpty ? () => _do('save', () async => ark.native.save('$name.${_kind.type}', await _file(_kind)), 'Saved.') : null;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Print or share', style: TextStyle(fontFamily: round, fontSize: 21, fontWeight: FontWeight.w800, color: look.ink)),
          const SizedBox(height: 2),
          Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: quiet),
          const SizedBox(height: 16),
          Segments<Kind>(all: [for (final k in Kind.values) (k, k.name, null)], chosen: _kind, onPick: (k) {
            setState(() => _kind = k);
            ark.choose('share as', k.index);
          }),
          Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 0), child: Swap(align: Alignment.centerLeft, child: Text(_kind.about, key: ValueKey(_kind), style: quiet))),
          Morph(
            child: _kind != Kind.pdf ? const SizedBox(width: double.infinity) : Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('Letters', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: look.ink)),
                for (final (i, n) in const ['Usual', 'Large', 'Very large'].indexed)
                  Pill(n, on: _size == i, onTap: () {
                    setState(() => _size = i);
                    ark.choose('share size', i);
                  }),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 18),
            child: Text('The file isn\'t encrypted: whoever has it can read it.${stays ? ' Sticky notes, and links to other studies and recordings, stay in Ark.' : ''}', style: quiet),
          ),
          Wrap(alignment: WrapAlignment.end, spacing: 10, runSpacing: 10, children: [
            OutlinedButton.icon(onPressed: _busy.isEmpty ? () => _do('print', () async => ark.native.print(name, await _file(Kind.pdf))) : null, icon: spin('print', Icons.print_outlined), label: const Text('Print')),
            if (phone) ...[
              OutlinedButton.icon(onPressed: save, icon: spin('save', Icons.save_alt_rounded), label: const Text('Save')),
              FilledButton.icon(onPressed: _busy.isEmpty ? () => _do('share', () async => ark.native.share('$name.${_kind.type}', await _file(_kind))) : null, icon: spin('share', Icons.share_rounded), label: const Text('Share')),
            ] else
              FilledButton.icon(onPressed: save, icon: spin('save', Icons.save_alt_rounded), label: const Text('Save')),
          ]),
        ]),
      ),
    );
  }
}
