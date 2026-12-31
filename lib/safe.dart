import 'package:flutter/material.dart' hide Tab;

import 'ark.dart';
import 'backups.dart';
import 'follow.dart';
import 'go.dart';
import 'joining.dart' show AddDevice;
import 'welcome.dart' show confirmOwner;
import 'look.dart';
import 'motion.dart';
import 'parts.dart';

/// What can be done about a [Care].
enum Remedy { none, copy, copies, bring, sync, update, add }

/// Something that wants looking at: what it is, and what to do. [soft]: good to
/// know, but nothing is at risk today, so Home says nothing about it. [of]: the
/// device or JW Library it's about, which may not be in use any more.
class Care {
  const Care(this.key, this.title, this.under, {this.remedy = Remedy.none, this.soft = false, this.of});
  final String key, title, under;
  final Remedy remedy;
  final bool soft;
  final String? of;
}

/// One of Luca's devices with Ark, or a JW Library that comes in here.
class Known {
  const Known(this.id, this.name, this.last, {this.here = false});
  final String id, name;
  final DateTime? last;
  final bool here;
}

/// Whether everything is where it should be, worked out from what Ark knows.
class Safe {
  const Safe(this.devices, this.libraries, this.cares);
  final List<Known> devices, libraries;
  final List<Care> cares;
  bool get well => cares.every((c) => c.soft);

  static const deviceDays = 14, libraryDays = 21;

  static Safe of(Ark ark, [DateTime? at]) {
    final now = at ?? DateTime.now(), me = ark.vault.device, heard = ark.heard(), copies = ark.copies;
    int days(DateTime t) => now.difference(t).inDays;
    final devices = [
      Known(me, ark.deviceName, ark.lastSync, here: true),
      for (final r in ark.records.of('setting'))
        if (r.id.startsWith('from:') && !r.id.contains('.') && r.id != 'from:$me' && !r.gone && (heard[r.id.substring(5)]?.millisecondsSinceEpoch ?? 0) >= (r['retired'] as int? ?? 0))
          Known(r.id.substring(5), '${r['name'] ?? 'Another device'}', heard[r.id.substring(5)]),
    ];
    final left = {...?(ark.choice<Object?>('libraries left', null) as List?)}, folder = ark.folderOfJw;
    final libraries = [
      for (final s in ark.sources)
        if (!left.contains(s.id))
          // One that Ark looks at by itself is as fresh as the last look.
          Known(s.id, s.name, folder.possible && folder.news == null && folder.wrong.isEmpty && folder.looked != null && folder.source.$1 == s.id ? folder.looked! : s.made, here: s.ours),
    ];
    final others = devices.skip(1).toList(), last = copies.all.firstOrNull?.day, behind = ark.updates.behind != null;
    return Safe(devices, libraries, [
      if (behind) const Care('update', 'This Ark is older than your other device\'s', 'What you write is kept, and goes across after the update.', remedy: Remedy.update),
      if (ark.syncing && ark.syncTrouble && !behind) const Care('agree', 'Two devices don\'t agree', 'Nothing was lost; both versions are kept. Tell Claude about it.'),
      if (!copies.on) const Care('copies', 'No backup is made by itself', 'Switched on, Ark makes one every day.', remedy: Remedy.copies)
      else if (copies.wrong.isNotEmpty) Care('copy', 'The last backup didn\'t work', copies.wrong, remedy: Remedy.copy)
      else if (last == null || days(last) > 3) Care('copy', last == null ? 'There\'s no backup yet' : 'The last backup is ${days(last)} days old', 'It takes a moment.', remedy: Remedy.copy),
      for (final l in libraries)
        if (l.last case final t? when days(t) > libraryDays) Care('jw ${l.id}', 'JW Library on ${l.name} last came in ${days(t)} days ago', 'What you wrote there since is only there.', remedy: Remedy.bring, of: l.id),
      if (ark.syncing) ...[
        if (ark.lastSync case final t? when days(t) > 2) Care('sync', 'This device hasn\'t been in step for ${days(t)} days', ark.syncState, remedy: Remedy.sync),
        for (final d in others)
          if (d.last case final t? when days(t) > deviceDays) Care('device ${d.id}', '${d.name} hasn\'t been in step for ${days(t)} days', 'Open Ark there for a moment, with a connection.', of: d.id),
      ],
      if (others.isEmpty) Care('alone', 'Your notes are only on this device', copies.away.isEmpty ? 'With Ark on a second device, or a backup saved elsewhere, a lost one is no lost notes.' : 'And in the folder you chose, which is good.', remedy: copies.away.isEmpty ? Remedy.add : Remedy.none, soft: true)
      else if (!ark.syncing) const Care('off', 'Your devices aren\'t kept in step', 'What you write here stays here.', remedy: Remedy.sync, soft: true),
    ]);
  }
}

