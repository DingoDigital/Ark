import 'package:flutter/material.dart';

import 'answer.dart';
import 'ark.dart';
import 'awake.dart';
import 'bubble.dart' show noteName;
import 'daily.dart' show dayKey;
import 'follow.dart';
import 'go.dart' show Go;
import 'jw/place.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart';
import 'reader/article.dart';
import 'reader/quote.dart';
import 'reader/shelf.dart';
import 'reading.dart';
import 'study.dart';
import 'writing.dart' show openJot;

/// One part of a meeting: of the workbook what has a number, of a study article
/// one question with what answers it.
class Part {
  Part(this.title, this.section, [this.pid]);
  final String title;

  /// The heading it stands under.
  final String section;

  /// The paragraph a comment goes to.
  int? pid;
  int? minutes;
  final blocks = <Block>[];

  /// Names it in what's ticked.
  String get key => pid != null ? '$pid' : blocks.where((b) => b.box.isNotEmpty).firstOrNull?.box ?? title;
  Iterable<int> get pids => {?pid, for (final b in blocks) ?b.pid};
  Iterable<String> get boxes => [for (final b in blocks) if (b.kind == BlockKind.answer) b.box];

  static final _numbered = RegExp(r'^\d{1,2}\.\s'), _long = RegExp(r'^\s*\((\d{1,3})\s*min\.?\)\s*');

  /// Nothing but how long it takes, which stands under the title already.
  static bool only(Block b) => b.kind == BlockKind.text && b.text.trim().replaceFirst(_long, '').isEmpty && b.text.trim().isNotEmpty;

  static List<Part> of(Article a, {required bool workbook}) {
    final out = <Part>[];
    Part? now;
    var section = '';
    for (final b in a.blocks) {
      if (b.kind == BlockKind.heading) continue;
      if (b.kind == BlockKind.question || b.kind == BlockKind.subheading && (workbook ? _numbered.hasMatch(b.text) : b.aside)) {
        out.add(now = Part(b.text.trim(), b.aside ? '' : section, b.kind == BlockKind.question ? null : b.pid));
      } else if (b.kind == BlockKind.subheading) {
        // Songs and the words at the beginning and the end aren't prepared.
        if (!workbook || b.text == b.text.toUpperCase() && !b.text.contains(RegExp(r'\d'))) section = b.text.trim();
        now = null;
      } else if (now != null) {
        if (b.kind == BlockKind.small && !workbook) {
          now = null;
          continue;
        }
        if (b.kind == BlockKind.text && now.minutes == null && _long.firstMatch(b.text) != null) now.minutes = int.parse(_long.firstMatch(b.text)![1]!);
        now.blocks.add(b);
        if (b.kind == BlockKind.text) now.pid ??= b.pid;
      }
    }
    return out;
  }
}

/// When the meetings are, and what's prepared for them. On all devices.
class Prep {
  const Prep(this.ark);
  final Ark ark;

  /// The day of the week, Monday being 1.
  int? day(bool workbook) => (ark.records['setting/meeting days']?[workbook ? 'mid' : 'end'] as num?)?.toInt() ?? (workbook ? ark.daily.plan?.meeting : null);
  Future<void> setDay(bool workbook, int? day) => ark.save([(kind: 'setting', id: 'meeting days', fields: {workbook ? 'mid' : 'end': day})]);

  Set<String> done(int document) => {for (final e in (ark.records['setting/prep:$document']?.values ?? const {}).entries) if (e.value == true) e.key};
  int total(int document) => (ark.records['setting/prep:$document']?['all'] as num?)?.toInt() ?? 0;
  Future<void> tick(int document, String part, bool on, int all) => ark.save([(kind: 'setting', id: 'prep:$document', fields: {part: on, 'all': all})]);

  String said(int document) {
    final n = done(document).length, all = total(document);
    return n == 0 ? '' : n >= all ? 'Prepared' : '$n of $all prepared';
  }

  /// Which meeting is today.
  bool? today(DateTime now) => day(true) == now.weekday ? true : day(false) == now.weekday ? false : null;
}

Future<void> openPrepare(BuildContext context, Ark ark, DateTime monday, {bool? workbook, bool reading = false}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Go.pass(context, PreparePage(ark: ark, monday: monday, workbook: workbook, reading: reading))));

const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

class PreparePage extends StatefulWidget {
  const PreparePage({super.key, required this.ark, required this.monday, this.workbook, this.reading = false});
  final Ark ark;
  final DateTime monday;

  /// Which one is shown first. Otherwise the next to come.
  final bool? workbook;

  /// Opened at the meeting: large letters, and only what was prepared.
  final bool reading;
  @override
  State<PreparePage> createState() => _PreparePageState();
}

