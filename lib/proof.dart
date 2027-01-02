import 'package:flutter/material.dart' hide Tab;

import 'ark.dart';
import 'go.dart';
import 'jw/place.dart';
import 'look.dart';
import 'parts.dart';
import 'recount.dart';
import 'study.dart' show books;
import 'vault/change.dart';

/// Whether highlights are on their words, proven by JW Library itself: a note
/// made on a highlight gets the highlighted words as its title there. So those
/// words can be laid beside the ones Ark puts the colour on.

enum Fits { right, wrong, unsure }

String _bare(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

/// [title] beside the words [shown] in a paragraph [whole]. A title someone
/// wrote says nothing; one that stands in the paragraph, but not where the
/// colour is, says it's wrong.
Fits fits(String title, String? shown, String whole) {
  final t = _bare(title), s = _bare(shown ?? '');
  if (t.isEmpty) return Fits.unsure;
  if (t == s) return Fits.right;
  // The paragraph's number is left out of the title.
  if (s.replaceFirst(RegExp(r'^\d+'), '') == t) return Fits.right;
  // What JW Library wrote has the paragraph's own letters, large ones too.
  final exact = RegExp(r'[^\p{L}\p{N}]', unicode: true);
  if (!whole.replaceAll(exact, '').contains(title.replaceAll(exact, ''))) return Fits.unsure;
  if (t.length < 8 || !title.trim().contains(' ') || !_bare(whole).contains(t)) return Fits.unsure;
  // Cut short, or shortened by hand.
  return s.contains(t) ? Fits.unsure : Fits.wrong;
}

class Misplaced {
  const Misplaced(this.at, this.paragraph, this.where, this.title, this.shown);
  final Place at;
  final int paragraph;
  final String where, title, shown;
}

class Proof {
  int right = 0, unread = 0;
  final wrong = <Misplaced>[];
}

/// Goes over every highlight that has such a note. [step] hears how far it is
/// and answers whether to go on.
Future<Proof> prove(Ark ark, bool Function(double, Proof) step) async {
  final out = Proof(), count = ark.counting.count, old = OldWords(ark.records), waiting = {for (final l in old.places.values) for (final r in l) r.id};
  final by = <String, List<(Record, Record)>>{};
  for (final n in ark.records.of('note')) {
    final m = ark.records['mark/${n['mark']}'];
    // Only what a JW Library numbered proves anything.
    if (n.gone || m == null || m.gone || '${n['title'] ?? ''}'.trim().isEmpty || m['place'] is! String || waiting.contains(m.id) || !m.writers.keys.any((w) => w.contains('.'))) continue;
    if (((m['words'] as List?) ?? const []).isEmpty) continue;
    (by['${m['place']}'] ??= []).add((n, m));
  }
  // The Bible first: that's here already.
  final places = by.keys.toList()..sort((a, b) => (Place.parse(a).isBible ? 0 : 1) - (Place.parse(b).isBible ? 0 : 1));
  for (final (i, key) in places.indexed) {
    if (!step(i / places.length, out)) return out;
    final at = Place.parse(key);
    Map<int, Paragraph> text = const {};
    if (at.isBible) {
      final b = ark.bible;
      if (b != null && at.chapter != null && b.same(at.symbol, at.language)) text = {for (final e in b.chapter(at.book!, at.chapter!).entries) e.key: (text: e.value, skip: null)};
    } else if (at.document != null) {
      try {
        // In its turn like everything in bulk: it rests with the phone in a pocket.
        final a = await ark.shelf.hands.take(() async => ark.shelf.article(await ark.shelf.open(at.publication), at.document!));
        if (!step(i / places.length, out)) return out;
        text = {for (final b in a.blocks) if (b.pid case final n? when b.runs.isNotEmpty) n: (text: b.text, skip: b.skip)};
      } catch (_) {
        // No connection, or jw.org doesn't have it this way.
      }
    }
    for (final (n, m) in by[key]!) {
      final parts = (m['words']! as List).cast<List<Object?>>(), whole = StringBuffer(), shown = StringBuffer();
      var here = true;
      for (final w in parts) {
        final p = text[w[1]];
        if (p == null) {
          here = false;
          break;
        }
        final s = count.span(p.text, w[2] as int? ?? 0, w[3] as int? ?? -1, skip: p.skip);
        whole.write('${_seen(p, 0, p.text.length)} ');
        if (s != null) shown.write('${_seen(p, s.$1, s.$2)} ');
      }
      if (!here) {
        out.unread++;
        continue;
      }
      switch (fits('${n['title']}', '$shown', '$whole')) {
        case Fits.right:
          out.right++;
        case Fits.wrong:
          final p = parts.first[1]! as int;
          out.wrong.add(Misplaced(at, p, at.isBible ? '${books[at.book! - 1].name} ${at.chapter}:$p' : [?ark.study.titles[key], publicationNameOf(at)].join(', '), '${n['title']}'.trim(), '$shown'.trim()));
        case Fits.unsure:
      }
    }
    await Future<void>.delayed(Duration.zero);
  }
  step(1, out);
  return out;
}

/// Without a footnote's star.
String _seen(Paragraph p, int from, int to) => [for (var i = from; i < to; i++) if (!(p.skip?.call(i) ?? false)) p.text[i]].join();

/// Settings, Safety.
class ProofPage extends StatefulWidget {
  const ProofPage({super.key, required this.ark});
  final Ark ark;
  @override
  State<ProofPage> createState() => _ProofPageState();
}

class _ProofPageState extends State<ProofPage> {
  Proof? _proof;
  double? _far;
  bool _stop = false, _done = false;

  @override
  void dispose() {
    _stop = true;
    super.dispose();
  }

  Future<void> _go() async {
    setState(() {
      _stop = _done = false;
      _far = 0;
    });
    await widget.ark.recount(again: true);
    if (!mounted) return;
    final p = await prove(widget.ark, (far, p) {
      if (mounted) {
        setState(() {
          _far = far;
          _proof = p;
        });
      }
      return !_stop;
    });
    if (!mounted) return;
    setState(() {
      _proof = p;
      _far = null;
      _done = !_stop;
    });
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), p = _proof, quiet = TextStyle(fontSize: 15, height: 1.45, color: look.quiet), green = look.dark ? const Color(0xff7fd1a0) : const Color(0xff2f7d55);
    String n(int n) => n == 1 ? '1 highlight' : '$n highlights';
    return Scaffold(
      appBar: AppBar(title: const Whole(Text('Are highlights in place?'))),
      body: Narrow(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('JW Library gives a note on a highlight the highlighted words as its title. Ark lays those beside the words it colours itself, in the Bible and in every publication.', style: TextStyle(fontSize: 15.5, height: 1.5, color: look.ink)),
              const SizedBox(height: 14),
              if (_far case final far?) ...[
                ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: far, minHeight: 7)),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(child: Text('${(far * 100).floor()}%. Articles that aren\'t here yet are fetched, bit by bit. Ark has to stay open.', style: quiet)),
                  TextButton(onPressed: () => setState(() => _stop = true), child: const Text('Stop')),
                ]),
              ] else
                FilledButton.icon(onPressed: _go, icon: const Icon(Icons.fact_check_outlined, size: 20), label: Text(p == null ? 'Check them' : 'Check again')),
              if (p != null) ...[
                const SizedBox(height: 14),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(p.wrong.isNotEmpty ? Icons.error_outline_rounded : p.right > 0 ? Icons.check_circle_rounded : Icons.info_outline_rounded, color: p.wrong.isEmpty && p.right > 0 ? green : look.accent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      p.right + p.wrong.length == 0
                          ? (_done ? 'There are no highlights with such a note to go by.' : 'Nothing to go by yet.')
                          : p.wrong.isEmpty
                              ? '${n(p.right)} compared, and ${p.right == 1 ? 'it\'s' : 'all are'} on the very words JW Library has.'
                              : '${p.right} of ${p.right + p.wrong.length} are on the very words JW Library has. The others are below: send Claude a picture of them.',
                      style: TextStyle(fontSize: 16, height: 1.45, fontWeight: FontWeight.w700, color: look.ink),
                    ),
                  ),
                ]),
                if (p.unread > 0) Padding(padding: const EdgeInsets.only(top: 8), child: Text('${n(p.unread)} couldn\'t be looked at: the text isn\'t here, or there\'s no connection.', style: quiet)),
              ],
            ]),
          ),
        ),
        if (p != null && _far == null)
          for (final w in p.wrong.take(100))
            Line(
              title: w.where,
              under: 'JW Library: ${w.title}\nArk: ${w.shown.isEmpty ? '(nothing)' : w.shown}',
              onTap: () => w.at.isBible ? Go.of(context).verse(w.at.book!, w.at.chapter ?? 1, w.paragraph) : Go.of(context).document(w.at.publication, w.at.document!, paragraph: w.paragraph),
            ),
      ]),
    );
  }
}
