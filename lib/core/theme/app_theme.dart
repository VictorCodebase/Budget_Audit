import 'package:flutter/material.dart';

class AppTheme {
  static const double radiusXs = 4.0;
  static const double radiusSm = 8.0;
  static const double radiusMd = 12.0;
  static const double radiusLg = 16.0;
  static const double radiusXl = 20.0;
  static const double radius2xl = 24.0;
  static const double radiusFull = 9999.0;

  static const double spacing2xs = 4.0;
  static const double spacingXs = 8.0;
  static const double spacingSm = 12.0;
  static const double spacingMd = 16.0;
  static const double spacingLg = 24.0;
  static const double spacingXl = 32.0;
  static const double spacing2xl = 48.0;
  static const double spacing3xl = 64.0;

  static const TextStyle h1 = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
  );
  static const TextStyle h2 = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
  );
  static const TextStyle h3 = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
  );
  static const TextStyle h4 = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
  );
  static const TextStyle bodyLarge = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );
  static const TextStyle bodyMedium = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );
  static const TextStyle bodySmall = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );
  static const TextStyle button = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.5,
  );
  static const TextStyle caption = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w400,
    height: 1.27,
  );
  static const TextStyle label = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
  );

  static ThemeData get lightTheme => _buildTheme(Brightness.light);
  static ThemeData get darkTheme => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF5F5F5);
    final text = isDark ? const Color(0xFFE5E5E5) : const Color(0xFF1F1F1F);
    final border = isDark ? const Color(0xFF374151) : const Color(0xFFE5E5E5);
    const primary = Color(0xFFFF6B9D);
    final colors = isDark
        ? const ColorTheme(
            primary: Color(0xFFFF6B9D),
            secondary: Color(0xFF7DD3FC),
            tertiary: Color(0xFFA78BFA),
            success: Color(0xFF34D399),
            warning: Color(0xFFFBBF24),
            info: Color(0xFF60A5FA),
            error: Color(0xFFF87171),
            background: Color(0xFF121212),
            surface: Color(0xFF1E1E1E),
            surfaceVariant: Color(0xFF2D2D2D),
            surfaceHigh: Color(0xFF374151),
            textPrimary: Color(0xFFE5E5E5),
            textSecondary: Color(0xFF9CA3AF),
            textTertiary: Color(0xFF6B7280),
            border: Color(0xFF374151),
            borderAccent: Color(0xFF4B5563),
            gradientColors: [
              Color(0xFF1A0B2E),
              Color(0xFF2D1B4E),
              Color(0xFF1E3A5F),
            ],
          )
        : const ColorTheme(
            primary: Color(0xFFFF6B9D),
            secondary: Color(0xFF7DD3FC),
            tertiary: Color(0xFFA78BFA),
            success: Color(0xFF10B981),
            warning: Color(0xFFF59E0B),
            info: Color(0xFF3B82F6),
            error: Color(0xFFEF4444),
            background: Colors.white,
            surface: Color(0xFFF5F5F5),
            surfaceVariant: Color(0xFFE5E7EB),
            surfaceHigh: Color(0xFFD1D5DB),
            textPrimary: Color(0xFF1F1F1F),
            textSecondary: Color(0xFF6B7280),
            textTertiary: Color(0xFF9CA3AF),
            border: Color(0xFFE5E5E5),
            borderAccent: Color(0xFFC7C7C7),
            gradientColors: [
              Color(0xFFFFF1F7),
              Color(0xFFFCE7F3),
              Color(0xFFE0F2FE),
            ],
          );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      extensions: <ThemeExtension<dynamic>>[colors],
      scaffoldBackgroundColor: isDark ? Colors.transparent : Colors.transparent,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        elevation: 0,
        iconTheme: IconThemeData(color: text),
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: text,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusXl),
          side: BorderSide(color: border, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: spacingLg,
            vertical: spacingSm,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
        ),
      ),
    );
  }
}

/// Which look the user picked. Stored in settings (e.g. via meta table / prefs).
enum AppThemeVariant { light, dark, charcoal }

extension AppThemeVariantX on AppThemeVariant {
  /// Charcoal is a dark-brightness theme, so it rides on ThemeMode.dark.
  ThemeMode get themeMode =>
      this == AppThemeVariant.light ? ThemeMode.light : ThemeMode.dark;