class _PreparePageState extends State<PreparePage> with KeepsAwake {
  Ark get ark => widget.ark;
  Prep get prep => Prep(ark);
  @override
  Awake get awake => ark.awake;
  late bool _reading = widget.reading;
  late bool _mid = widget.workbook ?? DateTime.now().weekday <= (prep.day(true) ?? 5);
  final _got = <bool, ({Meeting meeting, Article article, List<Part> parts, int language})>{};
  String _wrong = '';
  final _open = <bool, String?>{};
  final _keys = <String, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _get();
  }

  Future<void> _get() async {
    final mid = _mid;
    if (_got[mid] != null) return;
    setState(() => _wrong = '');
    try {
      final shelf = ark.shelf, m = await shelf.meeting(mid ? 'mwb' : 'w', widget.monday);
      if (m == null) {
        if (mounted && mid == _mid) setState(() => _wrong = 'Nothing for this week here yet, or there\'s no connection.');
        return;
      }
      final v = await shelf.open(m.publication), a = await shelf.article(v, m.document), parts = Part.of(a, workbook: mid);
      if (!mounted) return;
      final done = prep.done(m.document);
      setState(() {
        _got[mid] = (meeting: m, article: a, parts: parts, language: v.language);
        _open[mid] = parts.where((p) => !done.contains(p.key)).firstOrNull?.key;
      });
    } catch (e) {
      if (mounted && mid == _mid) setState(() => _wrong = e is ShelfError ? e.message : 'This couldn\'t be opened.');
    }
  }

  Future<void> _tick(Part p, bool on) async {
    final g = _got[_mid]!, mid = _mid;
    prep.tick(g.meeting.document, p.key, on, g.parts.length).ignore();
    if (!on) return;
    // On to the next one that isn't.
    final done = {...prep.done(g.meeting.document), p.key}, i = g.parts.indexOf(p);
    final next = [...g.parts.skip(i + 1), ...g.parts.take(i)].where((p) => !done.contains(p.key)).firstOrNull;
    setState(() => _open[mid] = next?.key);
    if (next == null) return;
    await Future<void>.delayed(takes(context, 260));
    final at = _keys[next.key]?.currentContext;
    if (at != null && at.mounted) Scrollable.ensureVisible(at, alignment: .04, duration: takes(at, 320), curve: Curves.easeOutCubic).ignore();
  }

  Future<void> _pickDay(BuildContext at) async {
    final box = at.findRenderObject()! as RenderBox, over = Overlay.of(context).context.findRenderObject()! as RenderBox, from = box.localToGlobal(Offset(0, box.size.height), ancestor: over);
    final now = prep.day(_mid), got = await showMenu<int>(context: context, position: RelativeRect.fromLTRB(from.dx, from.dy + 4, over.size.width - from.dx - 200, 0), items: [
      for (final d in _mid ? const [1, 2, 3, 4, 5] : const [6, 7]) CheckedPopupMenuItem(value: d, checked: now == d, child: Text(_days[d - 1])),
      if (now != null) const PopupMenuItem(value: 0, child: Text('Don\'t say')),
    ]);
    if (got != null) await prep.setDay(_mid, got == 0 ? null : got);
  }

  @override
  Widget build(BuildContext context) => Follow(
        to: ark,
        builder: (context, _) {
          final look = Look.of(context), g = _got[_mid], day = prep.day(_mid);
          return Scaffold(
            appBar: AppBar(title: Whole(Text(_reading ? 'At the meeting' : 'Prepare')), actions: [
              IconButton(tooltip: _reading ? 'Back to preparing' : 'Large, for at the meeting', isSelected: _reading, icon: Icon(_reading ? Icons.edit_note_rounded : Icons.format_size_rounded), onPressed: g == null ? null : () => setState(() => _reading = !_reading)),
              const SizedBox(width: 10),
            ]),
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                // A page of its own for each, so both stay where they were.
                child: ListView(key: PageStorageKey((_mid, _reading)), padding: const EdgeInsets.fromLTRB(14, 4, 14, 40), children: [
                  Segments<bool>(all: const [(true, 'Midweek', null), (false, 'Weekend', null)], chosen: _mid, onPick: (m) {
                    setState(() => _mid = m);
                    _get();
                  }),
                  if (g == null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 28, 8, 8),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_wrong.isEmpty ? 'Opening…' : _wrong, style: TextStyle(fontSize: 16, height: 1.45, color: look.quiet)),
                        if (_wrong.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: OutlinedButton(onPressed: _get, child: const Text('Try again'))),
                      ]),
                    )
                  else ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 18, 8, 6),
                      child: Text(g.article.title, style: TextStyle(fontFamily: serif, fontSize: _reading ? 28 : 23, height: 1.25, fontWeight: FontWeight.w700, color: look.ink)),
                    ),
                    if (!_reading) Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                      child: Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Builder(builder: (at) => Pill(day == null ? 'Which day?' : _days[day - 1], icon: Icons.event_rounded, on: day != null, onTap: () => _pickDay(at))),
                        Pill('The whole article', icon: Icons.auto_stories_rounded, onTap: () => Go.of(context).document(g.meeting.publication, g.meeting.document)),
                        if (prep.said(g.meeting.document) case final said when said.isNotEmpty) Text(said, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: look.quiet)),
                      ]),
                    ),
                    if (g.parts.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(8, 20, 8, 0), child: Text('Ark doesn\'t see separate parts in this one. Open the whole article instead.', style: TextStyle(fontSize: 16, height: 1.45, color: look.quiet))),
                    for (final (i, p) in g.parts.indexed) ...[
                      if (p.section.isNotEmpty && (i == 0 || g.parts[i - 1].section != p.section)) Heading(p.section),
                      _reading ? _read(context, g, p) : _part(context, g, p),
                    ],
                  ],
                ]),
              ),
            ),
          );
        },
      );

  Place _at(({Meeting meeting, Article article, List<Part> parts, int language}) g) => ark.study.article(g.meeting.publication, g.meeting.document, g.language);
  List<Note> _notes(int document, Part p) => [for (final n in ark.study.onDocument(document)) if (n.paragraph != null && p.pids.contains(n.paragraph)) n];

  Widget _part(BuildContext context, ({Meeting meeting, Article article, List<Part> parts, int language}) g, Part p) {
    final look = Look.of(context), doc = g.meeting.document, done = prep.done(doc).contains(p.key), open = _open[_mid] == p.key, notes = _notes(doc, p), at = _at(g);
    final filled = p.boxes.any((b) => (ark.study.answers[doc] ?? const <Answer>[]).any((a) => a.box == b && a.text.trim().isNotEmpty));
    final said = [if (p.minutes != null) '${p.minutes} min', if (notes.isNotEmpty) notes.length == 1 ? '1 note' : '${notes.length} notes', if (filled) 'answered'].join(', ');
    return Padding(
      key: _keys[p.key] ??= GlobalKey(),
      padding: const EdgeInsets.only(top: 10),
      child: Panel(
        padding: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => setState(() => _open[_mid] = open ? null : p.key),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(
                checked: done,
                label: 'Prepared',
                child: InkResponse(radius: 24, onTap: () => Tick.by(() => _tick(p, !done), (doc, p.key)), child: Padding(padding: const EdgeInsets.fromLTRB(16, 17, 12, 17), child: Tick(done, id: (doc, p.key), size: 22, colour: look.accent))),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.title, maxLines: open ? null : 2, overflow: open ? null : TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 18, height: 1.3, fontWeight: FontWeight.w700, color: done && !open ? look.quiet : look.ink)),
                    if (said.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(said, style: TextStyle(fontSize: 13.5, color: look.quiet))),
                  ]),
                ),
              ),
              Padding(padding: const EdgeInsets.fromLTRB(8, 16, 14, 16), child: AnimatedRotation(turns: open ? .5 : 0, duration: takes(context, 200), child: Icon(Icons.expand_more_rounded, color: look.quiet))),
            ]),
          ),
          Morph(
            child: !open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      for (final b in p.blocks) if (!Part.only(b)) _block(context, g.article, b, at, doc),
                      for (final n in notes) _note(context, n),
                      const SizedBox(height: 4),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        OutlinedButton.icon(onPressed: () => openJot(context, ark, put: Put(at, block: p.pid == null ? null : [1, p.pid!], title: g.article.title)), icon: const Icon(Icons.add_comment_outlined, size: 19), label: const Text('Add a comment')),
                        TextButton(onPressed: () => Go.of(context).document(g.meeting.publication, doc, paragraph: p.pid), child: const Text('In the article')),
                      ]),
                    ]),
                  ),
          ),
        ]),
      ),
    );
  }

  Widget _block(BuildContext context, Article a, Block b, Place at, int doc) {
    final look = Look.of(context);
    if (b.kind == BlockKind.answer) return Padding(padding: const EdgeInsets.only(bottom: 12), child: AnswerBox(key: ValueKey((doc, b.box)), ark: ark, at: at, box: b.box, title: a.title));
    if (b.kind == BlockKind.picture || b.text.trim().isEmpty) return const SizedBox.shrink();
    final all = ark.refs(b.text), small = b.kind == BlockKind.small || b.kind == BlockKind.caption;
    return Padding(
      padding: EdgeInsets.only(bottom: 10, left: b.kind == BlockKind.item ? 10 : 0),
      child: MarkedText(
        block: linked(b, [for (final (i, r) in all.indexed) (start: r.start, end: r.end, link: 'ref-$i')]),
        marks: [for (final m in ark.study.inDocuments[doc] ?? const <Mark>[]) if (b.pid != null && m.verse == b.pid) m],
        count: ark.counting.count,
        style: TextStyle(fontFamily: ark.face, fontSize: ark.letters * (small ? .82 : .95), height: 1.5, color: small ? look.quiet : look.ink, letterSpacing: 0),
        onLink: (l) {
          if (l.startsWith('ref-')) return Go.of(context).open(all[int.parse(l.substring(4))].to);
          if (a.refs[l] case final PubCite r) return Go.of(context).quote(r);
          if (ark.cites(a.asides[l] ?? '').firstOrNull case final v?) Go.of(context).cite(v);
        },
      ),
    );
  }

  Widget _note(BuildContext context, Note n) {
    final look = Look.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        label: noteName(n),
        child: Material(
          color: look.paper(n.colour),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(borderRadius: BorderRadius.circular(16), onTap: () => openJot(context, ark, note: n), child: Padding(padding: const EdgeInsets.fromLTRB(14, 11, 14, 11), child: NoteText(note: n, from: false, face: ark.face))),
        ),
      ),
    );
  }

  /// At the meeting: the part, and what he wrote for it, to read from a distance.
  Widget _read(BuildContext context, ({Meeting meeting, Article article, List<Part> parts, int language}) g, Part p) {
    final look = Look.of(context), doc = g.meeting.document, size = ark.letters * 1.3, notes = _notes(doc, p);
    final said = [for (final b in p.boxes) for (final a in ark.study.answers[doc] ?? const <Answer>[]) if (a.box == b && !a.tick && a.text.trim().isNotEmpty) a.text.trim()];
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(p.minutes == null ? p.title : '${p.title} (${p.minutes} min)', style: TextStyle(fontFamily: serif, fontSize: size * .82, height: 1.3, fontWeight: FontWeight.w700, color: said.isEmpty && notes.isEmpty ? look.quiet : look.accent)),
        for (final t in said) Padding(padding: const EdgeInsets.only(top: 6), child: Cited(t, style: TextStyle(fontFamily: ark.face, fontSize: size, height: 1.45, color: look.ink))),
        for (final n in notes) Padding(padding: const EdgeInsets.only(top: 8), child: NoteText(note: n, from: false, face: ark.face, size: size)),
      ]),
    );
  }
}

