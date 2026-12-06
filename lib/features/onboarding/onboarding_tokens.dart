import 'package:flutter/material.dart';

/// Warm Paper Stationery tokens (DESIGN.md) for light and dark.
///
/// Feature-local on purpose: the v2 shell theme (T4.1) does not exist yet and
/// this task may only touch lib/v2/features/onboarding. When the shell theme
/// lands, point [ObContext.ob] at it and delete the duplicates.
///
/// The dark values are derived from the light palette. dark-mode-reference.html
/// was not in the design bundle; replace [ObPalette.dark] when it is supplied.
@immutable
class ObPalette {
  const ObPalette({
    required this.canvas,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.ink,
    required this.inkMuted,
    required this.brand,
    required this.brandHover,
    required this.brandText,
    required this.onBrand,
    required this.good,
    required this.watch,
    required this.over,
    required this.error,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color ink;
  final Color inkMuted;
  final Color brand;
  final Color brandHover;
  final Color brandText;
  final Color onBrand;
  final Color good;
  final Color watch;
  final Color over;
  final Color error;

  static const light = ObPalette(
    canvas: Color(0xFFFFF7FD),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFFBEFF3),
    border: Color(0xFFEDE3E6),
    ink: Color(0xFF2A2130),
    inkMuted: Color(0xFF6B6074),
    brand: Color(0xFFD1336F),
    brandHover: Color(0xFFB82B61),
    brandText: Color(0xFFAF1357),
    onBrand: Color(0xFFFFFFFF),
    good: Color(0xFF0F9D75),
    watch: Color(0xFFD99A00),
    over: Color(0xFFC2410C),
    error: Color(0xFFBA1A1A),
  );

  static const dark = ObPalette(
    canvas: Color(0xFF17111C),
    surface: Color(0xFF221A28),
    surfaceAlt: Color(0xFF2C2234),
    border: Color(0xFF3D3246),
    ink: Color(0xFFF4EAF6),
    inkMuted: Color(0xFFB9ABC1),
    brand: Color(0xFFD1336F),
    brandHover: Color(0xFFE0518A),
    brandText: Color(0xFFFFB1C4),
    onBrand: Color(0xFFFFFFFF),
    good: Color(0xFF34D3A0),
    watch: Color(0xFFF2B632),
    over: Color(0xFFF08A5D),
    error: Color(0xFFFFB4AB),
  );
}

extension ObContext on BuildContext {
  ObPalette get ob => Theme.of(this).brightness == Brightness.dark
      ? ObPalette.dark
      : ObPalette.light;
}

class ObSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

class ObRadius {
  static const double md = 8; // inputs, chips, buttons
  static const double lg = 12; // cards, banners
  static const double xl = 20; // sheets, hero cards
}

/// Content column width on tablets and desktops.
const double obMaxWidth = 560;

class ObType {
  static const String _heading = 'Nunito Sans';
  static const String _body = 'Inter';
  static const List<FontFeature> _tabular = [FontFeature.tabularFigures()];

  static bool _compact(BuildContext c) => MediaQuery.sizeOf(c).width < 640;

  static TextStyle display(BuildContext c) => TextStyle(
    fontFamily: _heading,
    fontSize: _compact(c) ? 26 : 32,
    height: _compact(c) ? 34 / 26 : 40 / 32,
    fontWeight: FontWeight.w800,
    letterSpacing: _compact(c) ? -0.26 : -0.64,
    color: c.ob.ink,
  );

  static TextStyle headline(BuildContext c) => TextStyle(
    fontFamily: _heading,
    fontSize: 20,
    height: 28 / 20,
    fontWeight: FontWeight.w700,
    color: c.ob.ink,
  );

  static TextStyle bodyLg(BuildContext c) => TextStyle(
    fontFamily: _body,
    fontSize: 16,
    height: 24 / 16,
    color: c.ob.inkMuted,
  );

  static TextStyle bodyMd(BuildContext c) => TextStyle(
    fontFamily: _body,
    fontSize: 14,
    height: 20 / 14,
    color: c.ob.inkMuted,
  );

  static TextStyle label(BuildContext c) => TextStyle(
    fontFamily: _body,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w600,
    color: c.ob.ink,
  );

  /// Small uppercase captions. Callers pass the text already uppercased.
  static TextStyle caption(BuildContext c) => TextStyle(
    fontFamily: _body,
    fontSize: 11,
    height: 14 / 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.44,
    color: c.ob.inkMuted,
  );

  /// Every money figure uses tabular numerals.
  static TextStyle figure(BuildContext c, {double size = 20}) => TextStyle(
    fontFamily: _body,
    fontSize: size,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.01 * size,
    fontFeatures: _tabular,
    color: c.ob.ink,
  );
}

Duration obDuration(BuildContext c, int ms) => MediaQuery.disableAnimationsOf(c)
    ? Duration.zero
    : Duration(milliseconds: ms);
