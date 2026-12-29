import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

const serif = 'Gentium Book Plus';
const sans = 'Noto Sans';

/// Ark's colours, light and dark. One place, so a change is one change.
@immutable
class Look {
  const Look._({
    required this.bar,
    required this.chosen,
    required this.page,
    required this.soft,
    required this.some,
    required this.much,
    required this.line,
    required this.ink,
    required this.quiet,
    required this.accent,
    required this.marks,
  });

  final Color bar, chosen, page, soft, some, much, line, ink, quiet, accent;

  /// JW Library's six colours, 1 to 6: yellow, green, blue, pink, orange, purple.
  final List<Color> marks;

  Color mark(int colour) => colour >= 1 && colour <= 6 ? marks[colour - 1] : line;

  static const light = Look._(
    bar: Color(0xFF44609C),
    chosen: Color(0xFF44609C),
    page: Color(0xFFFFFFFF),
    soft: Color(0xFFEEF1F7),
    some: Color(0xFFDBE3F2),
    much: Color(0xFFC0CEE8),
    line: Color(0xFFD9DEE8),
    ink: Color(0xFF1C2434),
    quiet: Color(0xFF566074),
    accent: Color(0xFF2F4574),
    marks: [Color(0xFFF6D443), Color(0xFF86C872), Color(0xFF74B4EA), Color(0xFFF08FAE), Color(0xFFF3A24F), Color(0xFFAE92DC)],
  );

  static const dark = Look._(
    bar: Color(0xFF2C3F69),
    chosen: Color(0xFF5673B4),
    page: Color(0xFF161C2A),
    soft: Color(0xFF1F2738),
    some: Color(0xFF2B3853),
    much: Color(0xFF3B4D75),
    line: Color(0xFF303A50),
    ink: Color(0xFFE7EBF4),
    quiet: Color(0xFFA3AEC4),
    accent: Color(0xFFB4C6EE),
    marks: [Color(0xFFE3C445), Color(0xFF79B568), Color(0xFF69A3D4), Color(0xFFD9839F), Color(0xFFDB944B), Color(0xFF9F87C9)],
  );

  static Look of(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? dark : light;

  ThemeData theme(Brightness brightness) => ThemeData(
        brightness: brightness,
        fontFamily: sans,
        // Material spaces letters out; these two faces are drawn to sit closer.
        textTheme: const TextTheme(bodyMedium: TextStyle(letterSpacing: 0), bodyLarge: TextStyle(letterSpacing: 0)),
        scaffoldBackgroundColor: page,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF44609C), brightness: brightness, surface: page, onSurface: ink),
        appBarTheme: AppBarTheme(
          backgroundColor: bar,
          foregroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          titleTextStyle: const TextStyle(fontFamily: sans, fontSize: 20, fontWeight: FontWeight.w600, color: Colors.white),
        ),
        pageTransitionsTheme: const PageTransitionsTheme(builders: {
          TargetPlatform.android: _QuickPages(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
        }),
      );
}

/// Android's own page change, quick enough that a tap feels answered.
class _QuickPages extends PredictiveBackPageTransitionsBuilder {
  const _QuickPages();
  @override
  Duration get transitionDuration => const Duration(milliseconds: 280);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 220);
}
