import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'jw/backup.dart';
import 'look.dart';
import 'note_search.dart' show dayName;
import 'parts.dart';
import 'questions.dart';
import 'vault/intake.dart';
import 'welcome.dart';

const appVersion = '0.3.0';

/// Takes in a backup: checks it, asks what must be asked, says what changed.
Future<void> takeBackup(BuildContext context, Ark ark, Uint8List bytes) async {
  try {
    final b = await Ark.look(bytes);
    if (!context.mounted) return;
    final known = ark.sources.where((s) => s.id == b.source).firstOrNull;
    final here = Platform.isAndroid ? 'This phone' : 'This PC';
    var ours = known?.ours;
    if (ours == null) {
      ours = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Whose backup is this?'),
          content: Text('It was made by JW Library on "${b.name}". Ark asks this once.', style: const TextStyle(height: 1.45)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Another device')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(here)),
          ],
        ),
      );
      if (ours == null || !context.mounted) return;
    }
    var done = await ark.take(b, ours: ours);
    if (!context.mounted) return;
    if (done.result == IntakeResult.askFirst) {
      final sure = await ask(context, 'Was that on purpose?', '${done.missing.length} things are gone from "${b.name}" since its last backup. If an old backup was restored there, tap Cancel. If you deleted them, tap Delete here too.', yes: 'Delete here too');
      if (!sure || !context.mounted) return;
      done = await ark.take(b, ours: ours, sure: true);
      if (!context.mounted) return;
    }
    if (done.result == IntakeResult.older) return say(context, 'Ark already has this backup, or a newer one. Nothing changed.');
    int notes(Iterable<String> k) => k.where((x) => x.startsWith('note/')).length;
    final parts = [
      if (done.added > 0) '${done.added} new',
      if (done.changed > 0) '${done.changed} changed',
      if (done.missing.isNotEmpty) '${done.missing.length} deleted',
      if (notes(done.cameBack) > 0) '${notes(done.cameBack)} you had deleted stay deleted (they\'re in the bin)',
      if (ark.questions.isNotEmpty) '${ark.questions.length} to answer',
    ];
    say(context, parts.isEmpty ? 'Taken in. Nothing was new.' : 'Taken in: ${parts.join(', ')}.');
  } on BackupError catch (e) {
    if (context.mounted) say(context, e.message);
  } catch (e) {
    if (context.mounted) say(context, 'That didn\'t work, and nothing was changed. ($e)');
  }
}

class Backups extends StatefulWidget {
  const Backups({super.key, required this.ark});
  final Ark ark;
  @override
  State<Backups> createState() => _BackupsState();
}

class _BackupsState extends State<Backups> {
  bool _busy = false;
  Ark get ark => widget.ark;

