import 'dart:math';

import 'dart:io';

import 'package:flutter/material.dart';

import 'ark.dart';
import 'copies.dart';
import 'follow.dart';
import 'go.dart';
import 'look.dart';
import 'parts.dart';
import 'proof.dart';
import 'safe.dart';
import 'reading.dart';
import 'rich.dart';
import 'study.dart' show books;
import 'taking_out.dart';
import 'vault/change.dart';
import 'vault/vault.dart' show Edit;

String _time(DateTime d) => '${d.hour}:${'${d.minute}'.padLeft(2, '0')}';
String _name(Record? r) {
  String of(Object? v) => '${v ?? ''}'.trim().split('\n').first;
  return r == null ? 'Something' : of(r['title']).isNotEmpty ? of(r['title']) : of(r['text']).isNotEmpty ? of(r['text']) : 'No title';
}

String _kind(Record r) => switch (r.kind) { 'page' => r['sticky'] == true ? 'Sticky note' : 'Study', 'audio' => 'Recording', 'mark' => 'Highlight', 'answer' => 'Answer', _ => 'Note' };
IconData _icon(Record r) => switch (r.kind) { 'page' => Icons.history_edu_rounded, 'audio' => Icons.graphic_eq_rounded, 'mark' => Icons.border_color_rounded, 'answer' => Icons.edit_outlined, _ => Icons.sticky_note_2_outlined };

/// Settings, Safety.
class Safekeeping extends StatelessWidget {
  const Safekeeping({super.key, required this.ark, this.more = const []});
  final Ark ark;

  /// The lock and the recovery key, under the backups.
  final List<Widget> more;

  @override
  Widget build(BuildContext context) => Follow(
        to: Listenable.merge([ark, ark.copies]),
        builder: (context, _) {
          final look = Look.of(context), c = ark.copies, now = DateTime.now(), arrow = Icon(Icons.chevron_right_rounded, color: look.quiet);
          void push(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
          Widget panel(List<Widget> all) => Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: Panel(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: all)));
          return Narrow(children: [
            panel([
              () {
                final s = Safe.of(ark), n = s.cares.where((c) => !c.soft).length;
                return Line(icon: s.well ? Icons.verified_user_outlined : Icons.shield_outlined, title: 'Is everything safe?', under: s.well ? 'Yes. Your devices, JW Library and the last backup' : n == 1 ? 'One thing to look at' : '$n things to look at', end: arrow, onTap: () => push(SafePage(ark: ark)));
              }(),
              Line(icon: Icons.fact_check_outlined, title: 'Are highlights in place?', under: 'Compared with JW Library\'s own words', end: arrow, onTap: () => push(ProofPage(ark: ark))),
            ]),
            panel([
              Line(icon: Icons.undo_rounded, title: 'What was done lately', under: 'Undo it, or look at earlier versions', end: arrow, onTap: () => push(Lately(ark: ark))),
              Line(icon: Icons.event_repeat_rounded, title: 'Go back to a day', under: 'See what was different then, and pick what comes back', end: arrow, onTap: () => push(GoBack(ark: ark))),
            ]),
            panel([
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                title: Text('A backup every day', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
                subtitle: Text('Encrypted. A week of them is kept, then one a week, then one a month.', style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)),
                value: c.on,
                onChanged: (on) async {
                  await ark.choose('copies', on);
                  await c.begin();
                },
              ),
              Line(
                title: c.all.isEmpty ? 'None yet' : 'Last one: ${dayName(c.all.first.day, now).toLowerCase()}',
                under: c.wrong.isNotEmpty ? c.wrong : c.all.isEmpty ? null : '${c.all.length} kept on this device',
                end: TextButton(onPressed: c.busy ? null : c.make, child: Text(c.busy ? 'Making it' : 'Make one now')),
              ),
              if (Platform.isWindows)
                Line(
                  title: 'Also in a folder of yours',
                  under: c.away.isEmpty ? 'A USB stick or a cloud folder: then a lost PC is no lost notes' : c.away,
                  end: Wrap(children: [
                    if (c.away.isNotEmpty) TextButton(onPressed: () => ark.choose('copies folder', ''), child: const Text('Stop')),
                    TextButton(onPressed: () async {
                      final to = await ark.native.pickFolder();
                      if (to == null) return;
                      await ark.choose('copies folder', to);
                      await c.make();
                    }, child: const Text('Choose')),
                  ]),
                ),
              Line(
                icon: Icons.save_alt_rounded,
                title: 'Save a backup somewhere',
                under: 'Everything but pictures, recordings and your own files',
                onTap: () async {
                  try {
                    final done = await ark.native.save(Copy.named(now), await ark.vault.copy(away: true));
                    if (done && context.mounted) say(context, 'Saved. It opens only with your recovery key.');
                  } catch (_) {
                    if (context.mounted) say(context, 'That couldn\'t be saved.');
                  }
                },
              ),
            ]),
            panel([
              Line(icon: Icons.folder_zip_outlined, title: 'Take everything out', under: 'As ordinary web pages, to read without Ark', end: arrow, onTap: () => push(TakeOutPage(ark: ark))),
            ]),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 30),
              child: Text('To open a backup on a new or empty device, choose "Open a backup file" when Ark starts. It asks for your recovery key, so keep that somewhere safe.', style: TextStyle(fontSize: 14, height: 1.45, color: look.quiet)),
            ),
            ...more,
          ]);
        },
      );
}

