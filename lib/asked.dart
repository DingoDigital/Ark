import 'package:flutter/material.dart' hide Tab;

import 'ark.dart';
import 'follow.dart';
import 'go.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart';
import 'reading.dart';
import 'rich.dart';
import 'study.dart';

/// A line marked as a question, in a note or a study.
class Ask {
  Ask(this.home, this.line, this.words, this.answer, this.done);

  /// A [Note] or a [Leaf].
  final Object home;

  /// Which line of it.
  final int line;
  final String words;

  /// What stands under it: everything up to an empty line, a heading or the next one.
  final Rich? answer;
  final bool done;

  static bool isAsk(Object? list) => list == 'ask' || list == 'asked';

  /// What's in question anywhere, the newest note first.
  static List<Ask> of(Study study) => [
        for (final n in study.notes) if (_maybe(n.kept)) ..._in(n, n.rich.rich),
        for (final p in study.pages) if (_maybe(p.kept)) ..._in(p, p.rich),
      ];

  // Reading what a note looks like takes time, so only those that can have one.
  static bool _maybe(String? kept) => kept != null && kept.contains('"ask');

  static Iterable<Ask> _in(Object home, Rich rich) sync* {
    final all = rich.lines;
    for (final (i, l) in all.indexed) {
      final list = l.block['list'];
      if (!isAsk(list) || l.words.trim().isEmpty) continue;
      final under = all.skip(i + 1).takeWhile((l) => l.part == null && l.words.trim().isNotEmpty && l.block['header'] == null && !isAsk(l.block['list'])).toList();
      yield Ask(home, i, l.words.trim(), under.isEmpty ? null : Rich(under), list == 'asked');
    }
  }

  /// Answered, or open again. The note is looked at anew: it can have changed.
  Future<void> turn(Ark ark) async {
    final now = switch (home) { final Note n => ark.study.notes.where((x) => x.id == n.id).firstOrNull?.rich.rich, final Leaf p => ark.study.page(p.id)?.rich, _ => null };
    final l = now?.lines.elementAtOrNull(line);
    if (now == null || l == null || l.words.trim() != words || !isAsk(l.block['list'])) return;
    now.lines[line] = RichLine(l.pieces, {...l.block, 'list': done ? 'ask' : 'asked'});
    return switch (home) { final Note n => ark.saveNote(n.id, text: now.text, rich: now.kept), _ => ark.savePage((home as Leaf).id, text: now.text, rich: now.kept) };
  }
}

/// The sign before a question: a question mark, and a light once it's answered.
class AskSign extends StatelessWidget {
  const AskSign(this.done, {super.key, required this.size});
  final bool done;
  final double size;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Semantics(
      label: done ? 'Answered' : 'To look up',
      child: AnimatedSwitcher(
        duration: takes(context, 260),
        switchInCurve: Curves.easeOutBack,
        transitionBuilder: (child, t) => ScaleTransition(scale: t, child: child),
        child: Container(
          key: ValueKey(done),
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: done ? look.ink.withValues(alpha: .1) : look.accent),
          child: Icon(done ? Icons.lightbulb_rounded : Icons.question_mark_rounded, size: size * .68, color: done ? look.quiet : look.dark ? look.card : Colors.white),
        ),
      ),
    );
  }
}

/// On Home, as long as something is open.
class AskCard extends StatelessWidget {
  const AskCard({super.key, required this.ark});
  final Ark ark;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), open = ark.study.asks.where((a) => !a.done).toList();
    if (open.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Panel(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Line(icon: Icons.question_mark_rounded, tone: 3, title: open.length == 1 ? '1 thing to look up' : '${open.length} things to look up', under: open.first.words, end: Icon(Icons.chevron_right_rounded, color: look.quiet), onTap: () => openAsks(context, ark)),
      ),
    );
  }
}

void openAsks(BuildContext context, Ark ark) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Go.pass(context, AsksPage(ark: ark)))).ignore();

class AsksPage extends StatelessWidget {
  const AsksPage({super.key, required this.ark});
  final Ark ark;

  void _open(BuildContext context, Ask a) => switch (a.home) {
        final Note n => Go.of(context).note(n),
        final Leaf p when p.sticky => Go.of(context).sticky(p),
        _ => Go.of(context).page(a.home as Leaf),
      };

  Widget _one(BuildContext context, Ask a) {
    final look = Look.of(context), where = switch (a.home) { final Note n => [n.place, if (n.title.isNotEmpty) n.title].where((s) => s.isNotEmpty).join(', '), _ => (a.home as Leaf).name };
    return Panel(
      key: ValueKey((a.home, a.line)),
      padding: EdgeInsets.zero,
      onTap: () => _open(context, a),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconButton(tooltip: a.done ? 'Still open' : 'Answered', padding: const EdgeInsets.fromLTRB(16, 16, 10, 16), onPressed: () => a.turn(ark), icon: AskSign(a.done, size: 24)),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 16, 18, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Cited(a.words, style: TextStyle(fontFamily: serif, fontSize: 18, height: 1.35, fontWeight: FontWeight.w700, color: a.done ? look.quiet : look.ink)),
              if (a.answer case final said?) Padding(padding: const EdgeInsets.only(top: 6), child: RichView(said, style: TextStyle(fontFamily: serif, fontSize: 16, height: 1.45, color: look.ink))),
              const SizedBox(height: 4),
              Text(where, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: look.quiet)),
            ]),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Follow(
        to: ark,
        builder: (context, _) {
          final look = Look.of(context), all = ark.study.asks, open = [for (final a in all) if (!a.done) a], done = [for (final a in all) if (a.done) a];
          return Scaffold(
            appBar: AppBar(title: const Text('To look up')),
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                  if (open.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 12, 8, 20),
                      child: Text(done.isEmpty ? 'Mark a line in a note as a question, with the question mark in the bar over the keyboard. It waits here until you\'ve found the answer.' : 'Nothing open. Everything has an answer.', style: TextStyle(fontSize: 16, height: 1.45, color: look.quiet)),
                    ),
                  for (final a in open) Padding(padding: const EdgeInsets.only(bottom: 12), child: _one(context, a)),
                  if (done.isNotEmpty) ...[
                    const Heading('Answered'),
                    for (final a in done) Padding(padding: const EdgeInsets.only(bottom: 12), child: _one(context, a)),
                  ],
                ]),
              ),
            ),
          );
        },
      );
}
