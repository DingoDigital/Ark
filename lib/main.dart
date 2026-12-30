import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' show FlutterQuillLocalizations;

import 'ark.dart';
import 'home.dart';
import 'look.dart';
import 'welcome.dart';

void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Gentium Book Plus'], await rootBundle.loadString('fonts/OFL-gentium-book-plus.txt'));
    yield LicenseEntryWithLineBreaks(['Nunito'], await rootBundle.loadString('fonts/OFL-nunito.txt'));
    yield LicenseEntryWithLineBreaks(['Noto Sans'], await rootBundle.loadString('fonts/OFL-noto-sans.txt'));
  });
  final ark = Ark()..start();
  // Windows: a backup opened with Ark comes as its path.
  final opened = args.where((a) => a.toLowerCase().endsWith('.jwlibrary')).map(File.new).where((f) => f.existsSync()).firstOrNull;
  runApp(App(ark: ark, opened: opened));
  // The build's launch check waits for this line. Keep it.
  WidgetsBinding.instance.addPostFrameCallback((_) => debugPrint('App: first frame'));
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
      if (DateTime.now().difference(_left!) > const Duration(minutes: 1)) widget.ark.lockNow();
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
            theme: Look.named(ark.choice('palette', 'Lilac'), dark: false).theme,
            darkTheme: Look.named(ark.choice('palette', 'Lilac'), dark: true).theme,
            localizationsDelegates: FlutterQuillLocalizations.localizationsDelegates,
            themeMode: ark.theme,
            // Over everything, so a locked Ark shows no open page either.
            builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: MediaQuery.disableAnimationsOf(context) || !ark.moves), child: Stack(children: [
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
