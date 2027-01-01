import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;

import 'package:path_provider/path_provider.dart';

import 'ark.dart';
import 'catching.dart';
import 'evening.dart';
import 'follow.dart';
import 'home.dart';
import 'look.dart';
import 'title_bar.dart';
import 'window.dart';
import 'welcome.dart';
import 'wrong.dart';

void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Gentium Book Plus'], await rootBundle.loadString('fonts/OFL-gentium-book-plus.txt'));
    yield LicenseEntryWithLineBreaks(['Nunito'], await rootBundle.loadString('fonts/OFL-nunito.txt'));
    yield const LicenseEntryWithLineBreaks(['Words from speech'], 'The words: the English streaming model by Kroko (Banafo), CC BY-SA 4.0, as prepared for sherpa-onnx.\n\nThe voices: WeSpeaker, trained on VoxCeleb, CC BY 4.0.\n\nBoth are fetched only when asked for, from huggingface.co, and run on this device.');
    yield LicenseEntryWithLineBreaks(['Noto Sans'], await rootBundle.loadString('fonts/OFL-noto-sans.txt'));
    yield LicenseEntryWithLineBreaks(['English word list (SCOWL)'], await rootBundle.loadString('words/LICENCE.txt'));
  });
  final ark = Ark()..start();
  if (Platform.isWindows) unawaited(_place());
  // Windows: a backup opened with Ark comes as its path.
  final opened = args.where((a) => a.toLowerCase().endsWith('.jwlibrary')).map(File.new).where((f) => f.existsSync()).firstOrNull;
  runApp(App(ark: ark, opened: opened));
  // The build's launch check waits for this line. Keep it.
  WidgetsBinding.instance.addPostFrameCallback((_) => debugPrint('App: first frame'));
}

/// Opens where it was last closed, and remembers where that is.
Future<void> _place() async {
  final w = Window((await getApplicationSupportDirectory()).path)..restore();
  await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
  await Future<void>.delayed(const Duration(milliseconds: 60));
  w.shown();
  // When it's left or its size changes; now and then for one that only moved.
  _Placed(w);
  Timer.periodic(const Duration(minutes: 5), (_) => w.keep());
}

class _Placed with WidgetsBindingObserver {
  _Placed(this.window) {
    WidgetsBinding.instance.addObserver(this);
  }
  final Window window;
  Timer? _soon;
  @override
  void didChangeMetrics() {
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 700), window.keep);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => window.keep();
}

class App extends StatefulWidget {
  const App({super.key, required this.ark, this.opened});
  final Ark ark;
  final File? opened;
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  DateTime? _left;
  bool _told = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _watch();
    widget.ark.evening.begin();
  }

  Timer? _minutes;

  /// Only while Ark can be seen: what it changes is on the screen.
  void _watch() => _minutes ??= Timer.periodic(const Duration(minutes: 1), (_) {
        widget.ark.evening.look();
        widget.ark.newDay();
      });
  late final _both = Listenable.merge([widget.ark, widget.ark.evening, widget.ark.catching]);

  @override
  void dispose() {
    _minutes?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The window is closed: the last letters first.
  @override
  Future<ui.AppExitResponse> didRequestAppExit() async {
    try {
      await saveAll().timeout(const Duration(seconds: 4));
    } catch (_) {} // it was said, and there's nothing to wait for
    if (widget.ark.unsaved.value.isNotEmpty) await widget.ark.saveStuck();
    // Something isn't on the disk: that's said over the page, and only who
    // closes the window once more really leaves it.
    if (widget.ark.unsaved.value.isNotEmpty && !_told) {
      _told = true;
      return ui.AppExitResponse.cancel;
    }
    return ui.AppExitResponse.exit;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _watch();
      widget.ark.evening.begin();
    }
    if (state == AppLifecycleState.hidden) {
      _minutes?.cancel();
      _minutes = null;
      _left = DateTime.now();
      widget.ark.leaving();
      widget.ark.reminder.leaving();
    }
    if (state == AppLifecycleState.resumed && _left != null) {
      if (DateTime.now().difference(_left!) >= Duration(seconds: widget.ark.lockAfter)) {
        widget.ark.lockNow();
      }
      _left = null;
      widget.ark.back();
    }
  }

  @override
  Widget build(BuildContext context) => Follow(
        to: _both,
        of: () => (widget.ark.palette, widget.ark.tint, widget.ark.theme, widget.ark.moves, widget.ark.appSize, widget.ark.locked, widget.ark.stage, widget.ark.catching.now != null),
        builder: (context, _) {
          final ark = widget.ark;
          return MaterialApp(
            title: 'Ark',
            debugShowCheckedModeBanner: false,
            theme: Look.named(ark.palette, dark: false, tint: ark.tint).theme,
            darkTheme: Look.named(ark.palette, dark: true, tint: ark.tint).theme,
            localizationsDelegates: FlutterQuillLocalizations.localizationsDelegates,
            themeMode: ark.theme,
            // Over everything, so a locked Ark shows no open page either.
            builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: MediaQuery.disableAnimationsOf(context) || !ark.moves, textScaler: _Scaled(MediaQuery.textScalerOf(context), ark.appSize)), child: Stack(children: [Unmoved(on: ark.catching.now?.small ?? false, child: TitleBar(ark: ark, child: Stack(children: [
              ExcludeSemantics(excluding: ark.locked, child: ExcludeFocus(excluding: ark.locked, child: child!)),
              if (ark.locked) Positioned.fill(child: Locked(ark: ark)),
              if (!ark.locked) Positioned.fill(child: Unsaved(ark: ark)),
              Positioned.fill(child: Warm(evening: ark.evening, to: _both)),
            ]))),
              if (ark.catching.now != null && ark.stage == Stage.open) Positioned.fill(child: Overlay.wrap(child: CatchBox(ark: ark))),
            ])),
            home: switch (ark.stage) {
              Stage.starting => const Scaffold(),
              Stage.open => Home(ark: ark, opened: widget.opened),
              _ => Welcome(ark: ark),
            },
          );
        },
      );
}

/// The device's own letter size, times Ark's.
@immutable
class _Scaled extends TextScaler {
  const _Scaled(this.device, this.by);
  final TextScaler device;
  final double by;
  @override
  double scale(double fontSize) => device.scale(fontSize) * by;
  @override
  double get textScaleFactor => scale(14) / 14;
  @override
  bool operator ==(Object other) => other is _Scaled && other.device == device && other.by == by;
  @override
  int get hashCode => Object.hash(device, by);
}
