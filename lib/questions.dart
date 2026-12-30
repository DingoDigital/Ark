import 'package:flutter/material.dart';

import 'ark.dart';
import 'jw/place.dart';
import 'look.dart';
import 'parts.dart';
import 'passages.dart';
import 'reader/article.dart';
import 'study.dart';
import 'vault/change.dart';
import 'writing.dart' show putName;

/// One thing with everything about it that's in question.
class Matter {
  Matter(this.record, this.conflicts);
  final Record record;
  final List<Conflict> conflicts;
  bool get deleted => conflicts.first.field == 'gone';

  static List<Matter> of(Ark ark) {
    final all = <Record, List<Conflict>>{};
    for (final c in ark.questions) {
      (all[c.record] ??= []).add(c);
    }
    return [for (final e in all.entries) Matter(e.key, e.value)];
  }

  /// The devices that differ, the newest change first.
  late final List<String> devices = () {
    final at = <String, int>{};
    for (final c in conflicts) {
      for (final h in c.choices) {
        if (h.from.at > (at[h.from.device] ?? 0)) at[h.from.device] = h.from.at;
      }
    }
    return at.keys.toList()..sort((a, b) => at[b]!.compareTo(at[a]!));
  }();
  int when(String device) => [for (final c in conflicts) for (final h in c.choices) if (h.from.device == device) h.from.at].fold(0, (a, b) => b > a ? b : a);

  /// [field] as [device] has it.
  Object? value(String device, String field) {
    final c = conflicts.where((c) => c.field == field).firstOrNull;
    return (c?.choices.where((h) => h.from.device == device).firstOrNull ?? (c == null ? null : (value: record[field], from: c.choices.first.from)))?.value ?? record[field];
  }

  Place? place(String device) => switch (value(device, 'place')) { final String k => Place.parse(k), _ => null };

  String name(Ark ark) {
    final title = '${record['title'] ?? ''}'.trim();
    if (record.kind == 'page') return title.isEmpty ? 'A scroll' : title;
    final at = place(devices.first), words = record['words'], block = record['block'], first = words is List && words.isNotEmpty ? words.first : block;
    final where = at == null ? 'On its own' : putName(Put(at, block: first is List ? [first[0] as int, first[1] as int] : null, title: ark.study.titles[at.key] ?? ''));
    return title.isEmpty ? where : '$title, $where';
  }

  String get what => deleted
      ? 'Deleted on one device, changed on another'
      : record.kind == 'mark'
          ? conflicts.any((c) => c.field == 'words') ? 'A highlight on other words' : 'A highlight in another colour'
          : 'Changed on two devices';
}

/// Things two devices changed apart. Each opens as it really looks, one
/// version at a time.
class Questions extends StatelessWidget {
  const Questions({super.key, required this.ark});
  final Ark ark;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ark,
        builder: (context, _) {
          final look = Look.of(context), all = Matter.of(ark), marks = ark.bookmarksApart;
          return Scaffold(
            appBar: AppBar(title: const Text('Questions')),
            body: all.isEmpty && marks.isEmpty
                ? const Empty('All answered.', icon: Icons.check_rounded)
                : Narrow(children: [
                    if (all.isNotEmpty) ...[
                      Padding(padding: const EdgeInsets.fromLTRB(18, 4, 18, 12), child: Text('Changed on two devices. Open one to see each version on the page, then keep the one you want.', style: TextStyle(fontSize: 15, height: 1.45, color: look.ink))),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Panel(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(children: [for (final m in all) Line(icon: m.record.kind == 'mark' ? Icons.border_color_rounded : Icons.sticky_note_2_outlined, title: m.name(ark), under: m.what, end: Icon(Icons.chevron_right_rounded, color: look.quiet), onTap: () => compare(context, ark, m.record.key))]),
                        ),
                      ),
                    ],
                    if (marks.isNotEmpty) ...[
                      const Heading('Bookmarks'),
                      Padding(padding: const EdgeInsets.fromLTRB(18, 0, 18, 10), child: Text('Every publication has ten places for bookmarks. Here two devices use the same place differently. Until you choose, the main device\'s stays.', style: TextStyle(fontSize: 14, height: 1.45, color: look.quiet))),
                      for (final m in marks) _bookmark(context, look, m.record, m.other),
                    ],
                  ]),
          );
        },
      );

  Widget _bookmark(BuildContext context, Look look, Record r, Change other) {
    final i = r.id.lastIndexOf(' '), publication = Place.parse(r.id.substring(0, i)).publication, slot = int.parse(r.id.substring(i + 1)) + 1;
    final main = ark.primary == null ? 'Main device' : ark.nameOf(ark.primary!);
    Widget one(String who, Map<String, Object?> f, bool gone, VoidCallback pick) {
      final title = '${f['title'] ?? r['title'] ?? ''}', snippet = '${f['snippet'] ?? ''}';
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Material(
          color: look.soft,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: Line(title: gone ? 'No bookmark' : title.isEmpty ? 'A bookmark' : title, under: [if (snippet.isNotEmpty && !gone) snippet, who].join('\n'), end: TextButton(onPressed: pick, child: const Text('Keep')), onTap: pick),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(0, 12, 0, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(18, 0, 18, 8), child: Text('${publicationName(publication)}, bookmark $slot', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: look.ink))),
          one(main, r.values, r['gone'] == true || r.names.isEmpty, () => ark.pickBookmark(r, null)),
          one(ark.nameOf(other.device), other.fields, other.fields['gone'] == true, () => ark.pickBookmark(r, other)),
        ]),
      ),
    );
  }
}

