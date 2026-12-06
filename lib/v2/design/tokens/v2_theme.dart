import 'package:flutter/material.dart';

class V2Palette extends ThemeExtension<V2Palette> {
  const V2Palette({
    required this.brand,
    required this.brandSoft,
    required this.sky,
    required this.skyInk,
    required this.background,
    required this.surface,
    required this.surfaceLow,
    required this.surfaceHigh,
    required this.text,
    required this.textMuted,
    required this.outline,
    required this.onTrack,
    required this.close,
    required this.over,
    required this.neutralBar,
    required this.focus,
  });

  final Color brand;
  final Color brandSoft;
  final Color sky;
  final Color skyInk;
  final Color background;
  final Color surface;
  final Color surfaceLow;
  final Color surfaceHigh;
  final Color text;
  final Color textMuted;
  final Color outline;
  final Color onTrack;
  final Color close;
  final Color over;
  final Color neutralBar;
  final Color focus;

  static const light = V2Palette(
    brand: Color(0xFFD1336F),
    brandSoft: Color(0xFFFF8FB1),
    sky: Color(0xFF7DD3FC),
    skyInk: Color(0xFF0369A1),
    background: Color(0xFFFFF8F1),
    surface: Color(0xFFFFFFFF),
    surfaceLow: Color(0xFFFBEFF3),
    surfaceHigh: Color(0xFFEDE3E6),
    text: Color(0xFF2A2130),
    textMuted: Color(0xFF6B6074),
    outline: Color(0xFF6B6074),
    onTrack: Color(0xFF0F9D75),
    close: Color(0xFFD99A00),
    over: Color(0xFFC2410C),
    neutralBar: Color(0xFF6B6074),
    focus: Color(0xFF0369A1),
  );

  static const dark = V2Palette(
    brand: Color(0xFFFF7AA8),
    brandSoft: Color(0xFFFF8FB1),
    sky: Color(0xFF8AD8FF),
    skyInk: Color(0xFF8AD8FF),
    background: Color(0xFF1A1222),
    surface: Color(0xFF241A2E),
    surfaceLow: Color(0xFF2E2239),
    surfaceHigh: Color(0xFF3B2D48),
    text: Color(0xFFF6EEF9),
    textMuted: Color(0xFFB7A9C2),
    outline: Color(0xFFB7A9C2),
    onTrack: Color(0xFF4ADE9B),
    close: Color(0xFFFBBF24),
    over: Color(0xFFFB923C),
    neutralBar: Color(0xFFB7A9C2),
    focus: Color(0xFF8AD8FF),
  );

  static const charcoal = V2Palette(
    brand: Color(0xFFD4C2C7),
    brandSoft: Color(0xFFC2CED4),
    sky: Color(0xFF8EA6CC),
    skyInk: Color(0xFFB8C9E5),
    background: Color(0xFF1D1C1E),
    surface: Color(0xFF272528),
    surfaceLow: Color(0xFF373437),
    surfaceHigh: Color(0xFF3F3D41),
    text: Color(0xFFFFFFFF),
    textMuted: Color(0xFFD3D1D4),
    outline: Color(0xFF4E4C4F),
    onTrack: Color(0xFF8ECCB8),
    close: Color(0xFFCCB68E),
    over: Color(0xFFCC8E8E),
    neutralBar: Color(0xFF858386),
    focus: Color(0xFFD4C2C7),
  );

  static const categorySwatches = <Color>[
    Color(0xFFFF8FB1),
    Color(0xFF7DD3FC),
    Color(0xFFA78BFA),
    Color(0xFFFDBA74),
    Color(0xFF6EE7B7),
    Color(0xFFFDE68A),
    Color(0xFF93C5FD),
    Color(0xFFF9A8D4),
    Color(0xFFC4B5FD),
    Color(0xFF99F6E4),
  ];

  static V2Palette of(BuildContext context) =>
      Theme.of(context).extension<V2Palette>()!;

  @override
  V2Palette copyWith({
    Color? brand,
    Color? brandSoft,
    Color? sky,
    Color? skyInk,
    Color? background,
    Color? surface,
    Color? surfaceLow,
    Color? surfaceHigh,
    Color? text,
    Color? textMuted,
    Color? outline,
    Color? onTrack,
    Color? close,
    Color? over,
    Color? neutralBar,
    Color? focus,
  }) {
    return V2Palette(
      brand: brand ?? this.brand,
      brandSoft: brandSoft ?? this.brandSoft,
      sky: sky ?? this.sky,
      skyInk: skyInk ?? this.skyInk,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceLow: surfaceLow ?? this.surfaceLow,
      surfaceHigh: surfaceHigh ?? this.surfaceHigh,
      text: text ?? this.text,
      textMuted: textMuted ?? this.textMuted,
      outline: outline ?? this.outline,
      onTrack: onTrack ?? this.onTrack,
      close: close ?? this.close,
      over: over ?? this.over,
      neutralBar: neutralBar ?? this.neutralBar,
      focus: focus ?? this.focus,
    );
  }

