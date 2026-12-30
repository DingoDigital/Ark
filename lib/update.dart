import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ark.dart';
import 'look.dart';
import 'parts.dart';

/// Which build this is; 0 for one that wasn't made by the build machine.
const thisBuild = int.fromEnvironment('BUILD');

/// A newer Ark on the releases page.
class Newer {
  const Newer(this.build, this.name, this.news, this.file, this.size, this.sha256);
  final int build, size;
  final String name, news, sha256;
  final Uri file;

  static const page = 'https://github.com/DingoDigital/Ark/releases';

  /// Null when [release], as GitHub tells it, has nothing newer than [than]
  /// for this kind of device, or isn't whole.
  static Newer? of(Map<String, Object?> release, {required int than, required bool windows, bool portable = false}) {
    final build = int.tryParse(RegExp(r'^build-(\d+)$').firstMatch('${release['tag_name']}')?[1] ?? '');
    if (build == null || build <= than) return null;
    for (final a in (release['assets'] as List? ?? const []).cast<Map<String, Object?>>()) {
      final digest = RegExp(r'^sha256:([0-9a-f]{64})$').firstMatch('${a['digest']}')?[1], size = a['size'], at = '${a['browser_download_url']}';
      if (a['name'] != (portable ? 'Ark-Windows-Portable.zip' : windows ? 'Ark-Windows.exe' : 'Ark-Android.apk') || digest == null || size is! int || size <= 0 || size > 400000000 || !at.startsWith('$page/download/')) continue;
      return Newer(build, '${release['name'] ?? ''}', '${release['body'] ?? ''}'.trim(), Uri.parse(at), size, digest);
    }
    return null;
  }
}

/// Looks for a newer Ark, fetches it, checks it, and hands it over. Nothing is
/// replaced before the user says so.
class Updates extends ChangeNotifier {
  Updates(this.ark, {this.build = thisBuild, bool? windows, bool? portable, this.ask = _ask, this.fetch = _fetch})
      : windows = windows ?? Platform.isWindows,
        portable = portable ?? Platform.isWindows && !File('${File(Platform.resolvedExecutable).parent.path}\\unins000.exe').existsSync();
  final Ark ark;
  final int build;
  final bool windows;

  /// On Windows without the installer (it leaves its uninstaller beside Ark):
  /// a newer one is offered, and he fetches and unpacks it himself.
  final bool portable;
  final Future<Map<String, Object?>> Function() ask;
  final Stream<List<int>> Function(Uri) fetch;

  Newer? newer;
  File? _ready;
  bool get ready => _ready != null;

  /// How far the download is, from 0 to 1.
  double? going;
  bool looking = false;

  /// How the last look ended.
  String said = '';
  DateTime? _looked;

  bool get possible => build > 0 && (windows || Platform.isAndroid);
  Directory get _place => Directory('${ark.folder}/update');

  static final _client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  static Future<Map<String, Object?>> _ask() async {
    final q = await _client.getUrl(Uri.parse('https://api.github.com/repos/DingoDigital/Ark/releases/latest'))
      ..headers.set('accept', 'application/vnd.github+json');
    final a = await q.close().timeout(const Duration(seconds: 30));
    final words = await utf8.decodeStream(a).timeout(const Duration(seconds: 30));
    if (a.statusCode != 200) throw HttpException('${a.statusCode}');
    return jsonDecode(words) as Map<String, Object?>;
  }

  static Stream<List<int>> _fetch(Uri at) async* {
    final a = await (await _client.getUrl(at)).close();
    if (a.statusCode != 200) throw HttpException('${a.statusCode}');
    yield* a.timeout(const Duration(seconds: 60));
  }

  void _say(String s) {
    said = s;
    notifyListeners();
  }

  /// At the start.
  Future<void> begin() async {
    if (!possible) return;
    // What an update left behind is of no more use once this one runs.
    unawaited(Future(() async {
      if (await _place.exists()) await _place.delete(recursive: true);
    }).onError((_, _) {}));
    if (!ark.choice('updates', true)) return;
    await look(quiet: true);
  }

  /// Asked every hour while Ark is open.
  Future<void> daily() async {
    if (possible && ark.choice('updates', true) && (_looked == null || DateTime.now().difference(_looked!) > const Duration(hours: 23))) await look(quiet: true);
  }

  Future<void> look({bool quiet = false}) async {
    if (looking || going != null) return;
    looking = true;
    _looked = DateTime.now();
    if (!quiet) _say('');
    try {
      final found = Newer.of(await ask(), than: build, windows: windows, portable: portable);
      if (found?.build != newer?.build) _ready = null;
      newer = found;
      looking = false;
      _say(found == null ? 'This is the newest one.' : '');
      // Small, and no phone plan pays for it: it can be ready by itself.
      if (found != null && windows && !portable && _ready == null) await get();
    } catch (_) {
      looking = false;
      _say(quiet ? '' : 'Couldn\'t look for a newer version. Is this device online?');
    }
  }

