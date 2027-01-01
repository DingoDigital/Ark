import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr/qr.dart';

import 'ark.dart';
import 'boat.dart';
import 'look.dart';
import 'parts.dart';
import 'motion.dart';
import 'out/sheet.dart' show keyCode;
import 'vault/join.dart';
import 'welcome.dart' show KeyPage;

/// A QR code in Ark's own hand: soft dots, round corners, and the boat in the
/// middle. Always dark on white, so that every camera reads it.
class QrCard extends StatelessWidget {
  const QrCard(this.text, {super.key, this.size = 268});
  final String text;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'QR code for the other device',
        image: true,
        child: Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(size * .085),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size * .12), border: Border.all(color: Look.of(context).line)),
          child: Stack(alignment: Alignment.center, children: [
            Positioned.fill(child: CustomPaint(painter: _Dots(text))),
            ClipRRect(borderRadius: BorderRadius.circular(size * .045), child: SizedBox.square(dimension: size * .165, child: CustomPaint(painter: Boat.at(1)))),
          ]),
        ),
      );
}

class _Dots extends CustomPainter {
  _Dots(this.text);
  final String text;
  static const ink = Color(0xFF3B1F4E), eye = Color(0xFF5B2B4E);

  @override
  void paint(Canvas canvas, Size size) {
    final code = QrImage(QrCode(payload: QrPayload.fromString(text), errorCorrectLevel: QrErrorCorrectLevel.high)), n = code.moduleCount, u = size.width / n, mid = n / 2, paint = Paint()..color = ink;
    bool isEye(int r, int c) => (r < 7 && (c < 7 || c >= n - 7)) || (r >= n - 7 && c < 7);
    // The boat stands on what the code can do without.
    bool hidden(int r, int c) => (r + .5 - mid).abs() < n * .115 && (c + .5 - mid).abs() < n * .115;
    bool on(int r, int c) => r >= 0 && c >= 0 && r < n && c < n && !isEye(r, c) && !hidden(r, c) && code.isDark(r, c);
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        if (!on(r, c)) continue;
        // Neighbours flow together; a free side is round.
        final up = on(r - 1, c), down = on(r + 1, c), left = on(r, c - 1), right = on(r, c + 1), o = Radius.circular(u * .5);
        canvas.drawRRect(RRect.fromRectAndCorners(Rect.fromLTWH(c * u, r * u, u * 1.02, u * 1.02), topLeft: up || left ? Radius.zero : o, topRight: up || right ? Radius.zero : o, bottomLeft: down || left ? Radius.zero : o, bottomRight: down || right ? Radius.zero : o), paint);
      }
    }
    for (final (r, c) in [(0, 0), (0, n - 7), (n - 7, 0)]) {
      final at = Rect.fromLTWH(c * u, r * u, 7 * u, 7 * u);
      canvas
        ..drawDRRect(RRect.fromRectAndRadius(at, Radius.circular(2.1 * u)), RRect.fromRectAndRadius(at.deflate(u), Radius.circular(1.3 * u)), Paint()..color = eye)
        ..drawRRect(RRect.fromRectAndRadius(at.deflate(2 * u), Radius.circular(.9 * u)), Paint()..color = eye);
    }
  }

  @override
  bool shouldRepaint(_Dots old) => old.text != text;
}

/// Finds Ark's own code with the camera. Others it passes by, and says so.
class ScanCode extends StatefulWidget {
  const ScanCode({super.key, required this.onCode, required this.wants, this.onKey});
  final ValueChanged<JoinCode>? onCode;

  /// Takes the key from a printed page ([keySheet]).
  final ValueChanged<String>? onKey;

  /// Whether the code of a new device is looked for, or that of an old one.
  final bool wants;

  /// Stands in for the camera in tests.
  static Widget Function(ValueChanged<String> found)? camera;
  @override
  State<ScanCode> createState() => _ScanCodeState();
}

class _ScanCodeState extends State<ScanCode> {
  late final MobileScannerController? _c = ScanCode.camera == null ? MobileScannerController(formats: const [BarcodeFormat.qrCode]) : null;
  bool _done = false;
  String _said = '';

  @override
  void dispose() {
    _c?.dispose().ignore();
    super.dispose();
  }

