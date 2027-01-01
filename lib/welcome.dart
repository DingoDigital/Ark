import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import 'ark.dart';
import 'boat.dart';
import 'copies.dart';
import 'joining.dart';
import 'look.dart';
import 'options.dart';
import 'out/sheet.dart';
import 'parts.dart';
import 'wrong.dart';
import 'update.dart' show UpdateCard;

/// The first start, and anything that keeps Ark from opening.
class Welcome extends StatefulWidget {
  const Welcome({super.key, required this.ark});
  final Ark ark;
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  final _key = TextEditingController();
  bool _joining = false;
  late bool _typing = widget.ark.stage == Stage.needsKey;
  bool _busy = false;
  String? _wrong;
  List<Copy> _spare = const [];
  (String, Uint8List)? _copy;

  @override
  void initState() {
    super.initState();
    if (widget.ark.stage == Stage.failed && widget.ark.folder != null) {
      widget.ark.spare.then((all) => mounted ? setState(() => _spare = all) : null, onError: (_) {});
    }
  }

  Future<void> _pickCopy() => _do(() async {
        final got = await widget.ark.native.pickCopy();
        if (got != null && mounted) {
          setState(() {
            _copy = got;
            _typing = true;
          });
        }
        return null;
      });

  Future<void> _enter() => _do(() => _copy == null ? widget.ark.useKey(_key.text) : widget.ark.openCopy(_copy!.$2, key: _key.text, files: Platform.isWindows ? Directory('${File(_copy!.$1).parent.path}/files') : null));

  Future<void> _scan() async {
    final key = await Navigator.of(context).push(MaterialPageRoute<String>(builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Scan my printed key')),
          body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: ScanCode(wants: false, onCode: null, onKey: Navigator.of(context).pop))))),
        )));
    if (key == null || !mounted) return;
    _key.text = key;
    await _enter();
  }

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _do(Future<String?> Function() work) async {
    setState(() {
      _busy = true;
      _wrong = null;
    });
    String? wrong;
    try {
      wrong = await work();
    } catch (e) {
      wrong = 'That didn\'t work. Nothing was lost. ${plainly(e)}';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _wrong = wrong;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), ark = widget.ark, failed = ark.stage == Stage.failed, needs = ark.stage == Stage.needsKey;
    final words = TextStyle(fontSize: 16, height: 1.5, color: look.ink);
    if (_joining && !failed && !needs) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, _) => setState(() => _joining = false),
        child: Scaffold(
          appBar: AppBar(leading: BackButton(onPressed: () => setState(() => _joining = false)), title: const Whole(Text('Join your other device'))),
          body: SafeArea(child: JoinPage(ark: ark, onType: () => setState(() {
            _joining = false;
            _typing = true;
          }))),
        ),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (!failed) const Padding(padding: EdgeInsets.only(bottom: 22), child: Boat()),
                Text('Ark', style: TextStyle(fontSize: 48, fontWeight: FontWeight.w800, color: look.accent)),
                const SizedBox(height: 10),
                Text(
                  failed
                      ? ark.problem
                      : needs
                          ? 'Your notes are here, but this device no longer has the key. Type your recovery key to open them.'
                          : _copy != null
                              ? 'Type the recovery key of the Ark this backup was made with.'
                          : _typing
                              ? 'On your other device, open Ark, then Settings, Devices, Add a device and Show the key. Type it here.'
                              : 'A private home for your study notes. Everything is encrypted on this device.',
                  style: words,
                ),
                const SizedBox(height: 26),
                if (failed && ark.updates.behind != null) UpdateCard(updates: ark.updates),
                if (failed && ark.updates.behind == null)
                  FilledButton(onPressed: _busy ? null : () => _do(() async {
                    await ark.start();
                    return null;
                  }), child: const Text('Try again')),
                if (failed && ark.lockedOut) ...[
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: _busy ? null : ark.typeKey, child: const Text('Type the recovery key')),
                ],
                if (failed && !ark.lockedOut && _spare.isNotEmpty && ark.updates.behind == null) ...[
                  const SizedBox(height: 22),
                  Text('Or open a backup Ark made here. What can\'t be opened now is kept beside it, not deleted. Whatever your other devices have since then comes back by itself.', style: words),
                  const SizedBox(height: 12),
                  for (final c in _spare.take(4))
                    Padding(padding: const EdgeInsets.only(bottom: 8), child: OutlinedButton(onPressed: _busy ? null : () => _do(() async => ark.openCopy(await c.file.readAsBytes())), child: Text('Open the backup of ${dayName(c.day, DateTime.now()).toLowerCase()}'))),
                  if (_wrong != null) Text(_wrong!, style: words),
                ],
                if (failed) const SizedBox.shrink() else if (_typing) ...[
                  TextField(contextMenuBuilder: wordMenu, 
                    controller: _key,
                    autofocus: true,
                    enabled: !_busy,
                    autocorrect: false,
                    enableSuggestions: false,
                    minLines: 2,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(fontSize: 18, letterSpacing: 1),
                    decoration: InputDecoration(border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)), labelText: 'Key', errorText: _wrong, errorMaxLines: 4),
                  ),
                  const SizedBox(height: 16),
                  if (!Platform.isWindows) ...[
                    OutlinedButton.icon(onPressed: _busy ? null : _scan, icon: const Icon(Icons.qr_code_scanner_rounded, size: 20), label: const Text('Scan my printed key')),
                    const SizedBox(height: 8),
                  ],
                  FilledButton(onPressed: _busy ? null : _enter, child: Text(needs || _copy != null ? 'Open' : 'Join')),
                  if (!needs) TextButton(onPressed: _busy ? null : () => setState(() {
                    _typing = false;
                    _copy = null;
                    _wrong = null;
                  }), child: const Text('Back')),
                ] else ...[
                  FilledButton(onPressed: _busy ? null : () => _do(() async {
                    await ark.create();
                    return null;
                  }), child: const Text('Start here')),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: _busy ? null : () => setState(() => _joining = true), child: const Text('I have Ark on another device')),
                  const SizedBox(height: 4),
                  TextButton(onPressed: _busy ? null : _pickCopy, child: const Text('Open a backup file')),
                  if (_wrong != null) Padding(padding: const EdgeInsets.only(top: 16), child: Text(_wrong!, style: words)),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows the key; used for adding a device and as the recovery key.