/// "Today", "Yesterday", "3 days ago".
String ago(DateTime? t, [DateTime? at]) {
  if (t == null) return 'Not yet';
  final now = at ?? DateTime.now(), l = t.toLocal(), days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(l.year, l.month, l.day)).inDays;
  return days <= 0 ? 'Today' : days == 1 ? 'Yesterday' : days < 60 ? '$days days ago' : '${days ~/ 30} months ago';
}

Future<void> _heal(BuildContext context, Ark ark, Remedy r) async {
  switch (r) {
    case Remedy.none:
      return;
    case Remedy.copy:
      await ark.copies.make();
      await ark.copies.prove();
    case Remedy.copies:
      await ark.choose('copies', true);
      await ark.copies.begin();
    case Remedy.bring:
      await pickBackup(context, ark);
    case Remedy.sync:
      ark.syncing ? await ark.syncNow() : await ark.setSync(true);
    case Remedy.update:
      Go.of(context).tab(Tab.settings);
    case Remedy.add:
      if (ark.lock && !await confirmOwner('Add a device')) return;
      if (!ark.syncing) await ark.setSync(true);
      if (context.mounted) await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AddDevice(ark: ark)));
  }
}

String _verb(Remedy r) => switch (r) { Remedy.none => '', Remedy.copy => 'Make one now', Remedy.copies => 'Switch on', Remedy.bring => 'Bring it in', Remedy.sync => 'Try now', Remedy.update => 'Update', Remedy.add => 'Add a device' };

/// Settings, Safety: is everything safe?
class SafePage extends StatefulWidget {
  const SafePage({super.key, required this.ark});
  final Ark ark;
  @override
  State<SafePage> createState() => _SafePageState();
}

class _SafePageState extends State<SafePage> {
  Ark get ark => widget.ark;

  @override
  void initState() {
    super.initState();
    // Looked at now, not only once a week.
    WidgetsBinding.instance.addPostFrameCallback((_) => ark.copies.prove().ignore());
  }

