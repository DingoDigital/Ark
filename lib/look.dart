import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'motion.dart';
import 'steady.dart';

/// Gentium for reading and writing, Nunito for everything that's a control.
const serif = 'Gentium Book Plus', sans = 'Noto Sans', round = 'Nunito';

/// Ark's colours and shapes: five looks, each light and dark, in any of the
/// theme colours. One place, so a change is one change.
@immutable
class Look extends ThemeExtension<Look> {
  const Look._(this.dark, this.shape, this._c);
  final bool dark;
  final List<int> _c;

  /// Corners of a card, a button and a tile.
  final (double, double, double) shape;

  Color get page => Color(_c[0]); // behind everything
  Color get card => Color(_c[1]); // what holds words
  Color get soft => Color(_c[2]); // a field or a quiet row in a card
  Color get some => Color(_c[3]); // a tint: chips, quiet buttons
  Color get much => Color(_c[4]); // a stronger tint
  Color get line => Color(_c[5]);
  Color get ink => Color(_c[6]);
  Color get quiet => Color(_c[7]);
  Color get accent => Color(_c[8]); // purple words and icons
  Color get fill => Color(_c[9]); // the main button, white on it
  Color get rail => Color(_c[10]);
  Color get railInk => Color(_c[11]);
  Color get railOn => Color(_c[12]);
  Color get railOnInk => Color(_c[13]);

  /// Cards have an edge where they'd otherwise vanish into the page.
  bool get edged => card == page || shape.$1 < 20;
  BorderRadius get cardShape => BorderRadius.circular(shape.$1);
  BorderRadius get tileShape => BorderRadius.circular(shape.$3);

  /// The colours of the boat's sunset, for the small tiles that name a thing.
  /// White on them can be read.
  static const _sunset = [Color(0xFFCF6650), Color(0xFFA8485C), Color(0xFF6B3A63), Color(0xFFB57B1E), Color(0xFF458A80), Color(0xFF5E7FB8)];
  Color sunset(int i) => dark ? Color.lerp(_sunset[i % 6], Colors.black, .16)! : _sunset[i % 6];

  /// A colour for what floats: over [on] it's the same paper, a little lighter.
  Color over(Color on) => dark ? Color.lerp(on, Colors.white, .09)! : Color.lerp(on, Colors.white, .38)!;

