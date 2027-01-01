import 'dart:math';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'jw/backup.dart';
import 'look.dart';
import 'motion.dart';
import 'parts.dart';
import 'questions.dart';
import 'wrong.dart';
import 'vault/intake.dart';

/// Shows from the press on that something's happening, until [work] is done.
Future<T> underWay<T>(BuildContext context, Future<T> Function() work) async {
  final over = OverlayEntry(builder: (context) {
    final look = Look.of(context);
    return Stack(children: [
      const ModalBarrier(dismissible: false, color: Color(0x33000000)),
      Center(child: Arrive(child: Material(color: look.card, elevation: 6, borderRadius: look.cardShape, child: const Padding(padding: EdgeInsets.fromLTRB(20, 18, 26, 18), child: TakingIn())))),
    ]);
  });
  Overlay.of(context, rootOverlay: true).insert(over);
  try {
    return await work();
  } finally {
    over.remove();
  }
}

/// Takes in a backup: checks it, asks what must be asked, says what changed.
Future<void> takeBackup(BuildContext context, Ark ark, Uint8List bytes) async {
  try {
    var (b, known) = await underWay(context, () async {
      final b = await Ark.look(bytes);
      return (b, await ark.whose(b));
    });
    if (!context.mounted) return;
    final here = Platform.isAndroid ? 'This phone' : Platform.isIOS ? 'This device' : 'This PC';
    var ours = known?.ours;
    if (known != null) {
      b = b.as(known.id, known.name);
    } else {
      // Its name may say nothing: then it's one of those that are known, or new.
      final all = ark.sources, mine = all.where((s) => s.ours).length;
      final to = await pop<(Opened, bool)>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Whose backup is this?'),
          content: Text(all.isEmpty ? 'It was made by JW Library on "${b.name}". Ark asks this once.' : 'The file only says "${b.name}". Choose the JW Library it\'s from, so that Ark knows what was deleted there.', style: const TextStyle(height: 1.45)),
          actionsOverflowButtonSpacing: 6,
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, (ark.unknown(b), false)), child: Text(all.any((s) => !s.ours) ? 'A new device' : 'Another device')),
            for (final s in all.where((s) => !s.ours)) OutlinedButton(onPressed: () => Navigator.pop(context, (b.as(s.id, s.name), false)), child: Text(s.name)),
            if (mine == 0) FilledButton(onPressed: () => Navigator.pop(context, (ark.unknown(b), true)), child: Text(here)),
            for (final s in all.where((s) => s.ours)) FilledButton(onPressed: () => Navigator.pop(context, (b.as(s.id, s.name), true)), child: Text(mine == 1 ? here : '$here (${s.name})')),
          ],
        ),
      );
      if (to == null || !context.mounted) return;
      (b, ours) = to;
    }
    var done = await underWay(context, () => ark.take(b, ours: ours!));
    if (!context.mounted) return;
    if (done.result == IntakeResult.askFirst) {
      final sure = await ask(context, 'Was that on purpose?', '${done.missing.length} things are gone from "${b.name}" since its last backup. If an old backup was restored there, tap Cancel. If you deleted them, tap Delete here too.', yes: 'Delete here too');
      if (!sure || !context.mounted) return;
      done = await underWay(context, () => ark.take(b, ours: ours!, sure: true));
      if (!context.mounted) return;
    }
    tellIntake(context, ark, done);
  } on BackupError catch (e) {
    if (context.mounted) say(context, e.message);
  } catch (e) {
    if (context.mounted) say(context, 'That didn\'t work, and nothing was changed. ${plainly(e)}');
  }
}