class KeyPage extends StatefulWidget {
  const KeyPage({super.key, required this.ark, this.adding = false});
  final Ark ark;
  final bool adding;
  @override
  State<KeyPage> createState() => _KeyPageState();
}

class _KeyPageState extends State<KeyPage> {
  Ark get ark => widget.ark;
  bool get adding => widget.adding;
  bool _busy = false;

  /// The page to keep in a drawer: printed, or as a file.
  Future<void> _sheet(Future<bool> Function(Uint8List pdf) way, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    String? said;
    try {
      if (await way(await keyPdf(ark.recoveryKey, DateTime.now()))) said = done;
    } catch (_) {
      said = 'The page couldn\'t be made.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (said != null && said.isNotEmpty) say(context, said);
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), key = ark.recoveryKey.split('-');
    return Scaffold(
      appBar: AppBar(title: Text(adding ? 'Add a device' : 'Recovery key')),
      body: Narrow(children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              adding
                  ? 'Install Ark on the other device, choose "I have Ark on another device", and type this key there.'
                  : 'If this device is lost or reset, this key is the only way back to your notes. Print it or write it down, and keep it somewhere safe. Nobody can make you a new one.',
              style: TextStyle(fontSize: 16, height: 1.5, color: look.ink),
            ),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
              decoration: BoxDecoration(color: look.soft, borderRadius: look.cardShape),
              child: Column(children: [
                for (var i = 0; i < 9; i += 3)
                  FittedBox(child: Text(key.sublist(i, i + 3).join(' - '), style: TextStyle(fontSize: 24, height: 1.6, letterSpacing: 2, fontWeight: FontWeight.w600, color: look.ink))),
              ]),
            ),
            const SizedBox(height: 12),
            Text('Whoever has this key can read your notes. Don\'t send it in a message.', style: TextStyle(fontSize: 13, height: 1.4, color: look.quiet)),
            const SizedBox(height: 16),
            if (!adding) ...[
              FilledButton.icon(onPressed: _busy ? null : () => _sheet((pdf) => ark.native.print('Key to my Ark', pdf, brief: true), ''), icon: const Icon(Icons.print_outlined), label: const Text('Print as a page')),
              const SizedBox(height: 8),
              OutlinedButton.icon(onPressed: _busy ? null : () => _sheet((pdf) => ark.native.save('Key to my Ark.pdf', pdf), 'Saved. Whoever has the file can read your notes.'), icon: const Icon(Icons.save_alt_rounded), label: const Text('Save as a PDF')),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copy'),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: ark.recoveryKey));
                if (context.mounted) say(context, 'Copied. Paste it into a password manager, then copy something else.');
              },
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Asks for this device's own fingerprint, face or PIN.
/// What a test answers in place of a finger.
@visibleForTesting
Future<bool> Function(String why)? ownerSays;

Future<bool> confirmOwner(String why) async {
  if (ownerSays case final says?) return says(why);
  try {
    return await LocalAuthentication().authenticate(localizedReason: why, persistAcrossBackgrounding: true);
  } catch (_) {
    return false;
  }
}

class Locked extends StatefulWidget {
  const Locked({super.key, required this.ark});
  final Ark ark;
  @override
  State<Locked> createState() => _LockedState();
}

class _LockedState extends State<Locked> {
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Something to be caught doesn't wait for a finger; the button is there after it.
      await widget.ark.catching.look();
      if (mounted && !widget.ark.catching.first) await _ask();
    });
  }

  Future<void> _ask() async {
    if (_asking) return;
    _asking = true;
    if (await confirmOwner('Open Ark')) widget.ark.unlocked();
    _asking = false;
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Material(
      color: look.page,
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.lock_rounded, size: 44, color: look.accent),
          const SizedBox(height: 18),
          FilledButton(onPressed: _ask, child: const Text('Unlock Ark')),
        ]),
      ),
    );
  }
}
