import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app.dart';
import '../core/model.dart' hide Step;

/// The colour of what can be touched. Cards have colours of their own and are left out of this.
const accents = [
  ('Cobalt', Color(0xff2f55e8)),
  ('Vermilion', Color(0xffd93a22)),
  ('Forest', Color(0xff0f7a58)),
  ('Aubergine', Color(0xff8241a8)),
  ('Teal', Color(0xff0b7d8e)),
  ('Rose', Color(0xffcf2f66)),
];

class Tones extends ThemeExtension<Tones> {
  const Tones({
    required this.page,
    required this.sheet,
    required this.raised,
    required this.text,
    required this.soft,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.good,
    required this.bad,
  });
  final Color page, sheet, raised, text, soft, line, accent, onAccent, good, bad;

  static Tones of(BuildContext c) => Theme.of(c).extension<Tones>()!;

  @override
  Tones copyWith() => this;

  @override
  Tones lerp(Tones? o, double t) {
    if (o == null) return this;
    Color m(Color a, Color b) => Color.lerp(a, b, t)!;
    return Tones(
      page: m(page, o.page),
      sheet: m(sheet, o.sheet),
      raised: m(raised, o.raised),
      text: m(text, o.text),
      soft: m(soft, o.soft),
      line: m(line, o.line),
      accent: m(accent, o.accent),
      onAccent: m(onAccent, o.onAccent),
      good: m(good, o.good),
      bad: m(bad, o.bad),
    );
  }
}

ThemeData themeFor(Settings s, Brightness system) {
  final dark = s.look == 'dark' || s.look == 'black' || s.look == 'system' && system == Brightness.dark;
  final black = s.look == 'black';
  final base = accents[s.accent % accents.length].$2;
  final ink = dark
      ? Tones(
          page: black ? Colors.black : const Color(0xff111316),
          sheet: black ? const Color(0xff0d0e10) : const Color(0xff1a1d21),
          raised: black ? const Color(0xff1a1c1f) : const Color(0xff262a30), //
          text: const Color(0xfff1f3f5),
          soft: const Color(0xff9aa3ad),
          line: const Color(0x1fffffff),
          accent: Color.lerp(base, Colors.white, .42)!,
          onAccent: const Color(0xff0e1013),
          good: const Color(0xff6fd6a4),
          bad: const Color(0xffff8f7d),
        )
      : Tones(
          page: const Color(0xffe9ecef),
          sheet: Colors.white,
          raised: const Color(0xfff1f3f5),
          text: const Color(0xff14171b),
          soft: const Color(0xff5b646e), //
          line: const Color(0x17000000),
          accent: base,
          onAccent: Colors.white,
          good: const Color(0xff0b7a4f),
          bad: const Color(0xffc4301a),
        );
  final scheme = ColorScheme.fromSeed(seedColor: base, brightness: dark ? Brightness.dark : Brightness.light).copyWith(
    surface: ink.sheet,
    onSurface: ink.text,
    onSurfaceVariant: ink.soft,
    primary: ink.accent,
    onPrimary: ink.onAccent,
    error: ink.bad,
    outline: ink.line,
  );
  TextStyle display(double size, [double weight = 700]) => TextStyle(
    fontFamily: 'Bricolage',
    fontSize: size,
    height: 1.08,
    letterSpacing: -size * .022,
    color: ink.text,
    fontVariations: [FontVariation.weight(weight)],
    fontWeight: FontWeight.w700,
  );
  TextStyle body(double size, [FontWeight weight = FontWeight.w400]) => TextStyle(
    fontFamily: 'Hanken',
    fontSize: size,
    height: 1.4,
    letterSpacing: 0,
    color: ink.text,
    fontWeight: weight,
    fontVariations: [FontVariation.weight(weight.value.toDouble())],
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: ink.page,
    extensions: [ink],
    fontFamily: 'Hanken',
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent, //
    textTheme: TextTheme(
      displayLarge: display(40),
      headlineMedium: display(28),
      headlineSmall: display(22),
      titleLarge: display(19, 650),
      titleMedium: body(16, FontWeight.w600),
      titleSmall: body(14, FontWeight.w600),
      bodyLarge: body(16),
      bodyMedium: body(15),
      bodySmall: body(13).copyWith(color: ink.soft),
      labelLarge: body(15, FontWeight.w600),
      labelMedium: body(13, FontWeight.w500),
      labelSmall: body(12, FontWeight.w500),
    ),
    textSelectionTheme: TextSelectionThemeData(cursorColor: ink.accent, selectionColor: ink.accent.withValues(alpha: .25), selectionHandleColor: ink.accent),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ink.raised,
      labelStyle: body(15).copyWith(color: ink.soft),
      hintStyle: body(15).copyWith(color: ink.soft.withValues(alpha: .7)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15), //
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: ink.accent, width: 2),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: ink.sheet,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: PredictiveBackPageTransitionsBuilder()}),
  );
}

SystemUiOverlayStyle barsFor(ThemeData t) {
  final dark = t.colorScheme.brightness == Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false, //
    statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
  );
}

class App extends InheritedNotifier<AppModel> {
  const App({super.key, required AppModel model, required super.child}) : super(notifier: model);
  static AppModel of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<App>()!.notifier!;
  static AppModel read(BuildContext c) => c.getInheritedWidgetOfExactType<App>()!.notifier!;
}

/// Whether things move. The switch in the app and the one in Android both count.
bool still(BuildContext c) => !App.of(c).settings.motion || MediaQuery.disableAnimationsOf(c);

/// A spring that has come to rest within its time: quick to answer, with a little life at the end.
class Spring extends Curve {
  const Spring([this.bounce = .82]);
  final double bounce;

  @override
  double transformInternal(double t) {
    final s = SpringSimulation(SpringDescription.withDampingRatio(mass: 1, stiffness: 120, ratio: bounce), 0, 1, 0);
    return s.x(t * .95) + (1 - s.x(.95)) * math.pow(t, 3);
  }
}

const spring = Spring();
const lively = Spring(.6);

enum Feel { light, medium, done, wrong }

void feel(BuildContext c, Feel f) {
  if (!App.read(c).settings.haptics) return;
  switch (f) {
    case Feel.light:
      HapticFeedback.selectionClick();
    case Feel.medium:
      HapticFeedback.mediumImpact();
    case Feel.done:
      HapticFeedback.mediumImpact();
      Future.delayed(const Duration(milliseconds: 110), HapticFeedback.lightImpact);
    case Feel.wrong:
      HapticFeedback.heavyImpact();
      Future.delayed(const Duration(milliseconds: 90), HapticFeedback.heavyImpact);
  }
}