void tellIntake(BuildContext context, Ark ark, Intake done) {
    if (done.result == IntakeResult.older) return say(context, 'Ark already has this, or something newer. Nothing changed.');
    int notes(Iterable<String> k) => k.where((x) => x.startsWith('note/')).length;
    final parts = [
      if (done.notes > 0) '${done.notes} new ${done.notes == 1 ? 'note' : 'notes'}',
      if (done.marks > 0) '${done.marks} new ${done.marks == 1 ? 'highlight' : 'highlights'}',
      if (done.added > done.notes + done.marks) '${done.added - done.notes - done.marks} ${done.notes + done.marks > 0 ? 'other ' : ''}new',
      if (done.changed > 0) '${done.changed} changed',
      if (done.missing.isNotEmpty) '${done.missing.length} deleted',
      if (notes(done.cameBack) > 0) '${notes(done.cameBack)} you had deleted stay deleted (they\'re in the bin)',
      if (ark.questions.isNotEmpty) '${ark.questions.length} to answer',
    ];
    say(context, parts.isEmpty ? done.same > 0 ? 'Taken in. Ark had all of it already.' : 'Taken in. Nothing was new.' : 'Taken in: ${parts.join(', ')}.');
}

/// "JW Library has something new": on Home, and in Settings.
class FolderCard extends StatelessWidget {
  const FolderCard({super.key, required this.ark});
  final Ark ark;

  Future<void> _take(BuildContext context) async {
    try {
      var done = await ark.folderOfJw.take();
      if (!context.mounted) return;
      if (done.result == IntakeResult.askFirst) {
        final sure = await ask(context, 'Was that on purpose?', '${done.missing.length} things are gone from JW Library on this PC. If an old backup was restored there, tap Cancel. If you deleted them, tap Delete here too.', yes: 'Delete here too');
        if (!sure || !context.mounted) return;
        done = await ark.folderOfJw.take(sure: true);
        if (!context.mounted) return;
      }
      tellIntake(context, ark, done);
    } on BackupError catch (e) {
      if (context.mounted) say(context, e.message);
    } catch (e) {
      if (context.mounted) say(context, 'That didn\'t work, and nothing was changed. ${plainly(e)}');
    }
  }

  static String words(Difference d) {
    String n(int n, String one) => n == 1 ? '1 new $one' : '$n new ${one}s';
    final other = d.added - d.notes - d.marks;
    return [if (d.notes > 0) n(d.notes, 'note'), if (d.marks > 0) n(d.marks, 'highlight'), if (other > 0) '$other other new', if (d.changed > 0) '${d.changed} changed', if (d.gone > 0) '${d.gone} deleted'].join(', ');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ark.folderOfJw,
        builder: (context, _) {
          final look = Look.of(context), f = ark.folderOfJw, d = f.news;
          return AnimatedSize(duration: grows(context, 260), curve: Curves.easeOutCubic, alignment: Alignment.topCenter, child: d == null ? const SizedBox(width: double.infinity) : Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Panel(
              colour: look.some,
              child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 10, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('JW Library has something new', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: look.ink)),
                  const SizedBox(height: 3),
                  Text('On this PC: ${words(d)}', style: TextStyle(fontSize: 15, height: 1.4, color: look.quiet)),
                ]),
                if (f.taking) const TakingIn() else Wrap(spacing: 4, children: [
                  TextButton(onPressed: f.leave, child: const Text('Not these')),
                  FilledButton(onPressed: () => _take(context), child: const Text('Take in')),
                ]),
              ]),
            ),
          ));
        },
      );
}

/// Under way, for as long as it takes: Ark's boat on the waves.
class TakingIn extends StatefulWidget {
  const TakingIn({super.key, this.words = 'Taking it in…'});
  final String words;
  @override
  State<TakingIn> createState() => _TakingInState();
}

class _TakingInState extends State<TakingIn> with SingleTickerProviderStateMixin {
  late final _go = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.disableAnimationsOf(context) ? _go.stop() : _go.repeat();
  }

  @override
  void dispose() {
    _go.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Semantics(
      liveRegion: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        RepaintBoundary(child: CustomPaint(size: const Size(64, 38), painter: _Sails(_go, look.accent, look.card))),
        const SizedBox(width: 12),
        Text(widget.words, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
      ]),
    );
  }
}

