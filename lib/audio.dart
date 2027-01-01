import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'bubble.dart';
import 'clouds.dart';
import 'ears.dart';
import 'follow.dart';
import 'look.dart';
import 'options.dart';
import 'parts.dart';
import 'player.dart';
import 'recording.dart';
import 'go.dart';
import 'rich.dart' show ClipPart;
import 'sound.dart';
import 'vault/vault.dart';

String clock(Duration d) => '${d.inHours > 0 ? '${d.inHours}:' : ''}${(d.inMinutes % 60).toString().padLeft(d.inHours > 0 ? 2 : 1, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
String megabytes(int bytes) => bytes < 100000 ? '${(bytes / 1000).ceil()} KB' : '${(bytes / 1e6).toStringAsFixed(1)} MB';

/// Recordings of talks and practice, and sound files that were added.
class AudioPage extends StatefulWidget {
  const AudioPage({super.key, required this.ark});
  final Ark ark;
  @override
  State<AudioPage> createState() => _AudioPageState();
}

class _AudioPageState extends State<AudioPage> {
  bool _busy = false;
  final _words = TextEditingController();

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  void _show(Recorded c) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => RecordingPage(ark: ark, id: c.id, words: _words.text.trim()))).ignore();
  Ark get ark => widget.ark;

  Future<void> _while(Future<String?> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    await _say(work);
    if (mounted) setState(() => _busy = false);
  }

  /// What goes on for a while, and as often as he likes: nothing waits for it.
  Future<void> _say(Future<String?> Function() work) async {
    String? wrong;
    try {
      wrong = await work();
    } on VaultError catch (e) {
      wrong = e.message;
    } on PlatformException catch (e) {
      wrong = e.message ?? 'That didn\'t work.';
    } catch (_) {
      wrong = 'That didn\'t work.';
    }
    if (mounted && wrong != null) say(context, wrong);
  }

  /// Words from speech, and the room it takes.
  List<Object?> _more() {
    final e = ark.ears, live = ark.choice('live words', true);
    return [
      if (e.ready) ...[
        Opt(live ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, 'Words while recording', () => ark.choose('live words', !live)),
        Opt(Icons.delete_sweep_outlined, 'Remove words from speech (${(Ears.size / 1e6).round()} MB)', () async {
          if (await ask(context, 'Remove what hears words?', 'Words that were written down stay. Ark can fetch it again any time.', yes: 'Remove', no: 'Keep')) await e.drop();
        }),
      ] else Opt(Icons.notes_rounded, 'Words from speech', () => bringEars(context, ark)),
    ];
  }

  Future<void> _record() => _while(() async {
        if (ark.player.playing) await ark.player.hold();
        return ark.tape.start();
      });

  Future<void> _add() => _while(() async {
        final got = await ark.native.pickSound();
        if (got == null) return null;
        final (name, bytes) = got;
        final dot = name.lastIndexOf('.');
        await ark.addAudio(bytes, dot < 1 ? name : name.substring(0, dot), dot < 1 ? 'mp3' : name.substring(dot + 1).toLowerCase());
        return null;
      });

  Future<void> _tap(Recorded c, [Duration? from]) => (ark.vault.holds(c.file) ? _while : _say)(() => ark.playClip(c, from: from));

  @override
  Widget build(BuildContext context) => Follow(
        to: ark,
        builder: (context, _) {
          final look = Look.of(context), all = ark.clips, changed = Listenable.merge([ark.player.what, ark.clouds, ark.scribe]), q = _words.text.trim();
          final found = q.isEmpty ? [for (final c in all) (c, '')] : [for (final c in all) if (ark.heardIn(c, q) case final s?) (c, s)];
          return Scaffold(
            appBar: AppBar(title: const Big('Audio'), actions: [if (MediaQuery.textScalerOf(context).scale(10) > 13 || MediaQuery.sizeOf(context).width < 360) IconButton(tooltip: 'Add a file', onPressed: _busy ? null : _add, icon: const Icon(Icons.add_rounded)) else TextButton.icon(onPressed: _busy ? null : _add, icon: const Icon(Icons.add_rounded, size: 20), label: const Text('Add a file')), if (ark.ears.can || ark.ears.ready) OptButton(tooltip: 'More to do', all: _more), const SizedBox(width: 6)]),
            // Only the rows that are seen, and each by itself.
            body: NarrowRows(count: 0, row: (_) => const SizedBox.shrink(), above: [
              Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 14), child: ListenableBuilder(listenable: ark.tape, builder: (context, _) => _tape(look, ark.tape))),
              if (all.length > 3 || all.isNotEmpty && q.isNotEmpty || all.any((c) => ark.saidIn(c.id) != null)) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: SearchPill(hint: 'Find a recording, or what\'s said in one', controller: _words, onChanged: (_) => setState(() {}))),
              if (q.isNotEmpty && found.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(30, 14, 30, 20), child: Text('No recording has that in it.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: look.quiet))),
              if (all.isEmpty)
                Padding(padding: const EdgeInsets.fromLTRB(30, 14, 30, 20), child: Text('For talks and practice. Recordings are encrypted like the rest of Ark, and stay on this device unless you put one in the cloud.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet))),
            ], cards: [
              for (final (c, heard) in found) ListenableBuilder(key: ValueKey(c.id), listenable: changed, builder: (_, _) => Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: _row(look, c, heard))),
              if (all.isNotEmpty && q.isEmpty)
                ListenableBuilder(
                  listenable: changed,
                  builder: (_, _) => Padding(
                    padding: const EdgeInsets.fromLTRB(30, 10, 30, 20),
                    child: Text(
                      ark.clouds.used == 0 ? 'Recordings stay on this device. To hear one on your others, put it in the cloud: the three dots beside it.' : 'In the cloud: ${megabytes(ark.clouds.used)} of ${Clouds.room ~/ 1000000} MB, encrypted.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, height: 1.45, color: look.quiet),
                    ),
                  ),
                ),
            ]),
          );
        },
      );

  Widget _tape(Look look, Tape t) {
    if (!t.going) {
      return Panel(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        child: Row(children: [
          Semantics(
            container: true,
            button: true,
            label: 'Record',
            excludeSemantics: true,
            child: Material(
              color: look.fill,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: _busy ? null : _record, child: const SizedBox(width: 72, height: 72, child: Icon(Icons.mic_rounded, size: 34, color: Colors.white))),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: MergeSemantics(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Record', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: look.ink)),
              Text('Keeps going while you use the rest of Ark.', style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)),
            ])),
          ),
        ]),
      );
    }
    final held = t.now == Taping.paused, saving = t.now == Taping.saving;
    return Panel(
      colour: look.some,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(held ? Icons.pause_rounded : Icons.fiber_manual_record_rounded, size: 18, color: held ? look.quiet : const Color(0xFFD04A52)),
          const SizedBox(width: 8),
          Expanded(child: Text(saving ? 'Saving…' : held ? 'Paused' : 'Recording', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: look.ink))),
          IconButton(tooltip: 'The whole screen', icon: const Icon(Icons.open_in_full_rounded, size: 20), onPressed: () => (Go.maybeOf(context)?.whole ?? (p) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => p)))(RecorderPage(ark: ark))),
          Text(clock(t.length), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: look.ink, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
        const SizedBox(height: 10),
        Levels(t),
        if (t.writes) Padding(padding: const EdgeInsets.only(top: 10), child: Text(t.latest.isEmpty ? 'What\'s said appears here.' : t.latest, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, height: 1.4, color: t.latest.isEmpty ? look.quiet : look.ink))),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(onPressed: saving ? null : () => _while(t.stop), icon: const Icon(Icons.stop_rounded, size: 20), label: const Text('Stop and keep')),
          OutlinedButton(onPressed: saving ? null : () => _while(() async {
            await (held ? t.on() : t.hold());
            return null;
          }), child: Text(held ? 'Go on' : 'Pause')),
          TextButton(onPressed: saving ? null : () async {
            if (await ask(context, 'Throw this recording away?', 'What was recorded so far is lost.', yes: 'Throw away', no: 'Go on recording')) await t.drop();
          }, child: const Text('Throw away')),
        ]),
      ]),
    );
  }

  Widget _row(Look look, Recorded c, [String heard = '']) {
    final p = ark.player, open = p.id == c.id, there = ark.clouds.where(c), here = there == Whereabouts.here, cloud = ark.clouds.has(c.id), waits = ark.clouds.waits(c.id), large = MediaQuery.textScalerOf(context).scale(10) > 14;
    final under = [dayName(c.made, DateTime.now()), if (c.length > Duration.zero) clock(c.length), megabytes(c.size), if (ark.scribe.going[c.id] case final f?) f == 0 ? 'Words to come' : 'Writing it down, ${(f * 100).round()}%' else if (ark.saidIn(c.id) != null) 'With words', whereItIs(ark, c)].where((s) => s.isNotEmpty).join(', ');
    final top = open && p.length > Duration.zero ? p.length : c.length;
    List<Object?> options() => [
          if (here) Opt(open && p.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, open && p.playing ? 'Pause' : 'Play', () => _tap(c)),
          Opt(Icons.open_in_full_rounded, 'Open', () => _show(c)),
          Opt(c.star ? Icons.star_border_rounded : Icons.star_rounded, c.star ? 'Not a favourite any more' : 'Favourite', () => ark.save([(kind: 'audio', id: c.id, fields: {'star': !c.star})])),
          Opt(Icons.edit_outlined, 'Rename', () => _rename(c)),
          Opt(Icons.history_edu_rounded, 'Put it in a study', () => putInScroll(context, ark, ClipPart(c.id))),
          if (here && ark.native.shares) Opt(Icons.ios_share_rounded, 'Share', () => _share(c)),
          if (here) Opt(Icons.save_alt_rounded, 'Save a copy', () => _copy(c)),
          null,
          if (waits)
            Opt(Icons.cloud_off_rounded, 'Don\'t put it in the cloud', () => ark.clouds.cancel(c.id))
          else if (!cloud && here)
            Opt(Icons.cloud_upload_outlined, 'Put it in the cloud', () => _up(c)),
          if (cloud && !here) Opt(Icons.cloud_download_outlined, 'Bring it to this device', () => _say(() => ark.clouds.fetch(c))),
          if (cloud && here) Opt(Icons.phonelink_erase_rounded, 'Take it off this device', () => _leave(c)),
          if (cloud) Opt(Icons.cloud_off_rounded, 'Take it out of the cloud', () => _say(() => ark.clouds.out(c))),
          null,
          Opt(Icons.delete_outline_rounded, 'Delete', () => _delete(c), grave: true),
        ];
    return Held(title: () => c.title, all: options, child: Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          OnItsWay(clouds: ark.clouds, id: c.id, child: IconButton.filledTonal(
            tooltip: open && p.playing ? 'Pause' : 'Play',
            style: IconButton.styleFrom(backgroundColor: look.some, foregroundColor: there == Whereabouts.elsewhere ? look.quiet : look.accent),
            icon: Icon(there == Whereabouts.elsewhere ? Icons.devices_rounded : !here ? Icons.cloud_download_outlined : open && p.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 26),
            onPressed: () => _tap(c),
          )),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _show(c),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(TextSpan(children: [if (c.star) WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: const EdgeInsets.only(right: 4), child: Icon(Icons.star_rounded, size: 17, color: look.accent, semanticLabel: 'Favourite'))), TextSpan(text: c.title.isEmpty ? 'No name' : c.title)]), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
                Text(under, style: TextStyle(fontSize: 13, height: 1.4, color: look.quiet)),
                if (heard.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(heard, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, height: 1.4, color: look.ink))),
              ]),
            ),
          ),
          OptButton(tooltip: 'More for ${c.title}', icon: Icons.more_vert_rounded, colour: look.quiet, all: options),
        ]),
        if (open && here)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
            child: Column(children: [
              SeekWave(clip: c, player: p, onSeek: (d) => _tap(c, d)),
              Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                ListenableBuilder(listenable: p, builder: (context, _) => Text('${clock(p.at)} of ${clock(top)}', style: TextStyle(fontSize: 13, color: look.quiet, fontFeatures: const [FontFeature.tabularFigures()]))),
                const SizedBox(width: 8),
                IconButton(tooltip: 'Back 10 seconds', icon: const Icon(Icons.replay_10_rounded), onPressed: p.ended ? null : () => p.seek(p.at - const Duration(seconds: 10))),
                IconButton(tooltip: 'On 10 seconds', icon: const Icon(Icons.forward_10_rounded), onPressed: p.ended ? null : () => p.seek(p.at + const Duration(seconds: 10))),
                if (!large) const SizedBox(width: 4),
                SpeedPill(p),
              ]),
            ]),
          ),
      ]),
    ));
  }

  Future<void> _rename(Recorded c) async {
    final name = await askWords(context, 'Rename recording', had: c.title, yes: 'Rename');
    if (name != null) await ark.save([(kind: 'audio', id: c.id, fields: {'title': name})]);
  }

  Future<void> _up(Recorded c) => _say(() async {
        if (ark.syncing) return ark.clouds.put(c);
        return 'First turn on "Keep them in step" in Settings, Devices.';
      });

  Future<void> _leave(Recorded c) async {
    if (!await ask(context, 'Take it off this device?', 'It stays in the cloud, and comes back when you play it.', yes: 'Take it off')) return;
    await _while(() async {
      await ark.clouds.leave(c);
      return null;
    });
  }

  static String _named(Recorded c) {
    final name = c.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();
    return '${name.isEmpty ? 'Recording' : name}.${c.type}';
  }

  Future<void> _share(Recorded c) => _while(() async {
        await ark.native.share(_named(c), await ark.vault.file(c.file));
        return null;
      });

  Future<void> _copy(Recorded c) => _while(() async {
        return await ark.native.save(_named(c), await ark.vault.file(c.file)) ? 'Saved. That copy isn\'t encrypted.' : null;
      });

  Future<void> _delete(Recorded c) async {
    if (ark.player.id == c.id) await ark.player.stop();
    await ark.delete('audio', c.id);
    if (mounted) say(context, 'Recording deleted.', action: 'Undo', onAction: () => ark.restore('audio', c.id));
  }
}
