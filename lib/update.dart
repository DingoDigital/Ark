import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:cryptography/dart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ark.dart';
import 'backups.dart' show TakingIn;
import 'look.dart';
import 'parts.dart';
import 'version.dart';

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
  Updates(this.ark, {this.build = thisBuild, bool? windows, bool? portable, this.ask = _ask, this.fetch = _fetch, this.waits = _waits})
      : windows = windows ?? Platform.isWindows,
        portable = portable ?? Platform.isWindows && !File('${File(Platform.resolvedExecutable).parent.path}\\unins000.exe').existsSync();
  final Ark ark;
  final int build;
  final bool windows;

  /// On Windows without the installer (it leaves its uninstaller beside Ark):
  /// a newer one is offered, and he fetches and unpacks it himself.
  final bool portable;
  final Future<Map<String, Object?>> Function() ask;
  final Future<(int, Stream<List<int>>)> Function(Uri, int from) fetch;

  /// How long to wait after each try that brought nothing.
  final List<Duration> waits;
  static const _waits = [Duration(seconds: 2), Duration(seconds: 5), Duration(seconds: 10), Duration(seconds: 20), Duration(seconds: 40)];

  Newer? newer;
  File? _ready;
  bool get ready => _ready != null;

  /// What the other devices, or the notes on this one, were kept with, when
  /// that's too new for this Ark: it has to be updated before they go on.
  int? _behind;
  int? get behind => _behind;
  set behind(int? n) {
    if (n == _behind) return;
    _behind = n;
    notifyListeners();
    if (n != null && newer == null && possible) look(quiet: true).ignore();
  }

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

  /// The bytes from [from] on, and where they really start: a server that can't
  /// go on in the middle begins again at 0.
  static Future<(int, Stream<List<int>>)> _fetch(Uri at, int from) async {
    final q = await _client.getUrl(at);
    if (from > 0) q.headers.set('range', 'bytes=$from-');
    final a = await q.close().timeout(const Duration(seconds: 45));
    // GitHub sends on to its own store, and nowhere else.
    if (a.redirects.any((r) => r.location.hasAuthority && (r.location.scheme != 'https' || !RegExp(r'(^|\.)(github\.com|githubusercontent\.com)$').hasMatch(r.location.host)))) throw const FormatException();
    final start = a.statusCode == 206 ? int.tryParse(RegExp(r'^bytes (\d+)-').firstMatch(a.headers.value('content-range') ?? '')?[1] ?? '') : a.statusCode == 200 ? 0 : null;
    if (start == null) {
      a.listen((_) {}).cancel().ignore();
      if (a.statusCode == 416) return (0, const Stream<List<int>>.empty());
      throw HttpException('${a.statusCode}');
    }
    return (start, a.timeout(const Duration(seconds: 30)));
  }

  void _say(String s) {
    said = s;
    notifyListeners();
  }

  /// At the start.
  Future<void> begin() async {
    if (!possible) return;
    // What an install left behind in Android is of no more use.
    if (!windows) ark.native.forgetInstalls().ignore();
    if (!ark.choice('updates', true)) return _tidy();
    await look(quiet: true);
  }

  /// One file at most is kept: the newest Ark that isn't in yet. What's put in,
  /// what's older and what nobody went on with is deleted.
  Future<void> _tidy() async {
    final n = newer, keep = n == null || portable ? null : _name(n);
    try {
      if (!await _place.exists()) return;
      await for (final f in _place.list()) {
        final name = f.path.split(RegExp(r'[/\\]')).last, age = DateTime.now().difference((await f.stat()).modified);
        if (keep != null && (name == keep || name == '$keep.part') && (windows || age < const Duration(days: 2))) continue;
        if (_ready?.path == f.path) _ready = null;
        await f.delete(recursive: true);
      }
    } catch (_) {} // the next time
  }

  /// Its own print is in the name, so parts of two files never mix.
  String _name(Newer n) => 'ark-${n.build}-${n.sha256.substring(0, 12)}.${windows ? 'exe' : 'apk'}';

  /// Back in front, which on a phone is what starting it mostly is.
  Future<void> back() async {
    if (possible && ark.choice('updates', true) && (_looked == null || DateTime.now().difference(_looked!) > const Duration(minutes: 20))) await look(quiet: true);
  }

  /// Asked every hour while Ark is open.
  Future<void> daily() async {
    if (possible && ark.choice('updates', true) && (_looked == null || DateTime.now().difference(_looked!) > const Duration(hours: 5))) await look(quiet: true);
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
      await _tidy();
      if (found != null && !portable && _ready == null) {
        final f = File('${_place.path}/${_name(found)}'), part = File('${f.path}.part');
        if (await isWhole(f.path, found.size, found.sha256)) _ready = f;
        had = await part.exists() ? (await part.length() / found.size).clamp(0, 1) : 0;
      }
      looking = false;
      _say(found == null ? 'This is the newest one.' : '');
      // Small, and no phone plan pays for it: it can be ready by itself.
      if (found != null && windows && !portable && _ready == null) await get();
    } catch (_) {
      looking = false;
      _say(quiet ? '' : 'Couldn\'t look for a newer version. Is this device online?');
    }
  }

  /// How much of it came before, when a download was broken off.
  double had = 0;
  bool _stop = false;
  var _halt = Completer<bool>();

  /// Ends the download, and keeps nothing of it.
  void stop() {
    _stop = true;
    if (!_halt.isCompleted) _halt.complete(false); // also where nothing comes any more
  }

  /// Fetches it. It only counts once every byte is what the build machine made.
  /// A bad connection only makes it slower: it goes on where it was, after a
  /// while, and also the next time Ark is open.
  Future<void> get() async {
    final n = newer;
    if (n == null || portable || going != null || ready) return;
    _stop = false;
    _halt = Completer();
    going = had;
    _say('');
    final to = File('${_place.path}/${_name(n)}'), part = File('${to.path}.part');
    var tries = 0;
    try {
      await _place.create(recursive: true);
      while (true) {
        final before = await part.exists() ? await part.length() : 0;
        try {
          if (before < n.size) await _more(n, part, before);
          break;
        } on FileSystemException {
          rethrow;
        } on IOException catch (_) {
          if (await _wait(part, before, tries++)) tries = 0;
        } on TimeoutException catch (_) {
          if (await _wait(part, before, tries++)) tries = 0;
        }
      }
      if (_stop) throw const _Stopped();
      if (!await isWhole(part.path, n.size, n.sha256)) throw const FormatException();
      _ready = await part.rename(to.path);
      _end('');
    } on _Stopped {
      await _gone(part);
      _end('');
    } on FormatException {
      await _gone(part);
      _end('The download wasn\'t whole, so it was thrown away. Try again.');
    } on FileSystemException catch (e) {
      await _gone(part);
      _end(const {28, 112}.contains(e.osError?.errorCode) ? 'There isn\'t enough room on this device for the update.' : 'The update couldn\'t be kept on this device. Try again.');
    } catch (_) {
      had = await part.exists() ? (await part.length() / n.size).clamp(0, 1) : 0;
      _end('The connection is too bad right now. What came so far is kept, and it goes on from there.');
    }
  }

  void _end(String s) {
    going = null;
    if (_ready != null || s.isEmpty) had = 0;
    _say(s);
  }

  static Future<void> _gone(File f) => f.delete().then((_) {}, onError: (_) {});

  /// Waits before the next try, longer each time. True if something came, so
  /// that a slow line isn't given up on.
  Future<bool> _wait(File part, int before, int tries) async {
    final came = (await part.exists() ? await part.length() : 0) > before;
    if (!came && tries >= waits.length) throw const _GaveUp();
    _say('The connection broke off. Ark goes on by itself.');
    final until = DateTime.now().add(waits[came ? 0 : tries]);
    while (DateTime.now().isBefore(until)) {
      if (_stop) throw const _Stopped();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    _say('');
    return came;
  }

  Future<void> _more(Newer n, File part, int before) async {
    final asked = fetch(n.file, before);
    await Future.any([asked, _halt.future]);
    if (_stop) {
      asked.then((a) => a.$2.listen((_) {}).cancel()).ignore();
      throw const _Stopped();
    }
    final (from, bytes) = await asked;
    if (from != 0 && from != before) throw const FormatException();
    final out = await part.open(mode: from == 0 ? FileMode.write : FileMode.append);
    var size = from, shown = from;
    final coming = StreamIterator(bytes);
    try {
      while (await Future.any([coming.moveNext(), _halt.future])) {
        final b = coming.current;
        size += b.length;
        if (size > n.size) throw const FormatException();
        await out.writeFrom(b);
        if (size - shown > n.size / 100) {
          shown = size;
          going = size / n.size;
          notifyListeners();
        }
      }
      if (_stop) throw const _Stopped();
      await out.flush();
    } finally {
      coming.cancel().ignore();
      await out.close();
    }
    // Broken off without a word.
    if (size < n.size) throw const HttpException('short');
  }

  /// Ark is about to close for its update.
  bool leaving = false;

  /// Puts it in. On Windows Ark closes and comes back; on Android the phone
  /// asks first. Says what's wrong, or null.
  Future<String?> put() async {
    final f = _ready, n = newer;
    if (f == null || n == null) return null;
    try {
      // Looked at once more, right before it's used.
      if (!await isWhole(f.path, n.size, n.sha256)) {
        _ready = null;
        await _gone(f);
        _say('');
        return 'The update was damaged, so it was thrown away. Try again.';
      }
      if (!windows) {
        final how = await ark.native.install(f.path);
        if (how == 'allow') return 'Allow Ark to install its updates there, then come back and tap Update again.';
        if (how == null || how == 'asked') return null;
        _ready = null;
        await _gone(f);
        _say('');
        return answered(how);
      }
      if (ark.tape.going) return 'A recording is being made. Finish it first.';
      leaving = true;
      notifyListeners();
      await saveAll();
      // The installer waits until this one is gone, and opens the new one.
      await Process.start(f.path, const ['/SILENT', '/SUPPRESSMSGBOXES', '/NORESTART'], mode: ProcessStartMode.detached);
      await ark.close();
      exit(0);
    } on PlatformException catch (e) {
      return e.message;
    } catch (_) {
      leaving = false;
      notifyListeners();
      return 'The update couldn\'t be put in. Nothing was changed.';
    }
  }

  /// What Android answered.
  static String answered(String how) => switch (how) {
        'stopped' => 'Not updated.',
        'key' => 'This update is signed with a new key, so it can\'t go over the Ark that\'s here. Save your recovery key, uninstall Ark, and install the new one from the releases page.',
        'other' => 'That file isn\'t a newer Ark, so it was thrown away.',
        'room' => 'There isn\'t enough room on this phone for the update.',
        _ => 'Android didn\'t take the update.',
      };
}