class _Sails extends CustomPainter {
  _Sails(this.go, this.colour, this.sail) : super(repaint: go);
  final Animation<double> go;
  final Color colour, sail;
  @override
  void paint(Canvas canvas, Size s) {
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(12)));
    canvas.drawRect(Offset.zero & s, Paint()..color = colour.withValues(alpha: .16));
    final t = go.value * 2 * pi;
    canvas
      ..save()
      ..translate(s.width / 2, s.height * .66 + sin(t) * 1.6)
      ..rotate(sin(t + .8) * .1)
      ..drawPath(Path()..moveTo(0, -20)..lineTo(-11, -4)..lineTo(11, -4)..close(), Paint()..color = sail)
      ..drawPath(Path()..moveTo(-16, -5)..lineTo(16, -5)..lineTo(9, 5)..lineTo(-9, 5)..close(), Paint()..color = colour)
      ..restore();
    for (final (n, at) in const [(0, .72), (1, .84)]) {
      final p = Path()..moveTo(0, s.height);
      for (var x = 0.0; x <= s.width; x += 2) {
        p.lineTo(x, s.height * at + sin(x / s.width * 4 * pi + t * (n == 0 ? 1 : -1) + n) * 2);
      }
      canvas.drawPath(p..lineTo(s.width, s.height)..close(), Paint()..color = colour.withValues(alpha: n == 0 ? .45 : .7));
    }
  }

  @override
  bool shouldRepaint(_Sails old) => old.colour != colour || old.sail != sail;
}

/// Settings: whether and how often Ark looks at JW Library's folder.
class FolderPanel extends StatefulWidget {
  const FolderPanel({super.key, required this.ark});
  final Ark ark;
  @override
  State<FolderPanel> createState() => _FolderPanelState();
}

class _FolderPanelState extends State<FolderPanel> {
  String? _report;
  bool _testing = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.ark.folderOfJw,
        builder: (context, _) {
          final look = Look.of(context), ark = widget.ark, f = ark.folderOfJw, quiet = TextStyle(fontSize: 15, height: 1.45, color: look.quiet), r = _report;
          final at = f.looked == null ? 'Not looked yet.' : 'Looked at ${TimeOfDay.fromDateTime(f.looked!).format(context)}.';
          return Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('JW Library on this PC', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink)),
              const SizedBox(height: 6),
              Text('Ark looks at its notes now and then and tells you if something is new. It only reads, and nothing comes in until you say so.', style: quiet),
              const SizedBox(height: 14),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final (n, name) in const [(0, 'Off'), (5, '5 minutes'), (15, '15 minutes'), (60, 'Every hour')])
                  Pill(name, on: f.every == n, onTap: () async {
                    await ark.choose('jw folder', n);
                    if (mounted) setState(() {});
                  }),
              ]),
              const SizedBox(height: 12),
              Text(f.wrong.isNotEmpty ? f.wrong : f.news == null ? '$at${f.looked == null ? '' : ' Nothing new.'}' : at, style: quiet),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton(onPressed: f.busy ? null : () => f.look(again: true), child: Text(f.busy ? 'Looking' : 'Look now')),
                TextButton(
                  onPressed: _testing ? null : () async {
                    setState(() => _testing = true);
                    final all = await f.report().onError((e, _) => 'The test itself failed: ${e.runtimeType}');
                    if (mounted) {
                      setState(() {
                        _testing = false;
                        _report = all;
                      });
                    }
                  },
                  child: Text(_testing ? 'Testing' : 'Test it'),
                ),
              ]),
              if (r != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: look.page, borderRadius: BorderRadius.circular(14)),
                  child: SelectableText(r, style: TextStyle(fontSize: 14, height: 1.5, color: look.ink)),
                ),
                const SizedBox(height: 6),
                TextButton.icon(
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('Copy, to send to Claude'),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: r));
                    if (context.mounted) say(context, 'Copied. It has counts and sizes, none of your words.');
                  },
                ),
              ],
            ]),
          );
        },
      );
}

