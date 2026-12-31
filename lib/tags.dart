import 'package:flutter/material.dart';

import 'ark.dart';
import 'follow.dart';
import 'look.dart';
import 'options.dart';
import 'parts.dart';

/// Every tag, how much it's on, and what can be done to it.
class TagsPage extends StatefulWidget {
  const TagsPage({super.key, required this.ark, this.onOpen});
  final Ark ark;

  /// Shows what has a tag.
  final ValueChanged<String>? onOpen;
  @override
  State<TagsPage> createState() => _TagsPageState();
}

class _TagsPageState extends State<TagsPage> {
  final _words = TextEditingController();
  bool _byUse = false;

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  Ark get ark => widget.ark;

  Future<void> _new() async {
    final t = await askWords(context, 'New tag', hint: 'Such as Hope', yes: 'Make it');
    if (t == null || !mounted) return;
    if (ark.tagUse.containsKey(t)) return say(context, 'There is already a tag called $t.');
    await ark.newTag(t);
  }

  Future<void> _rename(String t) async {
    final to = await askWords(context, 'Rename the tag', had: t, yes: 'Rename');
    if (to == null || to == t || !mounted) return;
    final other = ark.tagUse.keys.where((x) => x == to).firstOrNull;
    if (other != null && !await ask(context, 'Put them together?', 'There is already a tag called $to. Everything with $t gets it instead, and $t goes.', yes: 'Put together')) return;
    final undo = await ark.renameTag(t, to);
    if (mounted) say(context, other == null ? '$t is now $to.' : '$t is now part of $to.', action: 'Undo', onAction: undo);
  }

  Future<void> _delete(String t, int n) async {
    final undo = await ark.dropTag(t);
    if (mounted) say(context, n == 0 ? '$t is deleted.' : '$t is off $n ${n == 1 ? 'note' : 'notes'}. The notes stay.', action: 'Undo', onAction: undo);
  }

  @override
  Widget build(BuildContext context) => Follow(
        to: ark,
        builder: (context, _) {
          final look = Look.of(context), use = ark.tagUse, q = _words.text.trim().toLowerCase();
          final all = use.keys.where((t) => t.toLowerCase().contains(q)).toList()
            ..sort((a, b) => _byUse && use[a] != use[b] ? use[b]!.compareTo(use[a]!) : a.toLowerCase().compareTo(b.toLowerCase()));
          return Scaffold(
            appBar: AppBar(title: const Whole(Text('Tags')), actions: [FilledButton.icon(onPressed: _new, icon: const Icon(Icons.add_rounded, size: 19), label: const Text('New tag')), const SizedBox(width: 12)]),
            body: SafeArea(
              top: false,
              child: Narrow(children: [
                Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 10), child: SearchPill(hint: 'Find a tag', controller: _words, onChanged: (_) => setState(() {}))),
                Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Segments(chosen: _byUse, all: const [(false, 'A to Z', null), (true, 'Most used', null)], onPick: (v) => setState(() => _byUse = v))),
                if (all.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text(use.isEmpty ? 'No tags yet. They go on notes and studies, and to JW Library with its notes.' : 'No tag has that in it.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet))),
                if (all.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Panel(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(children: [
                        for (final t in all)
                          Held(title: () => t, all: () => [
                            if (widget.onOpen != null && use[t] != 0) Opt(Icons.search_rounded, 'Show what has it', () => widget.onOpen!(t)),
                            Opt(Icons.edit_outlined, 'Rename', () => _rename(t)),
                            null,
                            Opt(Icons.delete_outline_rounded, 'Delete', () => _delete(t, use[t]!), grave: true),
                          ], child: Line(
                            icon: Icons.tag_rounded,
                            title: t,
                            under: use[t] == 0 ? 'Not on anything' : 'On ${use[t]}',
                            onTap: widget.onOpen == null || use[t] == 0 ? () => _rename(t) : () => widget.onOpen!(t),
                            end: Row(mainAxisSize: MainAxisSize.min, children: [
                              IconButton(tooltip: 'Rename $t', icon: Icon(Icons.edit_outlined, size: 20, color: look.quiet), onPressed: () => _rename(t)),
                              IconButton(tooltip: 'Delete $t', icon: Icon(Icons.delete_outline_rounded, size: 21, color: look.quiet), onPressed: () => _delete(t, use[t]!)),
                            ]),
                          )),
                      ]),
                    ),
                  ),
                const SizedBox(height: 24),
              ]),
            ),
          );
        },
      );
}