  /// The ThemeData to hand to MaterialApp.darkTheme for this variant.
  ThemeData get darkSlot => this == AppThemeVariant.charcoal
      ? CharcoalTheme.data
      : AppTheme.darkTheme;
}

/// Every value below was sampled from the greyed-out Budget Audit screenshot
/// (exact pixel values), except the ones marked DERIVED.
abstract class CharcoalPalette {
  // Surfaces
  static const Color page = Color(0xFF1D1C1E); // window / page background
  static const Color panel = Color(0xFF272528); // sidebar, cards, banners
  static const Color selected = Color(0xFF373437); // selected nav pill
  static const Color raised = Color(0xFF3F3D41); // progress track, chips

  // Lines
  static const Color divider = Color(0xFF3B393C); // sidebar / page divider
  static const Color outline = Color(0xFF454346); // card outline
  static const Color outlineStrong = Color(0xFF4E4C4F); // chip edge / hover

  // Brand
  static const Color primary = Color(
    0xFFD4C2C7,
  ); // buttons, progress fill, logo
  static const Color onPrimary = Color(0xFF272528);

  // Text
  static const Color textPrimary = Color(0xFFFFFFFF); // headings, amounts
  static const Color textSecondary = Color(0xFFD3D1D4); // body, nav, labels
  static const Color textTertiary = Color(0xFF858386); // copyright, hints

  // DERIVED: same saturation/lightness as the sampled primary, other hues
  static const Color secondary = Color(0xFFC2CED4);
  static const Color tertiary = Color(0xFFC6C2D4);

  // DERIVED: muted so they sit inside the charcoal palette but stay
  // distinguishable (the screenshot had no visible semantic colors).
  static const Color success = Color(0xFF8ECCB8);
  static const Color warning = Color(0xFFCCB68E);
  static const Color info = Color(0xFF8EA6CC);
  static const Color error = Color(0xFFCC8E8E);
}

class CharcoalTheme {
  static const ColorTheme colors = ColorTheme(
    primary: CharcoalPalette.primary,
    secondary: CharcoalPalette.secondary,
    tertiary: CharcoalPalette.tertiary,
    success: CharcoalPalette.success,
    warning: CharcoalPalette.warning,
    info: CharcoalPalette.info,
    error: CharcoalPalette.error,
    background: CharcoalPalette.page,
    surface: CharcoalPalette.panel,
    surfaceVariant: CharcoalPalette.selected,
    surfaceHigh: CharcoalPalette.raised,
    textPrimary: CharcoalPalette.textPrimary,
    textSecondary: CharcoalPalette.textSecondary,
    textTertiary: CharcoalPalette.textTertiary,
    border: CharcoalPalette.divider,
    borderAccent: CharcoalPalette.outline,
    // Flat on purpose: the screenshot has no gradient. Three identical stops
    // keep anything that renders gradientColors working.
    gradientColors: [
      CharcoalPalette.page,
      CharcoalPalette.page,
      CharcoalPalette.page,
    ],
  );

