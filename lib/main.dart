import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;

import 'package:path_provider/path_provider.dart';

import 'ark.dart';
import 'home.dart';
import 'look.dart';
import 'update.dart';
import 'window.dart';
import 'welcome.dart';

void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  // The new Ark, asked by the old one to take its place: nothing is drawn.
  if (args.length == 2 && args[0] == '--replace') {
    takePlace(args[1]);
    return;
  }
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Gentium Book Plus'], await rootBundle.loadString('fonts/OFL-gentium-book-plus.txt'));
    yield LicenseEntryWithLineBreaks(['Nunito'], await rootBundle.loadString('fonts/OFL-nunito.txt'));
    yield LicenseEntryWithLineBreaks(['Noto Sans'], await rootBundle.loadString('fonts/OFL-noto-sans.txt'));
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
  Timer.periodic(const Duration(seconds: 4), (_) => w.keep());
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden) _left = DateTime.now();
    if (state == AppLifecycleState.resumed && _left != null) {
      if (DateTime.now().difference(_left!) >= Duration(seconds: widget.ark.lockAfter)) widget.ark.lockNow();
      _left = null;
      widget.ark.syncNow();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.ark,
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
            builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: MediaQuery.disableAnimationsOf(context) || !ark.moves, textScaler: _Scaled(MediaQuery.textScalerOf(context), ark.appSize)), child: Stack(children: [
              ExcludeSemantics(excluding: ark.locked, child: ExcludeFocus(excluding: ark.locked, child: child!)),
              if (ark.locked) Positioned.fill(child: Locked(ark: ark)),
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