  void _found(String s) {
    if (_done || !mounted) return;
    if (s.startsWith(keyCode)) {
      if (widget.onKey == null) return setState(() => _said = 'That\'s the page with your key. It\'s for the new device, not this one.');
      _done = true;
      HapticFeedback.mediumImpact();
      return widget.onKey!(s.substring(keyCode.length));
    }
    final code = JoinCode.parse(s);
    if (widget.onCode == null) return setState(() => _said = 'That isn\'t the page with your key.');
    if (code == null) return setState(() => _said = 'That isn\'t an Ark code.');
    if (code.fresh != widget.wants) return setState(() => _said = widget.wants ? 'That device has notes already. Scan the code on the new one.' : 'That device is new too. Scan the code on the one with your notes.');
    _done = true;
    HapticFeedback.mediumImpact();
    widget.onCode!(code);
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Column(children: [
      AspectRatio(
        aspectRatio: 1,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: ColoredBox(
            color: Colors.black,
            child: Stack(fit: StackFit.expand, children: [
              ScanCode.camera?.call(_found) ??
                  MobileScanner(
                    controller: _c,
                    onDetect: (all) => all.barcodes.map((b) => b.rawValue).nonNulls.forEach(_found),
                    errorBuilder: (context, e) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(e.errorCode == MobileScannerErrorCode.permissionDenied ? 'Ark may not use the camera. Allow it in the phone\'s settings for Ark, or type the key instead.' : 'The camera can\'t be used right now. Type the key instead.', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.45)),
                      ),
                    ),
                  ),
              const IgnorePointer(child: _Frame()),
            ]),
          ),
        ),
      ),
      SizedBox(height: 44, child: Center(child: Text(_said, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: look.ink)))),
    ]);
  }
}

/// Four corners that breathe while it looks.
class _Frame extends StatefulWidget {
  const _Frame();
  @override
  State<_Frame> createState() => _FrameState();
}

class _FrameState extends State<_Frame> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    still(context) ? _c.stop() : _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _Corners(CurvedAnimation(parent: _c, curve: Curves.easeInOut)));
}

class _Corners extends CustomPainter {
  _Corners(this.t) : super(repaint: t);
  final Animation<double> t;
  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(size.width * (.13 + .02 * t.value)), l = size.width * .13, o = size.width * .07, p = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 4; i++) {
      canvas
        ..save()
        ..translate(size.width / 2, size.height / 2)
        ..rotate(i * pi / 2)
        ..drawPath(Path()..moveTo(-r.width / 2, -r.height / 2 + l + o)..lineTo(-r.width / 2, -r.height / 2 + o)..arcToPoint(Offset(-r.width / 2 + o, -r.height / 2), radius: Radius.circular(o))..relativeLineTo(l, 0), p)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_Corners old) => false;
}

/// What the other device is, drawn small.
class _Number extends StatelessWidget {
  const _Number(this.n);
  final String n;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Semantics(
      label: n.split('').join(' '),
      excludeSemantics: true,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (final d in n.split('')) Container(width: 52, height: 64, margin: const EdgeInsets.symmetric(horizontal: 4), alignment: Alignment.center, decoration: BoxDecoration(color: look.some, borderRadius: BorderRadius.circular(16)), child: Text(d, style: TextStyle(fontFamily: round, fontSize: 32, fontWeight: FontWeight.w800, color: look.ink))),
      ]),
    );
  }
}

/// The page both sides of it share: one thing at a time, in the middle.
class _Steps extends StatelessWidget {
  const _Steps({required this.at, required this.title, required this.words, required this.child, this.below = const []});
  final Object at;
  final String title, words;
  final Widget child;
  final List<Widget> below;
  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), large = MediaQuery.sizeOf(context).height < 560 && MediaQuery.sizeOf(context).width > 640;
    final head = Column(crossAxisAlignment: large ? CrossAxisAlignment.start : CrossAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
      Text(title, textAlign: large ? TextAlign.start : TextAlign.center, style: TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w800, color: look.ink)),
      const SizedBox(height: 10),
      Text(words, textAlign: large ? TextAlign.start : TextAlign.center, style: TextStyle(fontSize: 16, height: 1.45, color: look.ink)),
    ]);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
        // From the size of one step to that of the next, without a jump.
        child: AnimatedSize(
          duration: grows(context, 240),
          curve: Curves.easeInOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
          duration: Duration(milliseconds: still(context) ? 0 : 240),
          child: KeyedSubtree(
            key: ValueKey(at),
            child: large
                ? ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Row(children: [
                      SizedBox(width: 268, child: Center(child: child)),
                      const SizedBox(width: 32),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [head, const SizedBox(height: 14), ...below])),
                    ]),
                  )
                : ConstrainedBox(constraints: const BoxConstraints(maxWidth: 400), child: Column(mainAxisSize: MainAxisSize.min, children: [head, const SizedBox(height: 24), child, const SizedBox(height: 18), ...below])),
          ),
          ),
        ),
      ),
    );
  }
}