  Future<void> _leave(Care c) async {
    final jw = c.key.startsWith('jw '), name = (jw ? Safe.of(ark).libraries : Safe.of(ark).devices).where((k) => k.id == c.of).firstOrNull?.name ?? '';
    if (!await ask(context, 'Not in use any more?', jw ? 'Ark stops asking about JW Library on $name. Everything that came from it stays.' : 'Ark stops asking about $name. Everything written there stays, and if it comes back it simply goes on.', yes: 'Not in use')) return;
    await ark.leaveOut(c.of!, library: jw);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Whole(Text('Is everything safe?'))),
        body: Follow(
          to: Listenable.merge([ark, ark.copies, ark.steps, ark.folderOfJw, ark.updates]),
          builder: (context, _) {
            final look = Look.of(context), s = Safe.of(ark), c = ark.copies, green = look.dark ? const Color(0xff7fd1a0) : const Color(0xff2f7d55);
            Widget panel(List<Widget> all) => Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 4), child: Panel(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: all)));
            Widget when(DateTime? t, bool late) => Text(ago(t), style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: late ? look.ink : look.quiet));
            final n = s.cares.where((c) => !c.soft).length, now = DateTime.now();
            return Narrow(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: Panel(
                  colour: s.well ? green.withValues(alpha: look.dark ? .16 : .12) : look.some,
                  child: Row(children: [
                    Icon(s.well ? Icons.verified_user_rounded : Icons.shield_outlined, size: 40, color: s.well ? green : look.accent),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.well ? 'Everything is safe' : n == 1 ? 'One thing to look at' : '$n things to look at', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: look.ink)),
                        const SizedBox(height: 3),
                        Text(s.well ? holds(ark.study.notes.length, ark.study.marks.length) : 'Nothing is lost. This keeps it that way.', style: TextStyle(fontSize: 15, height: 1.4, color: look.quiet)),
                      ]),
                    ),
                  ]),
                ),
              ),
              if (s.cares.isNotEmpty) panel([for (final c in s.cares) _care(context, look, c)]),
              const Heading('Your devices'),
              panel([
                for (final d in s.devices)
                  Line(
                    icon: d.here ? Icons.check_circle_outline_rounded : Icons.devices_rounded,
                    title: d.name,
                    under: d.here ? (ark.syncing ? 'This one. ${ark.syncState}' : 'This one') : 'Last in step',
                    end: d.here && !ark.syncing ? null : when(d.last, d.last != null && now.difference(d.last!).inDays > Safe.deviceDays),
                  ),
              ]),
              if (s.libraries.isNotEmpty) ...[
                const Heading('JW Library'),
                panel([
                  for (final l in s.libraries) Line(icon: Icons.menu_book_rounded, title: l.name, under: l.here ? 'On this device. Last came in' : 'Last came in', end: when(l.last, l.last != null && now.difference(l.last!).inDays > Safe.libraryDays)),
                ]),
              ],
              const Heading('Backup'),
              panel([
                Line(
                  icon: Icons.inventory_2_outlined,
                  title: c.all.isEmpty ? 'None yet' : 'Last one',
                  under: c.all.isEmpty ? null : c.proving ? 'Opening it to see if it\'s right…' : c.proved == null ? 'Not opened yet' : 'Opened and compared, word for word: it\'s right',
                  end: c.all.isEmpty ? null : when(c.all.first.day, false),
                ),
                if (c.away.isNotEmpty) Line(icon: Icons.folder_outlined, title: 'Also in your folder', under: c.away),
              ]),
            ]);
          },
        ),
      );

  Widget _care(BuildContext context, Look look, Care c) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 12, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c.title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
          const SizedBox(height: 2),
          Text(c.under, style: TextStyle(fontSize: 14.5, height: 1.4, color: look.quiet)),
          if (c.remedy != Remedy.none || c.of != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(spacing: 8, runSpacing: 6, children: [
                if (c.remedy != Remedy.none) FilledButton.tonal(onPressed: () => _heal(context, ark, c.remedy), child: Text(_verb(c.remedy))),
                if (c.of != null) TextButton(onPressed: () => _leave(c), child: const Text('I don\'t use it any more')),
              ]),
            ),
        ]),
      );
}

/// On Home, and only when something wants looking at. "Later" is a week.
class SafeCard extends StatelessWidget {
  const SafeCard({super.key, required this.ark});
  final Ark ark;

  /// What Home says a word about: not what has a card of its own there.
  static Care? due(Ark ark, [DateTime? at]) {
    final now = at ?? DateTime.now();
    return Safe.of(ark, now).cares.where((c) => !c.soft && c.key != 'update' && now.millisecondsSinceEpoch > ark.choice('safe later ${c.key}', 0)).firstOrNull;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([ark.copies, ark.steps, ark.folderOfJw]),
        builder: (context, _) {
          final look = Look.of(context), c = due(ark);
          return AnimatedSize(
            duration: grows(context, 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: c == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Panel(
                      padding: const EdgeInsets.fromLTRB(18, 14, 12, 8),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: look.ink)),
                        const SizedBox(height: 2),
                        Text(c.under, style: TextStyle(fontSize: 14.5, height: 1.4, color: look.quiet)),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Wrap(spacing: 4, children: [
                            TextButton(onPressed: () => ark.choose('safe later ${c.key}', DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch), child: const Text('Later')),
                            TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SafePage(ark: ark))), child: const Text('Have a look')),
                          ]),
                        ),
                      ]),
                    ),
                  ),
          );
        },
      );
}