Future<void> _doIt(BuildContext context, Ark ark, List<Edit> edits, String said) async {
  final undo = await ark.apply(edits);
  if (context.mounted) say(context, said, action: 'Undo', onAction: undo);
}

/// Everything done to notes, scrolls, highlights and recordings this month.
class Lately extends StatelessWidget {
  const Lately({super.key, required this.ark});
  final Ark ark;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Whole(Text('What was done lately'))),
        body: Follow(
          to: ark,
          builder: (context, _) {
            final all = lately(ark.records), now = DateTime.now();
            if (all.isEmpty) return Empty('Nothing in the last 30 days.', icon: Icons.history_rounded);
            String? day;
            return Narrow(children: [
              for (final d in all) ...[
                if (dayName(d.when, now) case final n when n != day) Heading(day = n),
                Line(
                  icon: _icon(d.record),
                  title: ark.hides(d.record) ? 'In a locked folder' : d.record.kind == 'mark' ? _where(d.record) : _name(d.record),
                  under: '${_kind(d.record)} ${d.what}, ${_time(d.when)}, ${ark.nameOf(d.device)}',
                  onTap: !ark.hides(d.record) && const {'note', 'page', 'answer'}.contains(d.record.kind) ? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Versions(ark: ark, of: d.record))) : null,
                  end: d.undo == null ? null : TextButton(onPressed: () => _doIt(context, ark, [d.undo!], 'Undone.'), child: const Text('Undo')),
                ),
              ],
            ]);
          },
        ),
      );

  String _where(Record r) {
    final m = ark.study.marks.where((m) => m.id == r.id).firstOrNull;
    return m != null ? 'In ${books[m.book - 1].name} ${m.chapter}:${m.verse}' : 'A highlight';
  }
}

/// How a note or a study has been before.
class Versions extends StatelessWidget {
  const Versions({super.key, required this.ark, required this.of});
  final Ark ark;
  final Record of;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Whole(Text('Earlier versions'))),
        body: Follow(
          to: ark,
          builder: (context, _) {
            final all = versions(ark.records, of.key), now = DateTime.now();
            if (all.isEmpty) return Empty('Nothing was written yet.', icon: Icons.history_rounded);
            return Narrow(children: [
              for (final (i, v) in all.indexed)
                Line(
                  icon: i == 0 ? Icons.check_circle_outline_rounded : Icons.history_rounded,
                  title: i == 0 ? 'As it is now' : '${dayName(v.when, now)}, ${_time(v.when)}',
                  under: [if (i == 0) '${dayName(v.when, now)}, ${_time(v.when)}', ark.nameOf(v.device), _count(v)].join(', '),
                  end: Icon(Icons.chevron_right_rounded, color: Look.of(context).quiet),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _One(ark: ark, of: of, v: v, now: i == 0))),
                ),
            ]);
          },
        ),
      );

  static String _count(Version v) {
    final n = RegExp(r'\S+').allMatches('${v.values['text'] ?? ''}').length;
    return n == 1 ? '1 word' : '$n words';
  }
}

class _One extends StatelessWidget {
  const _One({required this.ark, required this.of, required this.v, required this.now});
  final Ark ark;
  final Record of;
  final Version v;
  final bool now;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), words = TextStyle(fontFamily: ark.face, fontSize: ark.letters, height: ark.spacing, color: look.ink), title = '${v.values['title'] ?? ''}';
    return Scaffold(
      appBar: AppBar(title: Text('${dayName(v.when, DateTime.now())}, ${_time(v.when)}')),
      body: Narrow(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (title.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(title, style: words.copyWith(fontSize: ark.letters * 1.4, height: 1.25, fontWeight: FontWeight.w700))),
              Go.pass(context, RichView(Rich.on('${v.values['text'] ?? ''}', v.values['rich'] as String?).rich, style: words, home: of.id)),
            ]),
          ),
        ),
        if (!now)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FilledButton.icon(
              icon: const Icon(Icons.settings_backup_restore_rounded, size: 20),
              label: const Text('Bring this back'),
              onPressed: () async {
                await saveAll();
                if (!context.mounted) return;
                await _doIt(context, ark, [(kind: of.kind, id: of.id, fields: {if (of.kind != 'answer') ...{'title': v.values['title'] ?? '', 'rich': v.values['rich']}, 'text': v.values['text'] ?? '', if (ark.records[of.key]?.gone ?? false) 'gone': false})], 'It\'s back. How it was until now is kept too.');
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
          ),
      ]),
    );
  }
}