class _Stopped implements Exception {
  const _Stopped();
}

class _GaveUp implements Exception {
  const _GaveUp();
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
          final behind = u.behind != null, raises = n != null && (formatIn(n.name) ?? 0) > arkFormat;
          if (n == null && !behind) return const SizedBox.shrink();
          Widget words(String s) => Padding(padding: const EdgeInsets.only(top: 6), child: Text(s, style: TextStyle(fontSize: 14, height: 1.4, color: look.ink)));
          const waiting = 'Another device has a newer Ark that keeps things in a new way. Until this one is updated they wait for each other. Nothing is lost: what you write here goes across after.';
          if (n == null) {
            return Panel(
              colour: look.some,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Update Ark on this device', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink)),
                if (u.ark.stage != Stage.failed) words(waiting),
                if (u.said.isNotEmpty) words(u.said),
                const SizedBox(height: 14),
                Wrap(spacing: 10, runSpacing: 6, children: [
                  if (u.possible) FilledButton(onPressed: u.looking ? null : u.look, child: Text(u.looking ? 'Looking…' : 'Look for it')),
                  if (Platform.isIOS) Text('The newer one is in TestFlight.', style: TextStyle(fontSize: 14.5, color: look.quiet)) else TextButton(onPressed: () => launchUrl(Uri.parse(Newer.page), mode: LaunchMode.externalApplication), child: const Text('Releases page')),
                ]),
              ]),
            );
          }
          return Panel(
            colour: look.some,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(n.name.isEmpty ? 'A newer Ark' : '${n.name} is out', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: look.ink)),
              if (behind) ...[if (u.ark.stage != Stage.failed) words(waiting)] else if (raises) words('This one keeps things in a new way, so update every device. Until then they wait for each other, and nothing is lost.'),
              if (n.news.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(n.news, maxLines: 6, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, height: 1.45, color: look.ink))),
              if (u.said.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(u.said, style: TextStyle(fontSize: 14, height: 1.4, color: look.ink))),
              if (u.portable) Padding(padding: const EdgeInsets.only(top: 6), child: Text('This is the portable Ark: close it, and unpack the new one over it or beside it. Your notes stay.', style: TextStyle(fontSize: 14, height: 1.4, color: look.ink))),
              const SizedBox(height: 14),
              if (u.leaving)
                const TakingIn(words: 'Closing for a moment…')
              else if (u.going case final double g)
                Row(children: [Expanded(child: LinearProgressIndicator(value: g, minHeight: 8, borderRadius: BorderRadius.circular(4))), const SizedBox(width: 12), Text('${(g * 100).round()}%', style: TextStyle(fontFamily: round, fontWeight: FontWeight.w700, color: look.ink)), IconButton(tooltip: 'Stop the download', icon: const Icon(Icons.close_rounded, size: 20), onPressed: u.stop)])
              else
                Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (u.portable) FilledButton.icon(icon: const Icon(Icons.download_rounded, size: 20), label: Text('Download (${(n.size / 1000000).round()} MB)'), onPressed: () => launchUrl(n.file, mode: LaunchMode.externalApplication)) else FilledButton.icon(
                    icon: Icon(u.windows ? Icons.restart_alt_rounded : Icons.system_update_rounded, size: 20),
                    label: Text(!u.ready && u.had > 0 ? 'Go on from ${(u.had * 100).round()}%' : !u.ready ? 'Update (${(n.size / 1000000).round()} MB)' : u.windows ? 'Restart and update' : 'Update'),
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

/// The lines in Settings, Updates.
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
              under: Platform.isIOS ? 'They come through TestFlight.' : !u.possible ? 'This copy of Ark doesn\'t look for them.' : u.looking ? 'Looking…' : u.newer != null ? '${u.newer!.name} is out.' : u.said.isEmpty ? 'From Ark\'s releases page.' : u.said,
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

/// Whether the file at [path] is byte for byte what was promised.
Future<bool> isWhole(String path, int size, String sha256) => Isolate.run(() async {
    final f = File(path);
    if (!await f.exists() || await f.length() != size) return false;
    final sum = const DartSha256().newHashSink();
    await f.openRead().forEach(sum.add);
    sum.close();
    return [for (final b in (await sum.hash()).bytes) b.toRadixString(16).padLeft(2, '0')].join() == sha256;
  });