/// On Home on the day itself, before anything else.
class TodaysMeeting extends StatefulWidget {
  const TodaysMeeting({super.key, required this.ark});
  final Ark ark;
  @override
  State<TodaysMeeting> createState() => _TodaysMeetingState();
}

class _TodaysMeetingState extends State<TodaysMeeting> {
  Meeting? _it;
  String _for = '';

  void _ask(bool mid, DateTime now) {
    final want = '$mid ${dayKey(now)}';
    if (_for == want) return;
    _for = want;
    widget.ark.shelf.meeting(mid ? 'mwb' : 'w', Shelf.mondayOf(now)).then((m) => mounted && _for == want ? setState(() => _it = m) : null, onError: (_) {}).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final ark = widget.ark, look = Look.of(context), now = DateTime.now(), prep = Prep(ark), mid = prep.today(now);
    if (mid == null) return const SizedBox.shrink();
    _ask(mid, now);
    final m = _it, said = m == null ? '' : prep.said(m.document);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Panel(
        key: const ValueKey('meeting today'),
        padding: const EdgeInsets.fromLTRB(20, 16, 14, 14),
        colour: look.some,
        onTap: () => openPrepare(context, ark, Shelf.mondayOf(now), workbook: mid),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Meeting today', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: look.quiet)),
          const SizedBox(height: 4),
          Text(mid ? 'Our Christian Life and Ministry' : m?.title ?? 'Watchtower study', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: serif, fontSize: 21, height: 1.25, fontWeight: FontWeight.w700, color: look.ink)),
          const SizedBox(height: 8),
          Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            FilledButton(onPressed: () => openPrepare(context, ark, Shelf.mondayOf(now), workbook: mid, reading: true), child: const Text('At the meeting')),
            if (said != 'Prepared') OutlinedButton(onPressed: () => openPrepare(context, ark, Shelf.mondayOf(now), workbook: mid), child: const Text('Prepare')),
            if (said.isNotEmpty) Text(said, style: TextStyle(fontSize: 14, color: look.quiet)),
          ]),
        ]),
      ),
    );
  }
}