/// How a backup gets here, on this kind of device.
final howToBring = Platform.isAndroid || Platform.isIOS ? 'In JW Library, open Backup and restore, make a backup and share it to Ark. Or choose a file here.' : 'In JW Library, open Settings, then Backup and restore, and make a backup. Then choose it here, or drop it on Ark.';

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
      if (mounted) say(context, 'That didn\'t work, and nothing was changed. ${plainly(e)}');
    }
    if (mounted) setState(() => _busy = false);
  }

  void _questions() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Questions(ark: ark)));

  /// Whether that file went through the share menu.
  bool _shared = false;

  /// Puts a file where Luca wants it: 'share', 'save', or null if he went back.
  Future<String?> _hand(Source s, String name, Uint8List bytes) async {
    if (!ark.native.shares) return await ark.native.save(name, bytes) ? 'save' : null;
    final way = await pop<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('The file is ready'),
        content: Text(s.ours ? 'Share it and choose JW Library to restore it right away, or save it on this device.' : 'It\'s for JW Library on "${s.name}". Share it to get it there, or save it on this device.', style: const TextStyle(height: 1.45)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 'save'), child: const Text('Save')),
          FilledButton.icon(onPressed: () => Navigator.pop(context, 'share'), icon: const Icon(Icons.share_rounded, size: 20), label: const Text('Share')),
        ],
      ),
    );
    if (way == null) return null;
    return await (way == 'share' ? ark.native.share(name, bytes) : ark.native.save(name, bytes)) ? way : null;
  }

  Future<void> _make(Source s) => _while(() async {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        // So that what goes back to JW Library sits on the right words there too.
        await ark.recount(again: true).timeout(const Duration(seconds: 20)).onError((_, _) {});
        final file = await ark.make(s);
        if (!mounted) return;
        final way = await _hand(s, file.name, file.bytes);
        if (way == null) return;
        await file.given();
        _step = (s.id, file.name);
        _shared = way == 'share';
      });

  Future<void> _undo(Source s) => _while(() async {
        final way = await _hand(s, Ark.originalName(s), await ark.original(s));
        if (way == null || !mounted) return;
        way == 'share' ? say(context, 'Shared. In JW Library, tap Restore.') : say(context, 'Saved. Restore it in JW Library on "${s.name}".');
      });

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), questions = ark.questions.length;
    return Narrow(children: [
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
      if (ark.folderOfJw.possible) ...[
        Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: FolderCard(ark: ark)),
        Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: FolderPanel(ark: ark)),
      ],
      for (final s in ark.sources) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: _card(look, s)),
    ]);
  }

  static bool _old(Source s) => DateTime.now().difference(s.made) > const Duration(hours: 1);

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
          // What came in long ago says nothing about what was written since.
          if (_old(s)) Text('Restoring replaces everything in JW Library there, and its last backup is from ${time.toLowerCase().startsWith('today') || time.startsWith('Yesterday') ? time[0].toLowerCase() + time.substring(1) : time}. Make a new one there and bring it in first, or what you wrote since is lost.', style: words)
          else Text('Restoring replaces everything in JW Library there. Did you write or highlight anything on it since ${time.toLowerCase().startsWith('today') || time.startsWith('Yesterday') ? time[0].toLowerCase() + time.substring(1) : time}? Then make a new backup and bring it in first.', style: words),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (_old(s)) ...[
              FilledButton(onPressed: _busy ? null : () => _while(() => pickBackup(context, ark)), child: const Text('Bring in a new one')),
              OutlinedButton(onPressed: _busy ? null : () => _make(s), child: const Text('Nothing new since')),
            ] else FilledButton(onPressed: _busy ? null : () => _make(s), child: const Text('Nothing new since')),
            TextButton(onPressed: () => setState(() => _step = null), child: const Text('Cancel')),
          ]),
        ] else ...[
          Text(_shared ? 'Checked and shared' : 'Saved and checked', style: words.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(_shared && s.ours ? 'JW Library asks whether to restore it: tap Restore. If JW Library wasn\'t in the list, make the file again and tap Save. If anything looks wrong afterwards, "Undo a restore" gives you the backup from before.' : 'Now on "${s.name}": open JW Library, go to Backup and restore, choose Restore, and pick ${step.$2}. If anything looks wrong afterwards, "Undo a restore" gives you the backup from before.', style: words),
          const SizedBox(height: 12),
          Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: () => setState(() => _step = null), child: const Text('Got it'))),
        ],
      ]),
    );
  }
}