  Future<void> _while(Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await work();
    } on BackupError catch (e) {
      if (mounted) say(context, e.message);
    } on PlatformException catch (e) {
      if (mounted) say(context, e.message ?? 'That didn\'t work.');
    } catch (e) {
      if (mounted) say(context, 'That didn\'t work, and nothing was changed. ($e)');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pick() => _while(() async {
        final bytes = await ark.native.pick();
        if (bytes != null && mounted) await takeBackup(context, ark, bytes);
      });

  void _go(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _make(Source s) async {
    if (ark.questions.isNotEmpty) return _go(Questions(ark: ark));
    final time = TimeOfDay.fromDateTime(s.made).format(context);
    if (!await ask(
      context,
      'Is this up to date?',
      'Restoring replaces everything in JW Library on "${s.name}". Its last backup here is from ${dayName(s.made, DateTime.now())} at $time.\n\nIf you wrote or highlighted anything there since then, make a new backup and bring it in first.',
      yes: 'Nothing new since',
    )) {
      return;
    }
    String? saved;
    await _while(() async {
      final file = await ark.make(s);
      if (!await ark.native.save(file.name, file.bytes)) return;
      await file.given();
      saved = file.name;
    });
    if (saved != null && mounted) await _how(s, saved!);
  }

  Future<void> _how(Source s, String name) => ask(context, 'Saved and checked', 'Now on "${s.name}": open JW Library, go to Backup and restore, choose Restore, and pick $name.\n\nIf anything looks wrong afterwards, "Undo a restore" here gives you the backup from before.', yes: 'Got it', no: 'Close');

  Future<void> _undo(Source s) => _while(() async {
        if (await ark.native.save(Ark.originalName(s), await ark.original(s)) && mounted) say(context, 'Saved. Restore it in JW Library on "${s.name}".');
      });

  Future<void> _rename() async {
    final c = TextEditingController(text: ark.deviceName);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('This device\'s name'),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.words, onSubmitted: (v) => Navigator.pop(context, v)),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Save'))],
      ),
    );
    if (name != null && name.trim().isNotEmpty) await ark.rename(name.trim());
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), sources = ark.sources, questions = ark.questions.length;
    final page = Scaffold(
      appBar: AppBar(title: const Text('Backups'), bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(3), child: LinearProgressIndicator(minHeight: 3)) : null),
      body: Narrow(children: [
        if (questions > 0)
          Line(icon: Icons.help_outline, title: questions == 1 ? '1 question for you' : '$questions questions for you', under: 'Changed on two devices', end: const Icon(Icons.chevron_right), onTap: () => _go(Questions(ark: ark))),
        const Heading('JW Library'),
        Line(
          icon: Icons.download_outlined,
          title: 'Bring in a backup',
          under: Platform.isAndroid ? 'Or in JW Library: Backup and restore, make a backup, and share it to Ark' : 'Or drop the file anywhere on this page',
          onTap: _busy ? null : _pick,
        ),
        for (final s in sources) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              decoration: BoxDecoration(color: look.soft, borderRadius: BorderRadius.circular(6)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(s.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: look.ink)),
                Text('Last backup: ${dayName(s.made, DateTime.now())}, ${TimeOfDay.fromDateTime(s.made).format(context)}${s.ours ? '' : '. Another device'}', style: TextStyle(fontSize: 13, height: 1.5, color: look.quiet)),
                const SizedBox(height: 10),
                FilledButton(onPressed: _busy ? null : () => _make(s), child: const Text('Make a file to restore')),
                TextButton(onPressed: _busy ? null : () => _undo(s), child: const Text('Undo a restore')),
              ]),
            ),
          ),
        ],
        const Heading('Your devices'),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18),
          title: Text('Keep them in step', style: TextStyle(fontSize: 16, color: look.ink)),
          subtitle: Text(ark.syncing ? ark.syncState : 'Encrypted before it leaves this device. The server can\'t read any of it.', style: TextStyle(fontSize: 13, height: 1.4, color: look.quiet)),
          value: ark.syncing,
          onChanged: ark.setSync,
        ),
        Line(icon: Icons.devices, title: 'Add a device', onTap: () async {
          if (ark.lock && !await confirmOwner('Show the key')) return;
          if (!ark.syncing) await ark.setSync(true);
          if (mounted) _go(KeyPage(ark: ark, adding: true));
        }),
        Line(icon: Icons.edit_outlined, title: 'This device\'s name', under: ark.deviceName, onTap: _rename),
        Line(
          icon: Icons.star_outline,
          title: 'Main device',
          under: ark.primary == ark.vault.device ? 'This one. Its JW Library decides the bookmarks.' : '${ark.primary == null ? 'None yet' : ark.nameOf(ark.primary!)}. Its JW Library decides the bookmarks.',
          end: ark.primary == ark.vault.device ? null : TextButton(onPressed: ark.becomePrimary, child: const Text('Use this one')),
        ),
        const Heading('Safety'),
        Line(icon: Icons.key_outlined, title: 'Recovery key', under: 'Write it down once. It\'s the only way back if this device is lost.', onTap: () async {
          if (ark.lock && !await confirmOwner('Show the key')) return;
          if (mounted) _go(KeyPage(ark: ark));
        }),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18),
          title: Text('Lock Ark', style: TextStyle(fontSize: 16, color: look.ink)),
          subtitle: Text('Asks for your fingerprint, face or PIN', style: TextStyle(fontSize: 13, color: look.quiet)),
          value: ark.lock,
          onChanged: (on) async {
            // Only on once it's certain it can be opened again.
            if (await confirmOwner(on ? 'Lock Ark with this' : 'Stop locking Ark')) return ark.setLock(on);
            if (context.mounted) say(context, 'Nothing changed. This device needs a PIN, fingerprint or face set up first.');
          },
        ),
        Line(icon: Icons.delete_outline, title: 'Bin', onTap: () => _go(Bin(ark: ark))),
        const Heading('Look'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          child: SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: const [ButtonSegment(value: ThemeMode.system, label: Text('Automatic')), ButtonSegment(value: ThemeMode.light, label: Text('Light')), ButtonSegment(value: ThemeMode.dark, label: Text('Dark'))],
            selected: {ark.theme},
            onSelectionChanged: (s) => ark.setTheme(s.first),
          ),
        ),
        Line(title: 'About Ark', under: 'Version $appVersion', onTap: () => showLicensePage(context: context, applicationName: 'Ark', applicationVersion: appVersion)),
      ]),
    );
    if (!Platform.isWindows) return page;
    return DropTarget(
      onDragDone: (d) => _while(() async {
        for (final f in d.files) {
          final bytes = await f.readAsBytes();
          if (mounted) await takeBackup(this.context, ark, bytes);
        }
      }),
      child: page,
    );
  }
}
