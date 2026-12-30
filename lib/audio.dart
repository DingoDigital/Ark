import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'look.dart';
import 'parts.dart';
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
  Ark get ark => widget.ark;

  Future<void> _while(Future<String?> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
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
    if (!mounted) return;
    setState(() => _busy = false);
    if (wrong != null) say(context, wrong);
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

  Future<void> _tap(Recorded c) => _while(() async {
        final p = ark.player;
        if (p.id == c.id && !p.ended) {
          await (p.playing ? p.hold() : p.on());
          return null;
        }
        if (!await ark.vault.hasFile(c.file)) return 'This recording is on ${ark.nameOf(c.on)}. The sound doesn\'t travel between devices yet.';
        try {
          await p.play(c.id, await ark.vault.file(c.file), c.mime, c.length);
        } on VaultError {
          rethrow;
        } catch (_) {
          await p.stop();
          return 'This device can\'t play that kind of file.';
        }
        return null;
      });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ark,
        builder: (context, _) {
          final look = Look.of(context), all = ark.clips;
          return Scaffold(
            appBar: AppBar(title: const Text('Audio'), actions: [if (MediaQuery.textScalerOf(context).scale(10) > 13 || MediaQuery.sizeOf(context).width < 360) IconButton(tooltip: 'Add a file', onPressed: _busy ? null : _add, icon: const Icon(Icons.add_rounded)) else TextButton.icon(onPressed: _busy ? null : _add, icon: const Icon(Icons.add_rounded, size: 20), label: const Text('Add a file')), const SizedBox(width: 10)]),
            body: Narrow(children: [
              Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 14), child: ListenableBuilder(listenable: ark.tape, builder: (context, _) => _tape(look, ark.tape))),
              if (all.isEmpty)
                Padding(padding: const EdgeInsets.fromLTRB(30, 14, 30, 20), child: Text('For talks and practice. Recordings are encrypted like the rest of Ark, and stay on this device.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.45, color: look.quiet)))
              else
                ListenableBuilder(listenable: ark.player, builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final c in all) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: _row(look, c))])),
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
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Record', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: look.ink)),
              Text('Keeps going while you use the rest of Ark.', style: TextStyle(fontSize: 14, height: 1.4, color: look.quiet)),
            ]),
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
          Text(clock(t.length), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: look.ink, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
        const SizedBox(height: 10),
        ExcludeSemantics(child: SizedBox(height: 46, child: CustomPaint(painter: _Levels([...t.levels], look.accent, look.much)))),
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

  Widget _row(Look look, Recorded c) {
    final p = ark.player, open = p.id == c.id, here = c.on == ark.vault.device, large = MediaQuery.textScalerOf(context).scale(10) > 14;
    final under = [dayName(c.made, DateTime.now()), if (c.length > Duration.zero) clock(c.length), here ? megabytes(c.size) : 'on ${ark.nameOf(c.on)}'].join(', ');
    final top = open && p.length > Duration.zero ? p.length : c.length;
    return Panel(
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          IconButton.filledTonal(
            tooltip: open && p.playing ? 'Pause' : 'Play',
            style: IconButton.styleFrom(backgroundColor: look.some, foregroundColor: here ? look.accent : look.quiet),
            icon: Icon(!here ? Icons.devices_rounded : open && p.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 26),
            onPressed: () => _tap(c),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _tap(c),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.title.isEmpty ? 'No name' : c.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: look.ink)),
                Text(under, style: TextStyle(fontSize: 13, height: 1.4, color: look.quiet)),
              ]),
            ),
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: 'More for ${c.title}',
            icon: Icon(Icons.more_vert_rounded, color: look.quiet),
            onSelected: (f) => f(),
            itemBuilder: (_) => [
              PopupMenuItem(value: () => _rename(c), child: const Text('Rename')),
              if (here) PopupMenuItem(value: () => _copy(c), child: const Text('Save a copy')),
              PopupMenuItem(value: () => _delete(c), child: const Text('Delete')),
            ],
          ),
        ]),
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
            child: Column(children: [
              Slider(max: top.inMilliseconds.toDouble().clamp(1, double.infinity), value: p.at.inMilliseconds.toDouble().clamp(0, top.inMilliseconds.toDouble().clamp(1, double.infinity)), semanticFormatterCallback: (v) => clock(Duration(milliseconds: v.round())), onChanged: p.ended ? null : (v) => p.seek(Duration(milliseconds: v.round()))),
              Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('${clock(p.at)} of ${clock(top)}', style: TextStyle(fontSize: 13, color: look.quiet, fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(width: 8),
                IconButton(tooltip: 'Back 10 seconds', icon: const Icon(Icons.replay_10_rounded), onPressed: p.ended ? null : () => p.seek(p.at - const Duration(seconds: 10))),
                IconButton(tooltip: 'On 10 seconds', icon: const Icon(Icons.forward_10_rounded), onPressed: p.ended ? null : () => p.seek(p.at + const Duration(seconds: 10))),
                if (!large) const SizedBox(width: 4),
                Tooltip(message: 'Speed', child: Pill('${p.speed == p.speed.roundToDouble() ? p.speed.round() : p.speed}×', on: p.speed != 1, onTap: () => p.atSpeed(p.speed == 1 ? 1.25 : p.speed == 1.25 ? 1.5 : p.speed == 1.5 ? 2 : 1))),
              ]),
            ]),
          ),
      ]),
    );
  }

  Future<void> _rename(Recorded c) async {
    final name = await askWords(context, 'Rename recording', had: c.title, yes: 'Rename');
    if (name != null) await ark.save([(kind: 'audio', id: c.id, fields: {'title': name})]);
  }

  Future<void> _copy(Recorded c) => _while(() async {
        final name = c.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();
        return await ark.native.save('${name.isEmpty ? 'Recording' : name}.${c.type}', await ark.vault.file(c.file)) ? 'Saved. That copy isn\'t encrypted.' : null;
      });

  Future<void> _delete(Recorded c) async {
    if (ark.player.id == c.id) await ark.player.stop();
    await ark.delete('audio', c.id);
    if (mounted) say(context, 'Recording deleted.', action: 'Undo', onAction: () => ark.restore('audio', c.id));
  }
}

/// How loud the last few seconds were.
class _Levels extends CustomPainter {
  const _Levels(this.all, this.ink, this.quiet);
  final List<double> all;
  final Color ink, quiet;
  @override
  void paint(Canvas canvas, Size size) {
    const step = 7.0;
    final n = (size.width / step).floor();
    for (var i = 0; i < n; i++) {
      final at = all.length - n + i, l = at < 0 ? 0.0 : all[at], h = 4 + l * (size.height - 4);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(i * step + step / 2, size.height / 2), width: 4, height: h), const Radius.circular(2)), Paint()..color = at < 0 ? quiet : ink);
    }
  }

  @override
  bool shouldRepaint(_Levels old) => true;
}