/// The new device: shows its code (a PC) or scans the other's (a phone).
class JoinPage extends StatefulWidget {
  const JoinPage({super.key, required this.ark, required this.onType, this.scans});
  final Ark ark;

  /// Rather the typed key.
  final VoidCallback onType;
  final bool? scans;
  @override
  State<JoinPage> createState() => _JoinPageState();
}

class _JoinPageState extends State<JoinPage> {
  late final bool _scans = widget.scans ?? !Platform.isWindows;
  Joining? _j;
  JoinCode? _shown;
  String _number = '', _wrong = '';

  @override
  void initState() {
    super.initState();
    if (!_scans) _show();
  }

  @override
  void dispose() {
    _j?.stop();
    super.dispose();
  }

  void _show() {
    final code = JoinCode.make(fresh: true);
    setState(() {
      _shown = code;
      _wrong = _number = '';
    });
    _enter(code);
  }

  Future<void> _enter(JoinCode code) async {
    _j?.stop();
    final j = Joining(code, widget.ark.rooms);
    _scans ? setState(() => _j = j) : _j = j;
    try {
      final key = await j.enter(Platform.isWindows ? 'A Windows PC' : Platform.isIOS ? 'An iPhone or iPad' : 'A phone', (n) => mounted && _j == j ? setState(() => _number = n) : null);
      if (key == null || _j != j) return;
      final wrong = await widget.ark.useKey(key);
      if (wrong != null) throw JoinError(wrong);
      await j.entered();
    } on JoinError catch (e) {
      if (mounted && _j == j) setState(() => _wrong = e.message);
    } catch (e) {
      if (mounted && _j == j) setState(() => _wrong = 'That didn\'t work. Nothing was lost; start again.');
    }
  }

  /// The page with the key, for when there's no other device any more.
  Future<void> _sheet(String key) async {
    String? wrong;
    try {
      wrong = await widget.ark.useKey(key);
    } catch (_) {
      wrong = 'That didn\'t work. Nothing was lost; start again.';
    }
    if (wrong != null && mounted) setState(() => _wrong = wrong!);
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context), type = TextButton(onPressed: widget.onType, child: const Text('Type the key instead'));
    if (_wrong.isNotEmpty) {
      return _Steps(at: 'wrong', title: 'Not joined', words: _wrong, below: [type], child: FilledButton(onPressed: () => _scans
              ? setState(() {
                  _j?.stop();
                  _j = null;
                  _wrong = _number = '';
                })
              : _show(), child: const Text('Start again')));
    }
    final number = _number.isEmpty ? null : Column(children: [_Number(_number), const SizedBox(height: 10), Text('Your other device asks for this number.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: look.ink))]);
    if (!_scans) {
      return _Steps(at: 'show', title: 'Scan this with your phone', words: 'In Ark on your phone: Settings, Devices, Add a device, then Scan a code.', below: [?number, type], child: QrCard(_shown!.text));
    }
    if (_j != null) {
      return _Steps(at: 'wait', title: 'Now say yes there', words: 'Your other device asks whether to let this one in. Check that it shows the same number.', below: [const SizedBox(width: 160, child: LinearProgressIndicator(minHeight: 6, borderRadius: BorderRadius.all(Radius.circular(3)))), const SizedBox(height: 12), TextButton(onPressed: () => setState(() {
        _j?.stop();
        _j = null;
        _number = '';
      }), child: const Text('Cancel'))], child: _number.isEmpty ? const SizedBox(height: 64) : _Number(_number));
    }
    return _Steps(at: 'scan', title: 'Scan the other code', words: 'On the device that has your notes: Settings, Devices, Add a device. Or scan the page with your key, if you printed one.', below: [type], child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 300), child: ScanCode(wants: false, onKey: _sheet, onCode: _enter)));
  }
}

/// The device that has the notes: shows a code for a new phone, or scans that
/// of a new PC; then asks before it lets anything in.
class AddDevice extends StatefulWidget {
  const AddDevice({super.key, required this.ark, this.camera});
  final Ark ark;
  final bool? camera;
  @override
  State<AddDevice> createState() => _AddDeviceState();
}

