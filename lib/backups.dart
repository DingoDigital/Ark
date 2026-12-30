import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'jw/backup.dart';
import 'look.dart';
import 'parts.dart';
import 'questions.dart';
import 'vault/intake.dart';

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

/// How a backup gets here, on this kind of device.
final howToBring = Platform.isAndroid ? 'In JW Library, open Backup and restore, make a backup and share it to Ark. Or choose a file here.' : 'In JW Library, open Settings, then Backup and restore, and make a backup. Then choose it here, or drop it on Ark\'s settings.';

Future<void> pickBackup(BuildContext context, Ark ark) async {
  try {
    final bytes = await ark.native.pick();
    if (bytes != null && context.mounted) await takeBackup(context, ark, bytes);
  } on PlatformException catch (e) {
    if (context.mounted) say(context, e.message ?? 'That didn\'t work.');
  }
}

/// JW Library's backups, in and out. The steps show in the card itself.
class Backups extends StatefulWidget {
  const Backups({super.key, required this.ark});
  final Ark ark;
  @override
  State<Backups> createState() => _BackupsState();
}

class _BackupsState extends State<Backups> {
  bool _busy = false;

  /// The card that's a step further, and the file it made.
  (String, String?)? _step;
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

  void _questions() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Questions(ark: ark)));

  Future<void> _make(Source s) => _while(() async {
        final file = await ark.make(s);
        if (!await ark.native.save(file.name, file.bytes)) return;
        await file.given();
        _step = (s.id, file.name);
      });

  Future<void> _undo(Source s) => _while(() async {
        if (await ark.native.save(Ark.originalName(s), await ark.original(s)) && mounted) say(context, 'Saved. Restore it in JW Library on "${s.name}".');
      });

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), questions = ark.questions.length;
    final page = Narrow(children: [
      if (_busy) const Padding(padding: EdgeInsets.fromLTRB(24, 0, 24, 10), child: LinearProgressIndicator(minHeight: 4, borderRadius: BorderRadius.all(Radius.circular(2)))),
      if (questions > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Panel(padding: const EdgeInsets.symmetric(vertical: 6), colour: look.some, child: Line(icon: Icons.help_outline_rounded, title: questions == 1 ? '1 question for you' : '$questions questions for you', under: 'Changed on two devices', end: const Icon(Icons.chevron_right_rounded), onTap: _questions)),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Bring in a backup', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink)),
            const SizedBox(height: 6),
            Text(howToBring, style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet)),
            const SizedBox(height: 14),
            FilledButton.icon(onPressed: _busy ? null : () => _while(() => pickBackup(context, ark)), icon: const Icon(Icons.download_rounded, size: 20), label: const Text('Choose a backup')),
          ]),
        ),
      ),
      for (final s in ark.sources) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: _card(look, s)),
    ]);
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

  Widget _card(Look look, Source s) {
    final time = '${dayName(s.made, DateTime.now())}, ${TimeOfDay.fromDateTime(s.made).format(context)}', step = _step?.$1 == s.id ? _step : null;
    final words = TextStyle(fontSize: 15, height: 1.45, color: look.ink);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(s.name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink)),
        Text('Last backup: $time${s.ours ? '' : '. Another device'}', style: TextStyle(fontSize: 14, height: 1.5, color: look.quiet)),
        const SizedBox(height: 12),
        if (step == null)
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton(onPressed: _busy ? null : () => ark.questions.isNotEmpty ? _questions() : setState(() => _step = (s.id, null)), child: const Text('Make a file to restore')),
            TextButton(onPressed: _busy ? null : () => _undo(s), child: const Text('Undo a restore')),
          ])
        else if (step.$2 == null) ...[
          Text('Restoring replaces everything in JW Library there. Did you write or highlight anything on it since ${time.toLowerCase().startsWith('today') || time.startsWith('Yesterday') ? time[0].toLowerCase() + time.substring(1) : time}? Then make a new backup and bring it in first.', style: words),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton(onPressed: _busy ? null : () => _make(s), child: const Text('Nothing new since')),
            TextButton(onPressed: () => setState(() => _step = null), child: const Text('Cancel')),
          ]),
        ] else ...[
          Text('Saved and checked', style: words.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Now on "${s.name}": open JW Library, go to Backup and restore, choose Restore, and pick ${step.$2}. If anything looks wrong afterwards, "Undo a restore" gives you the backup from before.', style: words),
          const SizedBox(height: 12),
          Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: () => setState(() => _step = null), child: const Text('Got it'))),
        ],
      ]),
    );
  }
}