/// Picks a day, shows what was different then, and brings back what's chosen.
class GoBack extends StatefulWidget {
  const GoBack({super.key, required this.ark});
  final Ark ark;
  @override
  State<GoBack> createState() => _GoBackState();
}

class _GoBackState extends State<GoBack> {
  DateTime? _day;
  List<Edit> _all = const [];
  final _off = <String>{};
  late final _first = DateTime.fromMillisecondsSinceEpoch(ark.records.since(const {}).fold<int>(DateTime.now().millisecondsSinceEpoch, (a, c) => min(a, c.at)));
  Ark get ark => widget.ark;

  static const _others = {'mark': 'highlights', 'tag': 'tags', 'tagged': 'tags on things', 'bookmark': 'bookmarks', 'folder': 'folders', 'audio': 'recordings'};

  /// The line it's ticked on: its own, or that of its kind.
  String _id(Edit e) => const {'note', 'page', 'answer'}.contains(e.kind) ? '${e.kind}/${e.id}' : e.fields['gone'] == true ? '${e.kind} since' : e.kind;

  void _pick(DateTime d) => setState(() {
        _day = d;
        _all = backTo(ark.records, ark.records.asOf(DateTime(d.year, d.month, d.day, 23, 59, 59, 999)));
        // What was made since stays, unless it's ticked too.
        _off
          ..clear()
          ..addAll([for (final e in _all) if (e.fields['gone'] == true) _id(e)]);
      });

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), now = DateTime.now(), from = _first;
    DateTime ago(int days) => DateTime(now.year, now.month, now.day - days);
    final own = [for (final e in _all) if (const {'note', 'page', 'answer'}.contains(e.kind)) e], chosen = [for (final e in _all) if (!_off.contains(_id(e))) e];
    String what(Edit e) => e.fields['gone'] == true ? 'Made since. Tick it to delete it' : e.fields['gone'] == false ? 'Deleted since: it comes back' : 'Had other words or another place';
    Widget tick(String id, String title, String under) => CheckboxListTile(
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          value: !_off.contains(id),
          onChanged: (on) => setState(() => on! ? _off.remove(id) : _off.add(id)),
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
          subtitle: Text(under, style: TextStyle(fontSize: 14, color: look.quiet)),
        );
    final lines = <Widget Function()>[
      for (final e in [...own.where((e) => e.fields['gone'] != true), ...own.where((e) => e.fields['gone'] == true)]) () => tick('${e.kind}/${e.id}', switch (ark.records['${e.kind}/${e.id}']) { final r? when ark.hides(r) => 'In a locked folder', final r => _name(r) }, what(e)),
      for (final MapEntry(:key, :value) in _others.entries)
        for (final (id, one, more) in [(key, 'was different or is gone', 'were different or are gone'), ('$key since', 'made since. Tick it to delete it', 'made since. Tick to delete them')])
          if (_all.where((e) => _id(e) == id).length case final n when n > 0) () => tick(id, '${value[0].toUpperCase()}${value.substring(1)}', n == 1 ? '1 $one' : '$n $more'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Whole(Text('Go back to a day'))),
      body: NarrowRows(side: 4, count: lines.length, row: (i) => lines[i](), above: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Ark shows what was different at the end of that day. Nothing changes until you say so, and it can be undone.', style: TextStyle(fontSize: 15, height: 1.45, color: look.ink)),
            const SizedBox(height: 14),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (name, d) in [('Yesterday', ago(1)), ('A week ago', ago(7)), ('A month ago', ago(30))])
                if (!d.isBefore(DateTime(from.year, from.month, from.day))) Pill(name, on: _day == d, onTap: () => _pick(d)),
              Pill(_day == null || const {1, 7, 30}.any((n) => ago(n) == _day) ? 'Another day' : dayName(_day!, now), icon: Icons.calendar_month_rounded, on: _day != null && !const {1, 7, 30}.any((n) => ago(n) == _day), onTap: () async {
                final d = await showDatePicker(context: context, firstDate: from, lastDate: now, initialDate: _day ?? now);
                if (d != null && mounted) _pick(d);
              }),
            ]),
          ]),
        ),
        if (_day != null && _all.isEmpty) Padding(padding: const EdgeInsets.all(18), child: Text('Nothing was different then.', style: TextStyle(fontSize: 16, color: look.ink))),
      ]),
      // Always in reach, however many there are.
      bottomNavigationBar: _all.isEmpty
          ? null
          : Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Center(heightFactor: 1, child: ConstrainedBox(constraints: const BoxConstraints(minWidth: 712, maxWidth: 712), child: FilledButton(
              onPressed: chosen.isEmpty ? null : () async {
                await saveAll();
                if (!context.mounted) return;
                await _doIt(context, ark, chosen, chosen.length == 1 ? '1 thing went back.' : '${chosen.length} things went back.');
                if (mounted) _pick(_day!);
              },
              child: Text(chosen.length == _all.length ? 'Take all of it back' : 'Take back ${chosen.length} of ${_all.length}'),
            ))),
          ),
    );
  }
}
