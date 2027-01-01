import 'package:flutter/material.dart';

import 'ark.dart';
import 'motion.dart';
import 'options.dart';
import 'parts.dart';
import 'rich.dart';
import 'study.dart';
import 'times.dart';

/// What a new study can start from: headings that are there already.
class Pattern {
  const Pattern(this.id, this.name, this.icon, this.rich, {this.own = false});
  final String id, name;
  final IconData icon;
  final Rich rich;

  /// Made from a study of one's own.
  final bool own;
}

const _own = 'pattern:';

Rich _made(List<(String, String)> lines) => Rich([
      for (final (kind, words) in lines)
        RichLine([if (words.isNotEmpty) Piece(words, const {})], switch (kind) { 'h' => const {'header': 2}, '-' => const {'list': 'bullet'}, '?' => const {'list': 'unchecked'}, _ => const {} }),
    ]);

/// The ones Ark brings. In a talk the headings have minutes: that's what Give the
/// talk goes by.
final _brought = [
  Pattern('talk', 'Talk', Icons.record_voice_over_outlined, _made(const [('h', 'Introduction (1 min)'), ('', ''), ('h', 'First point (4 min)'), ('', ''), ('h', 'Second point (4 min)'), ('', ''), ('h', 'Conclusion (1 min)'), ('', '')])),
  Pattern('personal', 'Personal study', Icons.local_library_outlined, _made(const [('h', 'What I want to know'), ('', ''), ('h', 'What I found'), ('-', ''), ('h', 'What it says about Jehovah'), ('', ''), ('h', 'What I can do with it'), ('?', '')])),
  Pattern('part', 'Meeting part', Icons.groups_outlined, _made(const [('h', 'What it\'s about'), ('', ''), ('h', 'Main points'), ('-', ''), ('h', 'Questions to ask'), ('-', ''), ('h', 'To finish with'), ('', '')])),
  Pattern('research', 'Research', Icons.travel_explore_rounded, _made(const [('h', 'The question'), ('', ''), ('h', 'What the Bible says'), ('-', ''), ('h', 'What the publications say'), ('-', ''), ('h', 'The answer'), ('', '')])),
];

/// Ark's, and those made here or on another device.
List<Pattern> patternsOf(Ark ark) => [
      ..._brought,
      ...[
        for (final r in ark.records.of('setting'))
          if (r.id.startsWith(_own) && r['on'] == true)
            if (Rich.parse(r['rich']) case final Rich rich) Pattern(r.id.substring(_own.length), '${r['name'] ?? ''}', Icons.history_edu_rounded, rich, own: true),
      ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
    ];

/// Only what a study is built of: its headings and the times in them, with room
/// under each.
Rich bones(Rich r) => Rich([
      for (final l in r.lines)
        if (l.part == null && l.words.trim().isNotEmpty && (l.block['header'] != null || (timeOf(l.words)?.last ?? false))) ...[l, RichLine([], const {})],
    ]);

/// Makes one of [page]. What it's called, and how much of it, is asked.
Future<void> makePattern(BuildContext context, Ark ark, Leaf page) async {
  final got = await pop<(String, bool)>(context: context, builder: (_) => _Make(page.title.trim(), bones(page.rich).lines.isNotEmpty));
  if (got == null) return;
  final id = Ark.newId(), rich = got.$2 ? page.rich : bones(page.rich);
  await ark.save([(kind: 'setting', id: '$_own$id', fields: {'on': true, 'name': got.$1, 'rich': rich.kept})]);
  if (context.mounted) say(context, 'New study offers it now.');
}

class _Make extends StatefulWidget {
  const _Make(this.name, this.heads);
  final String name;

  /// Whether there are any headings to take.
  final bool heads;
  @override
  State<_Make> createState() => _MakeState();
}

class _MakeState extends State<_Make> {
  late final _c = TextEditingController(text: widget.name)..selection = TextSelection(baseOffset: 0, extentOffset: widget.name.length);
  late bool _all = !widget.heads;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _done() => _c.text.trim().isEmpty ? null : Navigator.pop(context, (_c.text.trim(), _all));

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Make a pattern of this'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(contextMenuBuilder: wordMenu, controller: _c, autofocus: true, textCapitalization: TextCapitalization.sentences, onSubmitted: (_) => _done(), decoration: const InputDecoration(hintText: 'What to call it')),
          if (widget.heads) ...[
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final (v, n) in const [(false, 'Only its headings'), (true, 'All of it')]) Pill(n, on: _all == v, onTap: () => setState(() => _all = v))]),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _done, child: const Text('Make it')),
        ],
      );
}

/// Over a new study, as long as nothing is written in it: blank first.
class PatternRow extends StatelessWidget {
  const PatternRow({super.key, required this.ark, required this.now, required this.onPick});
  final Ark ark;

  /// The one that's there; null for a blank page.
  final Pattern? now;
  final ValueChanged<Pattern?> onPick;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ark,
        builder: (context, _) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            Pill('Blank', icon: Icons.insert_drive_file_outlined, on: now == null, onTap: () => onPick(null)),
            for (final p in patternsOf(ark)) ...[
              const SizedBox(width: 6),
              if (p.own)
                Held(
                  title: () => p.name,
                  all: () => [
                    Opt(Icons.delete_outline_rounded, 'Delete this pattern', () async {
                      await ark.save([(kind: 'setting', id: '$_own${p.id}', fields: {'on': false})]);
                      if (context.mounted) say(context, 'Pattern deleted.', action: 'Undo', onAction: () => ark.save([(kind: 'setting', id: '$_own${p.id}', fields: {'on': true})]));
                    }, grave: true),
                  ],
                  child: _pill(p),
                )
              else
                _pill(p),
            ],
          ]),
        ),
      );

  Widget _pill(Pattern p) => Pill(p.name, icon: p.icon, on: now?.id == p.id, onTap: () => onPick(p));
}
