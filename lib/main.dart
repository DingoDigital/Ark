import 'package:flutter/material.dart';

const ground = Color(0xFF44609C);

void main() {
  runApp(const App());
  // The build's launch check waits for this line. Keep it.
  WidgetsBinding.instance.addPostFrameCallback((_) => debugPrint('App: first frame'));
}

/// The empty first screen. Replace it with this project's own.
class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Ark',
        debugShowCheckedModeBanner: false,
        color: ground, // in the browser this is the page's theme-color
        theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: ground, brightness: Brightness.dark), scaffoldBackgroundColor: ground),
        home: const Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('Ark', style: TextStyle(fontSize: 32), textAlign: TextAlign.center),
                  SizedBox(height: 12),
                  Text('A private home for your study notes: gathers JW Library backups from every device, merges them, and adds rich notes.', textAlign: TextAlign.center),
                ]),
              ),
            ),
          ),
        ),
      );
}
