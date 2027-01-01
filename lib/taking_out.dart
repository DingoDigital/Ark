import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ark.dart';
import 'welcome.dart' show confirmOwner;
import 'look.dart';
import 'out/everything.dart';
import 'parts.dart';

/// Settings, Safety: everything out of Ark, as ordinary files.
class TakeOutPage extends StatefulWidget {
  const TakeOutPage({super.key, required this.ark});
  final Ark ark;

  /// Where a .zip is made before it's handed over. It isn't encrypted, so it
  /// never stays: Ark also clears it when it starts.
  static File between(Ark ark) => File('${ark.folder}/taking-out.zip');

  @override
  State<TakeOutPage> createState() => _TakeOutPageState();
}

class _TakeOutPageState extends State<TakeOutPage> {
  Ark get ark => widget.ark;

  /// How far it is, while it's busy.
  final _far = ValueNotifier<double?>(null);
  bool _stop = false, _saving = false;
  String _said = '';

  @override
  void dispose() {
    _stop = true;
    if (_far.value == null) _far.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_far.value != null || ark.lock && !await confirmOwner('Take everything out') || !mounted) return;
    final now = DateTime.now(), name = 'Ark ${now.year}-${'${now.month}'.padLeft(2, '0')}-${'${now.day}'.padLeft(2, '0')}';
    FolderBox? folder;
    String said;
    try {
      if (Platform.isWindows) {
        final inside = await ark.native.pickFolder();
        if (inside == null || !mounted) return;
        folder = await FolderBox.fresh(inside, name);
      }
      setState(() {
        _stop = _saving = false;
        _said = '';
        _far.value = 0;
      });
      final zip = TakeOutPage.between(ark), box = folder ?? ZipBox(zip.path);
      final TakenOut done;
      try {
        done = await Everything(ark).into(box, (far) {
          if (mounted) _far.value = far;
          return !_stop;
        });
      } finally {
        await box.close();
      }
      if (mounted) setState(() => _saving = true);
      if (folder == null && !await ark.native.saveFile('$name.zip', zip.path)) {
        said = '';
      } else {
        String n(int n, String one, String more) => '$n ${n == 1 ? one : more}';
        said = [
          'It\'s all in "${folder == null ? '$name.zip' : folder.dir.path}": ${[
            n(done.notes, 'note', 'notes'), n(done.studies, 'study', 'studies'), //
            if (done.pictures > 0) n(done.pictures, 'picture', 'pictures'), if (done.recordings > 0) n(done.recordings, 'recording', 'recordings'),
          ].join(', ')}. Start with "index".',
          if (done.elsewhere > 0) '${n(done.elsewhere, 'recording is', 'recordings are')} on another device: take everything out there as well.',
        ].join('\n\n');
      }
    } on Stopped {
      // Half of it is of no use, and it isn't encrypted.
      if (folder != null) await folder.dir.delete(recursive: true).catchError((_) => folder!.dir);
      said = 'Stopped. Nothing was left behind.';
    } on PlatformException catch (e) {
      said = e.message ?? 'That couldn\'t be saved.';
    } catch (_) {
      said = 'That didn\'t work. Is there room left for it?';
    } finally {
      await clearTakenOut(ark);
    }
    if (!mounted) return _far.dispose();
    setState(() {
      _far.value = null;
      _said = said;
    });
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), words = TextStyle(fontSize: 15.5, height: 1.5, color: look.ink), s = ark.study;
    Widget row(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 20, color: look.quiet)),
            const SizedBox(width: 14),
            Expanded(child: Text(text, style: words)),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: const Whole(Text('Take everything out'))),
      body: Narrow(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Yours, with or without Ark', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: look.ink)),
              const SizedBox(height: 14),
              row(Icons.description_outlined, 'Each note and study becomes a web page, in folders like yours: ${holds(s.notes.length, 0)}, ${s.pages.length} ${s.pages.length == 1 ? 'study' : 'studies'}. Any browser opens them.'),
              row(Icons.photo_library_outlined, 'Pictures and this device\'s recordings come along as ordinary files. Your answers, highlights and bookmarks as lists.'),
              row(Icons.menu_book_outlined, 'Of a publication only the place is given, not its words. Files of your own stay where they are.'),
              if (s.kept.isNotEmpty || s.closed.isNotEmpty) row(Icons.lock_rounded, 'What\'s in a locked folder stays out. Unlock the folder first to take it along.'),
              row(Icons.lock_open_rounded, 'These files aren\'t encrypted: whoever has them can read them. Keep them somewhere safe.'),
              const SizedBox(height: 6),
              ValueListenableBuilder(
                valueListenable: _far,
                builder: (context, far, _) => far == null
                    ? FilledButton.icon(onPressed: _go, icon: Icon(Platform.isWindows ? Icons.folder_outlined : Icons.folder_zip_outlined, size: 20), label: Text(Platform.isWindows ? 'Choose a folder' : 'Make a .zip'))
                    : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: far, minHeight: 7)),
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(child: Text(_saving ? 'Saving it…' : '${(far * 100).floor()}%', style: TextStyle(fontSize: 15, color: look.quiet))),
                          if (!_saving) TextButton(onPressed: () => _stop = true, child: const Text('Stop')),
                        ]),
                      ]),
              ),
              if (_said.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Semantics(liveRegion: true, child: Text(_said, style: words))),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Takes away a .zip that was left halfway, as when Ark was closed.
Future<void> clearTakenOut(Ark ark) async {
  final f = TakeOutPage.between(ark);
  try {
    if (await f.exists()) await f.delete();
  } on FileSystemException {
    // Next time.
  }
}