/// Shows the versions of [key] on the real page, and after it the next one.
Future<void> compare(BuildContext context, Ark ark, String key) => showDialog<void>(context: context, builder: (_) => _Compare(ark: ark, start: key));

class _Compare extends StatefulWidget {
  const _Compare({required this.ark, required this.start});
  final Ark ark;
  final String start;
  @override
  State<_Compare> createState() => _CompareState();
}

class _CompareState extends State<_Compare> {
  late String _key = widget.start;
  int _on = 0;
  bool _busy = false;
  final _articles = <int, Article?>{};
  Ark get ark => widget.ark;

  Future<void> _keep(Matter m, bool Function(String device) mine) async {
    if (_busy) return;
    setState(() => _busy = true);
    final after = Matter.of(ark).map((x) => x.record.key).toList(), i = after.indexOf(m.record.key);
    if (m.deleted) {
      await ark.settle(m.conflicts.first, !mine(''));
    } else {
      final device = m.devices.firstWhere(mine);
      for (final c in m.conflicts) {
        await ark.settle(c, m.value(device, c.field));
      }
    }
    if (!mounted) return;
    final left = {for (final x in Matter.of(ark)) x.record.key}, next = [...after.skip(i + 1), ...after.take(i)].where(left.contains).firstOrNull;
    if (next == null) return Navigator.of(context).pop();
    setState(() {
      _key = next;
      _on = 0;
      _busy = false;
    });
  }