  /// Fetches it. It only counts once every byte is what the build machine made.
  Future<void> get() async {
    final n = newer;
    if (n == null || portable || going != null || ready) return;
    going = 0;
    _say('');
    final to = File('${_place.path}/${windows ? 'ark.exe' : 'ark.apk'}');
    IOSink? out;
    try {
      await _place.create(recursive: true);
      final sum = const DartSha256().newHashSink();
      out = to.openWrite();
      var size = 0, shown = 0;
      await for (final part in fetch(n.file)) {
        size += part.length;
        if (size > n.size) break;
        out.add(part);
        sum.add(part);
        if (size - shown > n.size / 100) {
          shown = size;
          going = size / n.size;
          notifyListeners();
          await out.flush();
        }
      }
      await out.close();
      sum.close();
      final got = [for (final b in (await sum.hash()).bytes) b.toRadixString(16).padLeft(2, '0')].join();
      if (size != n.size || got != n.sha256) throw const FormatException();
      _ready = to;
      going = null;
      _say('');
    } catch (e) {
      await out?.close().onError((_, _) {});
      await to.delete().then((_) {}, onError: (_) {});
      going = null;
      _say(e is FormatException ? 'The download wasn\'t whole, so it was thrown away. Try again.' : 'The download stopped. Try again when the connection is better.');
    }
  }

  /// Puts it in. On Windows Ark closes and comes back; on Android the phone
  /// asks first. Says what's wrong, or null.
  Future<String?> put() async {
    final f = _ready;
    if (f == null) return null;
    try {
      if (!windows) return await ark.native.install(f.path) == 'allow' ? 'Allow Ark to install its updates there, then come back and tap Update again.' : null;
      if (ark.tape.going) return 'A recording is being made. Finish it first.';
      await saveAll();
      // The installer waits until this one is gone, and opens the new one.
      await Process.start(f.path, const ['/SILENT', '/SUPPRESSMSGBOXES', '/NORESTART'], mode: ProcessStartMode.detached);
      await ark.close();
      exit(0);
    } on PlatformException catch (e) {
      return e.message;
    } catch (_) {
      return 'The update couldn\'t be put in. Nothing was changed.';
    }
  }

  /// What Android answered.
  static String answered(String how) => switch (how) {
        'stopped' => 'Not updated.',
        'key' => 'This update is signed with a new key, so it can\'t go over the Ark that\'s here. Save your recovery key, uninstall Ark, and install the new one from the releases page.',
        'room' => 'There isn\'t enough room on this phone for the update.',
        _ => 'Android didn\'t take the update.',
      };
}

/// On Home while there's a newer Ark; in Settings always, with the switch.
class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key, required this.updates});
  final Updates updates;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: updates,
        builder: (context, _) {
          final look = Look.of(context), u = updates, n = u.newer;
          if (n == null) return const SizedBox.shrink();
          return Panel(
            colour: look.some,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(n.name.isEmpty ? 'A newer Ark' : '${n.name} is out', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink)),
              if (n.news.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(n.news, maxLines: 6, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, height: 1.45, color: look.ink))),
              if (u.said.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(u.said, style: TextStyle(fontSize: 14, height: 1.4, color: look.ink))),
              if (u.portable) Padding(padding: const EdgeInsets.only(top: 6), child: Text('This is the portable Ark: close it, and unpack the new one over it or beside it. Your notes stay.', style: TextStyle(fontSize: 14, height: 1.4, color: look.ink))),
              const SizedBox(height: 14),
              if (u.going case final double g)
                Row(children: [Expanded(child: LinearProgressIndicator(value: g, minHeight: 8, borderRadius: BorderRadius.circular(4))), const SizedBox(width: 12), Text('${(g * 100).round()}%', style: TextStyle(fontFamily: round, fontWeight: FontWeight.w700, color: look.ink))])
              else
                Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (u.portable) FilledButton.icon(icon: const Icon(Icons.download_rounded, size: 20), label: Text('Download (${(n.size / 1000000).round()} MB)'), onPressed: () => launchUrl(n.file, mode: LaunchMode.externalApplication)) else FilledButton.icon(
                    icon: Icon(u.windows ? Icons.restart_alt_rounded : Icons.system_update_rounded, size: 20),
                    label: Text(!u.ready ? 'Update (${(n.size / 1000000).round()} MB)' : u.windows ? 'Restart and update' : 'Update'),
                    onPressed: () async {
                      if (!u.ready) await u.get();
                      if (!u.ready || !context.mounted || (u.windows && !u.ready)) return;
                      final wrong = await u.put();
                      if (wrong != null && context.mounted) say(context, wrong);
                    },
                  ),
                  TextButton(onPressed: () => launchUrl(Uri.parse(Newer.page), mode: LaunchMode.externalApplication), child: const Text('Releases page')),
                ]),
            ]),
          );
        },
      );
}

/// The line in Settings, About.
class UpdateLine extends StatelessWidget {
  const UpdateLine({super.key, required this.updates});
  final Updates updates;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: updates,
        builder: (context, _) {
          final u = updates;
          return Column(mainAxisSize: MainAxisSize.min, children: [
            Line(
              title: 'Newer versions',
              under: !u.possible ? 'This copy of Ark doesn\'t look for them.' : u.looking ? 'Looking…' : u.newer != null ? '${u.newer!.name} is out.' : u.said.isEmpty ? 'From Ark\'s releases page.' : u.said,
              end: !u.possible ? null : TextButton(onPressed: u.looking ? null : u.look, child: const Text('Look now')),
            ),
            if (u.possible)
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                title: Text('Look every day', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Look.of(context).ink)),
                subtitle: Text(u.portable ? 'Ark tells you, and you download it.' : u.windows ? 'Ark fetches it, and you say when to restart.' : 'You\'re asked before anything is downloaded.', style: TextStyle(fontSize: 14, color: Look.of(context).quiet)),
                value: u.ark.choice('updates', true),
                onChanged: (on) async {
                  await u.ark.choose('updates', on);
                  u.begin().ignore();
                },
              ),
          ]);
        },
      );
}