  static ThemeData get data {
    const scheme = ColorScheme.dark(
      primary: CharcoalPalette.primary,
      onPrimary: CharcoalPalette.onPrimary,
      secondary: CharcoalPalette.secondary,
      tertiary: CharcoalPalette.tertiary,
      error: CharcoalPalette.error,
      surface: CharcoalPalette.panel,
      onSurface: CharcoalPalette.textSecondary,
      surfaceContainerLowest: CharcoalPalette.page,
      surfaceContainerLow: CharcoalPalette.panel,
      surfaceContainer: CharcoalPalette.panel,
      surfaceContainerHigh: CharcoalPalette.selected,
      surfaceContainerHighest: CharcoalPalette.raised,
      outline: CharcoalPalette.outlineStrong,
      outlineVariant: CharcoalPalette.outline,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      extensions: const <ThemeExtension<dynamic>>[colors],
      // Page colour is painted by the app shell (flat, no gradient needed),
      // so unlike light/dark we can use a real scaffold colour.
      scaffoldBackgroundColor: CharcoalPalette.page,
      canvasColor: CharcoalPalette.page,
      dividerColor: CharcoalPalette.divider,
      dividerTheme: const DividerThemeData(
        color: CharcoalPalette.divider,
        thickness: 1,
        space: 1,
      ),
      textTheme: Typography.whiteMountainView.apply(
        bodyColor: CharcoalPalette.textSecondary,
        displayColor: CharcoalPalette.textPrimary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: CharcoalPalette.panel,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: CharcoalPalette.textSecondary),
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: CharcoalPalette.textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: CharcoalPalette.panel,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusXl),
          side: const BorderSide(color: CharcoalPalette.outline, width: 1),
        ),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: CharcoalPalette.panel,
        indicatorColor: CharcoalPalette.selected,
        selectedIconTheme: IconThemeData(color: CharcoalPalette.textPrimary),
        unselectedIconTheme: IconThemeData(
          color: CharcoalPalette.textSecondary,
        ),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: CharcoalPalette.panel,
      ),
      listTileTheme: ListTileThemeData(
        selectedTileColor: CharcoalPalette.selected,
        selectedColor: CharcoalPalette.textPrimary,
        iconColor: CharcoalPalette.textSecondary,
        textColor: CharcoalPalette.textSecondary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: CharcoalPalette.raised,
        side: BorderSide(color: CharcoalPalette.outlineStrong),
        labelStyle: TextStyle(color: CharcoalPalette.textSecondary),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: CharcoalPalette.primary,
        linearTrackColor: CharcoalPalette.raised,
        circularTrackColor: CharcoalPalette.raised,
      ),
      // Dark text on the mauve button, as in the screenshot.
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: CharcoalPalette.primary,
          foregroundColor: CharcoalPalette.onPrimary,
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.spacingLg,
            vertical: AppTheme.spacingSm,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: CharcoalPalette.primary,
          foregroundColor: CharcoalPalette.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: CharcoalPalette.textSecondary,
          backgroundColor: CharcoalPalette.raised.withValues(alpha: 0.0),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: CharcoalPalette.page,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          borderSide: const BorderSide(color: CharcoalPalette.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          borderSide: const BorderSide(
            color: CharcoalPalette.primary,
            width: 2,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          borderSide: const BorderSide(color: CharcoalPalette.error),
        ),
        hintStyle: const TextStyle(color: CharcoalPalette.textTertiary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spacingMd,
          vertical: AppTheme.spacingSm,
        ),
      ),
    );
  }
}

class ColorTheme extends ThemeExtension<ColorTheme> {
  final Color primary;
  final Color secondary;
  final Color tertiary;
  final Color success;
  final Color warning;
  final Color info;
  final Color error;
  final Color background;
  final Color surface;
  final Color surfaceVariant;
  final Color surfaceHigh;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color border;
  final Color borderAccent;
  final List<Color> gradientColors;

  const ColorTheme({
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.success,
    required this.warning,
    required this.info,
    required this.error,
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.surfaceHigh,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.border,
    required this.borderAccent,
    required this.gradientColors,
  });

  @override
  ColorTheme copyWith({
    Color? primary,
    Color? secondary,
    Color? tertiary,
    Color? success,
    Color? warning,
    Color? info,
    Color? error,
    Color? background,
    Color? surface,
    Color? surfaceVariant,
    Color? surfaceHigh,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? border,
    Color? borderAccent,
    List<Color>? gradientColors,
  }) {
    return ColorTheme(
      primary: primary ?? this.primary,
      secondary: secondary ?? this.secondary,
      tertiary: tertiary ?? this.tertiary,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      info: info ?? this.info,
      error: error ?? this.error,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      surfaceHigh: surfaceHigh ?? this.surfaceHigh,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      border: border ?? this.border,
      borderAccent: borderAccent ?? this.borderAccent,
      gradientColors: gradientColors ?? this.gradientColors,
    );
  }

  @override
  ColorTheme lerp(ThemeExtension<ColorTheme>? other, double t) {
    if (other is! ColorTheme) return this;
    return ColorTheme(
      primary: Color.lerp(primary, other.primary, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      tertiary: Color.lerp(tertiary, other.tertiary, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      info: Color.lerp(info, other.info, t)!,
      error: Color.lerp(error, other.error, t)!,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      surfaceHigh: Color.lerp(surfaceHigh, other.surfaceHigh, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderAccent: Color.lerp(borderAccent, other.borderAccent, t)!,
      gradientColors: List.generate(
        gradientColors.length,
        (index) =>
            Color.lerp(gradientColors[index], other.gradientColors[index], t)!,
      ),
    );
  }
}

extension ThemeExtras on BuildContext {
  ColorTheme get colors => Theme.of(this).extension<ColorTheme>()!;
}