class _AddDeviceState extends State<AddDevice> {
  late final bool _camera = widget.camera ?? widget.ark.native.phone;
  bool _scan = false, _busy = false;
  Joining? _j;
  JoinCode? _shown;
  ({String name, String number})? _who;
  String _wrong = '';
  bool? _in;

  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void dispose() {
    _j?.stop();
    super.dispose();
  }

  void _show() {
    final code = JoinCode.make(fresh: false);
    setState(() {
      _scan = false;
      _shown = code;
    });
    _knock(code);
  }

  void _look() {
    _j?.stop();
    setState(() {
      _scan = true;
      _j = null;
      _wrong = '';
      _who = null;
    });
  }

  Future<void> _knock(JoinCode code) async {
    _j?.stop();
    final j = _j = Joining(code, widget.ark.rooms);
    setState(() {
      _wrong = '';
      _who = null;
      _in = null;
      _busy = false;
    });
    try {
      final who = await j.knock();
      if (who != null && mounted && _j == j) {
        HapticFeedback.mediumImpact().ignore();
        setState(() => _who = who);
      }
    } on JoinError catch (e) {
      if (!mounted || _j != j) return;
      // A code that lay there too long is simply a new one.
      _scan ? setState(() => _wrong = e.message) : _show();
    }
  }

  Future<void> _admit() async {
    final j = _j!;
    setState(() => _busy = true);
    try {
      final there = await j.admit(widget.ark.recoveryKey);
      if (mounted && _j == j) setState(() => _in = there);
    } on JoinError catch (e) {
      if (mounted && _j == j) setState(() => _wrong = e.message);
    }
  }

  Widget _body(BuildContext context) {
    final look = Look.of(context), w = _who, again = _scan ? _look : _show;
    if (_wrong.isNotEmpty) return _Steps(at: 'wrong', title: 'Not added', words: _wrong, child: FilledButton(onPressed: again, child: const Text('Start again')));
    if (_in != null) {
      return _Steps(
        at: 'in',
        title: _in! ? '${w!.name} is in' : 'It has the key',
        words: _in! ? 'Your notes are on their way there. From now on both keep each other up to date.' : 'It hasn\'t answered yet. Check that it\'s online and shows your notes.',
        below: [FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done'))],
        child: const SizedBox(width: 260, child: Boat(height: 150)),
      );
    }
    if (w != null) {
      return _Steps(
        at: 'ask',
        title: '${w.name} wants to join',
        words: 'Does it show this number? If not, say no.',
        below: _busy
            ? [const SizedBox(width: 160, child: LinearProgressIndicator(minHeight: 6, borderRadius: BorderRadius.all(Radius.circular(3)))), const SizedBox(height: 12), Text('Letting it in', style: TextStyle(color: look.ink))]
            : [
                Wrap(spacing: 12, runSpacing: 8, alignment: WrapAlignment.center, children: [
                  OutlinedButton(onPressed: () {
                    _j!.refuse();
                    again();
                  }, child: const Text('No')),
                  FilledButton(onPressed: _admit, child: const Text('Let it in')),
                ]),
              ],
        child: _Number(w.number),
      );
    }
    final type = TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => KeyPage(ark: widget.ark, adding: true))), child: const Text('Show the key to type instead'));
    if (_scan && _j != null) return const _Steps(at: 'reach', title: 'Found it', words: 'Asking the new device for its name.', child: SizedBox(width: 160, child: LinearProgressIndicator(minHeight: 6, borderRadius: BorderRadius.all(Radius.circular(3)))));
    return _Steps(
      at: _scan ? 'scan' : 'show',
      title: _scan ? 'A new computer' : 'A new phone',
      words: _scan ? 'Open Ark there, choose "I have Ark on another device", and point this phone at its code.' : 'Open Ark there, choose "I have Ark on another device", and point it at this code.',
      below: [
        if (_camera)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Segments<bool>(all: const [(false, 'Show a code', Icons.qr_code_2_rounded), (true, 'Scan a code', Icons.qr_code_scanner_rounded)], chosen: _scan, onPick: (s) => s ? _look() : _show()),
          ),
        const SizedBox(height: 6),
        type,
      ],
      child: _scan ? ConstrainedBox(constraints: const BoxConstraints(maxWidth: 300), child: ScanCode(wants: true, onCode: _knock)) : QrCard(_shown!.text),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Whole(Text('Add a device'))), body: SafeArea(child: _body(context)));
}
