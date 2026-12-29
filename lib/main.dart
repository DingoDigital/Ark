import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'home.dart';
import 'look.dart';
import 'sample.dart';

void main() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Gentium Book Plus'], await rootBundle.loadString('fonts/OFL-gentium-book-plus.txt'));
    yield LicenseEntryWithLineBreaks(['Noto Sans'], await rootBundle.loadString('fonts/OFL-noto-sans.txt'));
  });
  runApp(const App());
  // The build's launch check waits for this line. Keep it.
  WidgetsBinding.instance.addPostFrameCallback((_) => debugPrint('App: first frame'));
}

class App extends StatefulWidget {
  const App({super.key});
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  final _study = sampleStudy(DateTime.now());

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Ark',
        debugShowCheckedModeBanner: false,
        color: Look.light.bar, // in the browser this is the page's theme-color
        theme: Look.light.theme(Brightness.light),
        darkTheme: Look.dark.theme(Brightness.dark),
        home: Home(study: _study),
      );
}