  @override
  V2Palette lerp(ThemeExtension<V2Palette>? other, double t) {
    if (other is! V2Palette) return this;
    return V2Palette(
      brand: Color.lerp(brand, other.brand, t)!,
      brandSoft: Color.lerp(brandSoft, other.brandSoft, t)!,
      sky: Color.lerp(sky, other.sky, t)!,
      skyInk: Color.lerp(skyInk, other.skyInk, t)!,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceLow: Color.lerp(surfaceLow, other.surfaceLow, t)!,
      surfaceHigh: Color.lerp(surfaceHigh, other.surfaceHigh, t)!,
      text: Color.lerp(text, other.text, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      onTrack: Color.lerp(onTrack, other.onTrack, t)!,
      close: Color.lerp(close, other.close, t)!,
      over: Color.lerp(over, other.over, t)!,
      neutralBar: Color.lerp(neutralBar, other.neutralBar, t)!,
      focus: Color.lerp(focus, other.focus, t)!,
    );
  }
}

class V2Theme {
  const V2Theme._();

  static ThemeData light() => _build(Brightness.light, V2Palette.light);

  static ThemeData dark() => _build(Brightness.dark, V2Palette.dark);

  static ThemeData charcoal() => _build(Brightness.dark, V2Palette.charcoal);

  static ThemeData _build(Brightness brightness, V2Palette palette) {
    final scheme = ColorScheme.fromSeed(
      seedColor: palette.brand,
      brightness: brightness,
      surface: palette.surface,
      error: palette.over,
    );
    final baseTextTheme =
        (brightness == Brightness.dark
                ? Typography.material2021().white
                : Typography.material2021().black)
            .apply(
              bodyColor: palette.text,
              displayColor: palette.text,
              fontFamily: 'Inter',
            );
    final textTheme = baseTextTheme.copyWith(
      displayLarge: baseTextTheme.displayLarge?.copyWith(
        fontFamily: 'Inter',
        fontWeight: FontWeight.w800,
      ),
      displayMedium: baseTextTheme.displayMedium?.copyWith(
        fontFamily: 'Inter',
        fontWeight: FontWeight.w800,
      ),
      displaySmall: baseTextTheme.displaySmall?.copyWith(
        fontFamily: 'Inter',
        fontWeight: FontWeight.w800,
      ),
      headlineLarge: baseTextTheme.headlineLarge?.copyWith(
        fontFamily: 'Inter',
        fontWeight: FontWeight.w800,
      ),
      headlineMedium: baseTextTheme.headlineMedium?.copyWith(
        fontFamily: 'Inter',
        fontWeight: FontWeight.w800,
      ),
      headlineSmall: baseTextTheme.headlineSmall?.copyWith(
        fontFamily: 'Inter',
        fontWeight: FontWeight.w800,
      ),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme.copyWith(
        primary: palette.brand,
        secondary: palette.sky,
        surface: palette.surface,
        onSurface: palette.text,
        error: palette.over,
        onError: palette.surface,
      ),
      scaffoldBackgroundColor: palette.background,
      extensions: [palette],
      textTheme: textTheme,
      cardTheme: CardThemeData(
        color: palette.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: palette.outline.withValues(alpha: 0.18)),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: palette.surface,
        indicatorColor: palette.brand,
        selectedIconTheme: IconThemeData(color: palette.surface),
        unselectedIconTheme: IconThemeData(color: palette.textMuted),
        selectedLabelTextStyle: TextStyle(
          color: palette.surface,
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: palette.textMuted,
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        backgroundColor: palette.surface,
        indicatorColor: palette.surfaceLow,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 20,
            color: states.contains(WidgetState.selected)
                ? palette.brand
                : palette.textMuted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.selected)
                ? palette.brand
                : palette.textMuted,
            fontFamily: 'Inter',
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surfaceLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.surfaceHigh),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.surfaceHigh),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.brand, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.brand,
          foregroundColor: palette.surface,
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: palette.brand,
          foregroundColor: palette.surface,
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}