  /// A corner that bends the way a pebble does, not like a piece of a circle.
  static OutlinedBorder bend(double r, [BorderSide side = BorderSide.none]) => RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(r), side: side);
  List<BoxShadow> get lifted => [BoxShadow(color: Colors.black.withValues(alpha: dark ? .45 : .13), blurRadius: 18, offset: const Offset(0, 5))];

  /// JW Library's six colours, 1 to 6: yellow, green, blue, pink, orange, purple.
  static const _bright = [Color(0xFFF4D35E), Color(0xFF9BCF86), Color(0xFF8EC1EC), Color(0xFFF3A3BC), Color(0xFFF5B673), Color(0xFFBBA3E6)];
  static const _deep = [Color(0xFF74611B), Color(0xFF41683A), Color(0xFF335C7E), Color(0xFF7C4055), Color(0xFF7A4E24), Color(0xFF5B4785)];
  Color mark(int colour) => colour >= 1 && colour <= 6 ? (dark ? _deep : _bright)[colour - 1] : line;

  /// The same colour as a small dot, which has to stand out on its own.
  Color dot(int colour) => colour >= 1 && colour <= 6 ? (dark ? Color.lerp(_deep[colour - 1], _bright[colour - 1], .55)! : _bright[colour - 1]) : line;

  /// A note's background.
  Color paper(int colour) => colour >= 1 && colour <= 6 ? Color.lerp(card, mark(colour), dark ? .5 : .3)! : soft;

  /// The page behind a note of this colour: the note's own background.
  Color wash(int colour) => colour >= 1 && colour <= 6 ? paper(colour) : page;

  static const names = ['Lilac', 'Plum', 'Dusk', 'Paper', 'Night'];
  static const _light = [
    Look._(false, (26, 40, 20), [0xFFF2EEF8, 0xFFFFFFFF, 0xFFF5F1FA, 0xFFE6DEF2, 0xFFCFC1E6, 0xFFE0D8EC, 0xFF2A2338, 0xFF645A78, 0xFF68519A, 0xFF715AA3, 0xFFF2EEF8, 0xFF645A78, 0xFFDED3EF, 0xFF4B3878]),
    Look._(false, (16, 40, 16), [0xFFFFFFFF, 0xFFFFFFFF, 0xFFF6F4F9, 0xFFE9E3F2, 0xFFD3C7E6, 0xFFE1DBEA, 0xFF26212F, 0xFF655E72, 0xFF5F4B8B, 0xFF5F4B8B, 0xFFFFFFFF, 0xFF655E72, 0xFFE9E3F2, 0xFF4C3B73]),
    Look._(false, (14, 12, 12), [0xFFFAF9FB, 0xFFFFFFFF, 0xFFF1EFF4, 0xFFE3DFEA, 0xFFC9C1D8, 0xFFDFDBE6, 0xFF211D29, 0xFF5F596A, 0xFF4F3D7A, 0xFF4F3D7A, 0xFF4B3B72, 0xFFD9CFEC, 0xFF6A5896, 0xFFFFFFFF]),
    Look._(false, (20, 40, 16), [0xFFF5EFE4, 0xFFFFFBF3, 0xFFF8F2E7, 0xFFE8DFEE, 0xFFD3C5E2, 0xFFE5DCCB, 0xFF2C2620, 0xFF685D50, 0xFF65509A, 0xFF6E58A0, 0xFFF5EFE4, 0xFF685D50, 0xFFE2D6EC, 0xFF4A3877]),
    Look._(false, (22, 40, 20), [0xFFF3F3F6, 0xFFFFFFFF, 0xFFF1F1F5, 0xFFE4E0F0, 0xFFC8BFE2, 0xFFDADAE2, 0xFF111114, 0xFF55555F, 0xFF5A4494, 0xFF5A4494, 0xFF111114, 0xFFC9C9D2, 0xFF4A3C74, 0xFFFFFFFF]),
  ];
  static const _dark = [
    Look._(true, (26, 40, 20), [0xFF1A1624, 0xFF252031, 0xFF2E283C, 0xFF3A324D, 0xFF52466E, 0xFF3D3550, 0xFFEFEAF8, 0xFFB3A9C8, 0xFFC8B5EE, 0xFF765FAB, 0xFF1A1624, 0xFFB3A9C8, 0xFF3A324D, 0xFFE2D6F8]),
    Look._(true, (16, 40, 16), [0xFF17141D, 0xFF17141D, 0xFF221E2A, 0xFF30293C, 0xFF463B59, 0xFF373041, 0xFFECE8F2, 0xFFABA3B8, 0xFFC0ACE4, 0xFF6D58A0, 0xFF17141D, 0xFFABA3B8, 0xFF30293C, 0xFFDACDF2]),
    Look._(true, (14, 12, 12), [0xFF121016, 0xFF1B1820, 0xFF24202B, 0xFF312B3B, 0xFF463E56, 0xFF332E3D, 0xFFEAE7EF, 0xFFA7A0B3, 0xFFBCA9E2, 0xFF68549A, 0xFF2B2340, 0xFFBDB1D4, 0xFF4A3D6B, 0xFFFFFFFF]),
    Look._(true, (20, 40, 16), [0xFF1C1814, 0xFF28231D, 0xFF312B24, 0xFF3B3344, 0xFF52466A, 0xFF40382E, 0xFFF3ECE1, 0xFFB9AD9C, 0xFFCBB8EE, 0xFF755FA9, 0xFF1C1814, 0xFFB9AD9C, 0xFF3B3344, 0xFFE3D7F7]),
    Look._(true, (22, 40, 20), [0xFF000000, 0xFF131316, 0xFF1C1C21, 0xFF2A2535, 0xFF43395C, 0xFF2A2A31, 0xFFF2F2F5, 0xFFA6A6B2, 0xFFC3AEEA, 0xFF6E59A3, 0xFF000000, 0xFFA6A6B2, 0xFF2F2741, 0xFFE6DAFB]),
  ];

  /// Theme colours: the hue the purples turn to, and how strong it is.
  static const tints = {'Purple': (262.0, 1.0), 'Indigo': (232.0, 1.1), 'Blue': (208.0, 1.25), 'Teal': (178.0, 1.1), 'Green': (142.0, .9), 'Bronze': (32.0, 1.15), 'Rust': (12.0, 1.25), 'Rose': (335.0, 1.15), 'Slate': (220.0, .32)};
  static final _made = <String, Look>{};

  static Look named(String? name, {required bool dark, String tint = 'Purple'}) {
    final base = (dark ? _dark : _light)[names.indexOf(name ?? '').clamp(0, names.length - 1)], to = tints[tint];
    if (to == null || tint == 'Purple') return base;
    return _made['$name $dark $tint'] ??= Look._(dark, base.shape, [for (final c in base._c) _turned(c, to.$1, to.$2)]);
  }

  /// The same colour in another hue, exactly as light as before, so words stay
  /// as readable on it as they were.
  static int _turned(int c, double hue, double strength) {
    final from = Color(c), h = HSLColor.fromColor(from);
    if (h.saturation < .02 || h.hue < 225 || h.hue > 300) return c;
    final aim = from.computeLuminance(), s = (h.saturation * strength).clamp(0.0, 1.0);
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 18; i++) {
      final mid = (low + high) / 2;
      HSLColor.fromAHSL(1, hue, s, mid).toColor().computeLuminance() < aim ? low = mid : high = mid;
    }
    return HSLColor.fromAHSL(1, hue, s, low).toColor().toARGB32();
  }
  static Look of(BuildContext context) => Theme.of(context).extension<Look>() ?? _light[0];

  @override
  Look copyWith() => this;
  @override
  Look lerp(Look? other, double t) => t < .5 || other == null ? this : other;

  /// Made once: a new one would redraw every screen each time something's saved.
  static final _themes = Expando<ThemeData>();
  ThemeData get theme => _themes[this] ??= _theme;

  ThemeData get _theme {
    final button = RoundedRectangleBorder(borderRadius: BorderRadius.circular(shape.$2));
    const words = TextStyle(fontFamily: round, fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0);
    const room = EdgeInsets.symmetric(horizontal: 20, vertical: 12);
    final base = ThemeData(
      brightness: dark ? Brightness.dark : Brightness.light,
      fontFamily: round,
      extensions: [this],
      scaffoldBackgroundColor: page,
      dividerColor: line,
      hoverColor: accent.withValues(alpha: .06),
      // A tint while it's pressed, no ripple: calmer, and nothing to work out.
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: accent.withValues(alpha: dark ? .14 : .09),
      colorScheme: ColorScheme.fromSeed(seedColor: fill, brightness: dark ? Brightness.dark : Brightness.light).copyWith(
        primary: fill, onPrimary: Colors.white, secondaryContainer: some, onSecondaryContainer: ink, surface: card, onSurface: ink, onSurfaceVariant: quiet, outline: quiet, outlineVariant: line, surfaceContainerHighest: some, //
      ),
    );
    return base.copyWith(
      // Material spaces letters out; these faces are drawn to sit closer.
      textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink).copyWith(
            bodyLarge: TextStyle(fontFamily: round, letterSpacing: 0, fontSize: 16, fontWeight: FontWeight.w500, color: ink),
            bodyMedium: TextStyle(fontFamily: round, letterSpacing: 0, fontSize: 15, fontWeight: FontWeight.w500, color: ink),
          ),
      appBarTheme: AppBarTheme(
        backgroundColor: page,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(fontFamily: round, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -.2, color: ink),
      ),
      iconTheme: IconThemeData(color: accent),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: fill, foregroundColor: Colors.white, shape: button, textStyle: words, padding: room, minimumSize: const Size(48, 44), elevation: 0)),
      outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(foregroundColor: accent, side: BorderSide(color: much), shape: button, textStyle: words, padding: room, minimumSize: const Size(48, 44))),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: accent, shape: button, textStyle: words, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), minimumSize: const Size(44, 40))),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(backgroundColor: soft, foregroundColor: quiet, selectedBackgroundColor: fill, selectedForegroundColor: Colors.white, side: BorderSide(color: line), shape: button, textStyle: words.copyWith(fontSize: 14)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : quiet),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? fill : some),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      sliderTheme: SliderThemeData(activeTrackColor: fill, inactiveTrackColor: some, thumbColor: fill, overlayColor: fill.withValues(alpha: .12)),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: fill, linearTrackColor: some),
      textSelectionTheme: TextSelectionThemeData(cursorColor: accent, selectionColor: accent.withValues(alpha: .28), selectionHandleColor: accent),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: dark ? much : ink,
        contentTextStyle: const TextStyle(fontFamily: round, fontSize: 15, fontWeight: FontWeight.w500, color: Colors.white),
        actionTextColor: dark ? ink : const Color(0xFFD9C9F7),
        behavior: SnackBarBehavior.floating,
        shape: const StadiumBorder(),
      ),
      dialogTheme: DialogThemeData(backgroundColor: card, surfaceTintColor: Colors.transparent, shape: bend(28), elevation: 18, shadowColor: Colors.black.withValues(alpha: .4), insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24), actionsPadding: const EdgeInsets.fromLTRB(18, 6, 18, 18), titleTextStyle: TextStyle(fontFamily: round, fontSize: 20, fontWeight: FontWeight.w800, color: ink)),
      popupMenuTheme: PopupMenuThemeData(color: card, surfaceTintColor: Colors.transparent, elevation: 14, shadowColor: Colors.black.withValues(alpha: .35), shape: bend(20), menuPadding: const EdgeInsets.symmetric(vertical: 6), position: PopupMenuPosition.under, textStyle: TextStyle(fontFamily: round, fontSize: 16, fontWeight: FontWeight.w600, color: ink), labelTextStyle: WidgetStatePropertyAll(TextStyle(fontFamily: round, fontSize: 16, fontWeight: FontWeight.w600, color: ink))),
      menuTheme: MenuThemeData(style: MenuStyle(backgroundColor: WidgetStatePropertyAll(card), surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent), elevation: const WidgetStatePropertyAll(14), shadowColor: WidgetStatePropertyAll(Colors.black.withValues(alpha: .35)), shape: WidgetStatePropertyAll(bend(20)), padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)))),
      menuButtonTheme: MenuButtonThemeData(style: MenuItemButton.styleFrom(foregroundColor: ink, iconColor: accent, minimumSize: const Size(180, 46), padding: const EdgeInsets.symmetric(horizontal: 18), textStyle: const TextStyle(fontFamily: round, fontSize: 16, fontWeight: FontWeight.w600))),
      bottomSheetTheme: BottomSheetThemeData(dragHandleColor: quiet.withValues(alpha: .35), dragHandleSize: const Size(38, 5)),
      tooltipTheme: TooltipThemeData(decoration: BoxDecoration(color: dark ? much : ink, borderRadius: BorderRadius.circular(10)), textStyle: const TextStyle(fontFamily: round, fontSize: 13, color: Colors.white), waitDuration: const Duration(milliseconds: 500)),
      scrollbarTheme: ScrollbarThemeData(thumbColor: WidgetStatePropertyAll(quiet.withValues(alpha: .35)), radius: const Radius.circular(8)),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: _QuickPages(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: _SoftPages(),
      }),
    );
  }
}

/// Android's own page change, quick enough that a tap feels answered.
class _QuickPages extends PredictiveBackPageTransitionsBuilder {
  const _QuickPages();
  @override
  Duration get transitionDuration => const Duration(milliseconds: 280);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 220);
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      still(context) ? Under(route: route, child: child) : super.buildTransitions(route, context, animation, secondaryAnimation, Under(route: route, child: child));
}

/// On Windows a page fades in and settles, without crossing the screen.
class _SoftPages extends PageTransitionsBuilder {
  const _SoftPages();
  @override
  Duration get transitionDuration => const Duration(milliseconds: 220);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 160);
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => still(context)
      ? Under(route: route, child: child)
      : FadeTransition(
          opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
          child: SlideTransition(position: animation.drive(Tween(begin: const Offset(0, .018), end: Offset.zero).chain(CurveTween(curve: Curves.easeOutCubic))), child: Under(route: route, child: child)),
        );
}