  void _fetch(Place at) {
    if (_articles.containsKey(at.document)) return;
    _articles[at.document!] = null;
    () async {
      final v = await ark.shelf.open(at.publication), a = await ark.shelf.article(v, at.document!);
      if (mounted) setState(() => _articles[at.document!] = a);
    }().onError((_, _) {});
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ark,
        builder: (context, _) {
          final all = Matter.of(ark), m = all.where((x) => x.record.key == _key).firstOrNull;
          if (m == null) return const SizedBox.shrink();
          final look = Look.of(context), size = MediaQuery.sizeOf(context), devices = m.devices;
          final names = m.deleted ? const ['Keep it', 'Delete it'] : [for (final d in devices) ark.nameOf(d)], on = _on.clamp(0, names.length - 1), device = m.deleted ? devices.last : devices[on];
          return Dialog(
            insetPadding: const EdgeInsets.all(14),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              width: 640,
              height: (size.height * .78).clamp(300, 640),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 8, 0),
                  child: Row(children: [
                    Expanded(child: Text(m.name(ark), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 17, height: 1.25, fontWeight: FontWeight.w800, color: look.ink))),
                    IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop()),
                  ]),
                ),
                Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Segments<int>(all: [for (final (i, n) in names.indexed) (i, n, null)], chosen: on, onPick: (i) => setState(() => _on = i))),
                Expanded(child: ColoredBox(color: look.page, child: _page(look, m, device, m.deleted && on == 1))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 14, 10),
                  child: Row(children: [
                    Expanded(child: Text(m.deleted ? m.what : 'Changed ${_day(m.when(device))}${all.length > 1 ? '. ${all.length - 1} more after this' : ''}', style: TextStyle(fontSize: 13, color: look.quiet))),
                    FilledButton(onPressed: _busy ? null : () => _keep(m, (d) => m.deleted ? on == 0 : d == device), child: Text(m.deleted ? names[on] : 'Keep this one')),
                  ]),
                ),
              ]),
            ),
          );
        },
      );

  static String _day(int at) => switch (dayName(DateTime.fromMillisecondsSinceEpoch(at), DateTime.now())) { 'Today' => 'today', 'Yesterday' => 'yesterday', final d => 'on $d' };

  /// The chapter or article with this version in it.
  Widget _page(Look look, Matter m, String device, bool gone) {
    final r = m.record, study = ark.study, at = m.place(device), note = r.kind == 'note' ? study.notes.where((n) => n.id == r.id).firstOrNull : null;
    final words = [for (final w in (m.value(device, 'words') as List?) ?? const []) if (w is List && w.length == 4) w], colour = m.value(device, 'colour') as int? ?? 0;
    final target = words.firstOrNull?[1] as int? ?? note?.verse ?? note?.paragraph;
    List<Mark> marks(int id, List<Mark> others) => [
          for (final o in others) if (o.id != r.id) o,
          if (r.kind == 'mark' && !gone) for (final w in words) if (w[1] == id) Mark(colour, at?.book ?? 0, at?.chapter ?? 0, id, w[2] as int? ?? 0, w[3] as int? ?? -1, id: r.id, symbol: at?.symbol, language: at?.language),
        ];
    List<Note> notes(int? id) => note == null || gone || (note.verse ?? note.paragraph) != id ? const [] : [note];
    if (at != null && at.isBible && at.chapter != null) {
      final bible = ark.bible, text = bible?.chapter(at.book!, at.chapter!), held = study.marks.where((x) => x.book == at.book && x.chapter == at.chapter);
      final verses = {...?text?.keys, for (final w in words) w[1] as int, ?target}.toList()..sort();
      return Passages(
        key: ValueKey((_key, device, gone)),
        ark: ark,
        preview: true,
        target: target,
        all: [
          for (final v in verses)
            Passage(id: v, number: v == 0 ? null : '$v', bars: 32, name: 'Verse $v', block: text?[v] == null ? null : Block(BlockKind.text, pid: v, runs: [Run(text![v]!)]), notes: notes(v), marks: [
              for (final x in marks(v, held.where((x) => x.verse == v).toList())) bible == null || (bible.marks && bible.same(x.symbol, x.language)) ? x : x.elsewhere,
            ]),
        ],
      );
    }
    if (at?.document != null) {
      _fetch(at!);
      final a = _articles[at.document];
      if (a != null) {
        final held = study.inDocuments[at.document] ?? const <Mark>[];
        return Passages(
          key: ValueKey((_key, device, gone)),
          ark: ark,
          preview: true,
          target: target,
          all: [for (final (i, b) in a.blocks.indexed) Passage(id: b.pid ?? -1 - i, block: b, number: b.number, marks: b.pid == null ? const [] : marks(b.pid!, held.where((x) => x.verse == b.pid).toList()), notes: b.pid == null ? const [] : notes(b.pid))],
        );
      }
    }
    // Without the page: the thing itself.
    return ListView(padding: const EdgeInsets.all(20), children: [
      if (gone)
        Text('It goes to the Bin. You can bring it back from there.', style: TextStyle(fontSize: 15, color: look.quiet))
      else if (r.kind == 'mark') ...[
        Row(children: [Container(width: 30, height: 30, decoration: BoxDecoration(color: look.dot(colour), shape: BoxShape.circle)), const SizedBox(width: 12), Expanded(child: Text(colour >= 1 && colour <= 6 ? colourNames[colour - 1] : 'No colour', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: look.ink)))]),
        const SizedBox(height: 10),
        Text('The page itself shows here when it\'s on this device or there\'s a connection.', style: TextStyle(fontSize: 14, height: 1.45, color: look.quiet)),
      ] else ...[
        Text('${m.value(device, 'title') ?? ''}', style: TextStyle(fontFamily: serif, fontSize: 20, fontWeight: FontWeight.w700, color: look.ink)),
        Text('${m.value(device, 'text') ?? ''}', style: TextStyle(fontFamily: serif, fontSize: 17, height: 1.45, color: look.ink)),
      ],
    ]);
  }
}

/// Deleted notes and pages.
class Bin extends StatelessWidget {
  const Bin({super.key, required this.ark});
  final Ark ark;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ark,
        builder: (context, _) {
          final all = ark.bin;
          return all.isEmpty
                ? Empty('Nothing deleted.', icon: Icons.delete_outline_rounded)
                : Narrow(children: [
                    for (final (:record, when: day) in all)
                      Line(
                        title: '${record['title'] ?? ''}'.isNotEmpty ? '${record['title']}' : '${record['text'] ?? 'No title'}'.split('\n').first,
                        under: '${switch (record.kind) { 'page' => record['sticky'] == true ? 'Sticky note' : 'Scroll', 'audio' => 'Recording', _ => 'Note' }}, deleted ${dayName(day, DateTime.now())}',
                        end: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                          if (record.kind == 'audio')
                            IconButton(tooltip: 'Delete for good', icon: Icon(Icons.delete_forever_outlined, color: Look.of(context).quiet), onPressed: () async {
                              if (await ask(context, 'Delete "${record['title']}" for good?', 'The recording can\'t be brought back after this.', yes: 'Delete for good')) await ark.eraseAudio(record);
                            }),
                          TextButton(onPressed: () => ark.bringBack(record), child: const Text('Bring back')),
                        ]),
                      ),
                  ]);
        },
      );
}
