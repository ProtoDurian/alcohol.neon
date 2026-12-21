import 'package:flutter/material.dart';

import 'colour_setting.dart';

/// Semantic accent colours extracted from alcohol.argon's components (Tailwind
/// classes, not the neutral theme tokens). argon has no single "brand" colour —
/// it's a neutral base plus this semantic map + playful card gradients.
class AppColors {
  static const money = Color(0xFF059669); // emerald-600 (donate / complete)
  static const moneyDark = Color(0xFF34D399); // emerald-400
  static const freeze = Color(0xFF2563EB); // blue-600
  static const freezeDark = Color(0xFF60A5FA); // blue-400
  static const streak = Color(0xFFF59E0B); // amber-500 (🔥 current streak)

  /// The habit streak flame: Paper's own flame on Sky, else [streak].
  static Color streakOf(BuildContext context) =>
      Theme.of(context).extension<Paper>()?.flame ?? streak;
  static const best = Color(0xFFEAB308); // yellow-500 (👑 best streak)
  static const vacation = Color(0xFFCA8A04); // yellow-600
  static const fail = Color(0xFFDC2626); // red-600 (missed days)

  /// Per-card gradient top-borders (rotating), straight from argon's HabitCard.
  static const cardGradients = <List<Color>>[
    [
      Color(0xFF3B82F6),
      Color(0xFF818CF8),
      Color(0xFFA855F7),
    ], // blue→indigo→purple
    [
      Color(0xFF34D399),
      Color(0xFF2DD4BF),
      Color(0xFF22D3EE),
    ], // emerald→teal→cyan
    [
      Color(0xFFFB923C),
      Color(0xFFE879F9),
      Color(0xFF8B5CF6),
    ], // orange→fuchsia→violet
    [
      Color(0xFFEC4899),
      Color(0xFFFB7185),
      Color(0xFFFB923C),
    ], // pink→rose→orange
  ];

  /// Stable gradient pick for a card, keyed by its id.
  static List<Color> gradientFor(String? key) =>
      cardGradients[(key?.hashCode ?? 0).abs() % cardGradients.length];
}

/// App theme — faithfully mirrors alcohol.argon's palette (the shadcn *neutral*
/// theme: near-black primary on greyscale surfaces, with green only as a sparing
/// accent), translated to a lighter, iOS-native Flutter feel: the system font
/// (San Francisco on iOS), grouped white cards on a soft scaffold, soft corners.
/// `themeMode: system` follows the device. Values converted from argon's
/// globals.css `oklch(...)` tokens.
class AppTheme {
  // Logo teal (sign-in / launcher), distinct from UI colours.
  static const brandTeal = Color(0xFF1B5453);

  static const _cardRadius = 14.0;
  static const _ctrlRadius = 12.0;

  static ThemeData get light => lightFor(AppColour.mint);
  static ThemeData get dark => darkFor(AppColour.mint);

  /// The light theme with [colour] as its accent (`tertiary`), which
  /// [GlassTokens] and the New habit flow read.
  static ThemeData lightFor(AppColour colour) {
    final scheme = ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF171717), // argon --primary oklch(0.205)
      onPrimary: Color(0xFFFAFAFA), // --primary-foreground oklch(0.985)
      primaryContainer: Color(0xFFF5F5F5),
      onPrimaryContainer: Color(0xFF171717),
      secondary: Color(0xFFF5F5F5), // --secondary oklch(0.97)
      onSecondary: Color(0xFF171717),
      tertiary: colour.light, // the chosen accent
      onTertiary: colour.onAccent(Brightness.light),
      tertiaryContainer: Color(0xFFD1FAE5),
      onTertiaryContainer: Color(0xFF064E3B),
      error: Color(0xFFDC2626), // --destructive
      onError: Colors.white,
      errorContainer: Color(0xFFFEE2E2),
      onErrorContainer: Color(0xFF7F1D1D),
      surface: Color(0xFFFFFFFF), // cards
      onSurface: Color(0xFF0A0A0A), // --foreground oklch(0.145)
      onSurfaceVariant: Color(0xFF737373), // --muted-foreground oklch(0.556)
      surfaceContainerLowest: Color(0xFFFFFFFF),
      surfaceContainerLow: Color(0xFFFAFAFA),
      surfaceContainer: Color(0xFFF5F5F5),
      surfaceContainerHigh: Color(0xFFF0F0F0),
      surfaceContainerHighest: Color(0xFFEAEAEA),
      outline: Color(0xFFD9D9D9),
      outlineVariant: Color(0xFFE5E5E5), // --border oklch(0.922)
      shadow: Color(0x14000000),
    );
    return _base(
      _onPaper(scheme, colour.paper?.light),
      scaffold: colour.paper?.light.background ?? const Color(0xFFF4F4F5),
      paper: colour.paper?.light,
    );
  }

  static ThemeData darkFor(AppColour colour) {
    final scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFFE5E5E5), // argon dark --primary oklch(0.922)
      onPrimary: Color(0xFF171717),
      primaryContainer: Color(0xFF262626),
      onPrimaryContainer: Color(0xFFFAFAFA),
      secondary: Color(0xFF262626), // --secondary oklch(0.269)
      onSecondary: Color(0xFFFAFAFA),
      tertiary: colour.dark,
      onTertiary: colour.onAccent(Brightness.dark),
      tertiaryContainer: Color(0xFF064E3B),
      onTertiaryContainer: Color(0xFFD1FAE5),
      error: Color(0xFFF87171), // dark --destructive oklch(0.704)
      onError: Color(0xFF450A0A),
      errorContainer: Color(0xFF7F1D1D),
      onErrorContainer: Color(0xFFFECACA),
      surface: Color(0xFF171717), // --card oklch(0.205)
      onSurface: Color(0xFFFAFAFA),
      onSurfaceVariant: Color(0xFFA1A1A1), // --muted-foreground oklch(0.708)
      surfaceContainerLowest: Color(0xFF0A0A0A),
      surfaceContainerLow: Color(0xFF141414),
      surfaceContainer: Color(0xFF1C1C1C),
      surfaceContainerHigh: Color(0xFF262626),
      surfaceContainerHighest: Color(0xFF303030),
      outline: Color(0xFF333333),
      outlineVariant: Color(0xFF242424),
      shadow: Color(0x33000000),
    );
    return _base(
      _onPaper(scheme, colour.paper?.dark),
      scaffold: colour.paper?.dark.background ?? const Color(0xFF0A0A0A),
      paper: colour.paper?.dark,
    );
  }

  /// Paper's glass, ink and muted text in place of the plain look's.
  static ColorScheme _onPaper(ColorScheme scheme, Paper? paper) {
    if (paper == null) return scheme;
    return scheme.copyWith(
      surface: paper.glass,
      onSurface: paper.ink,
      onSurfaceVariant: paper.muted,
      surfaceContainerLowest: paper.glass,
    );
  }

  static TextTheme _tightType(TextTheme t) {
    TextStyle? track(TextStyle? s, double spacing) =>
        s?.copyWith(letterSpacing: spacing);
    return t.copyWith(
      displayLarge: track(t.displayLarge, -0.8),
      displayMedium: track(t.displayMedium, -0.6),
      displaySmall: track(t.displaySmall, -0.5),
      headlineLarge: track(t.headlineLarge, -0.5),
      headlineMedium: track(t.headlineMedium, -0.4),
      headlineSmall: track(t.headlineSmall, -0.3),
      titleLarge: track(t.titleLarge, -0.3),
      titleMedium: track(t.titleMedium, -0.2),
      titleSmall: track(t.titleSmall, -0.1),
      bodyLarge: track(t.bodyLarge, -0.2),
      bodyMedium: track(t.bodyMedium, -0.1),
      bodySmall: track(t.bodySmall, 0),
      labelLarge: track(t.labelLarge, -0.1),
      labelMedium: track(t.labelMedium, 0),
      labelSmall: track(t.labelSmall, 0),
    );
  }

  static ThemeData _base(
    ColorScheme scheme, {
    required Color scaffold,
    Paper? paper,
  }) {
    final isLight = scheme.brightness == Brightness.light;
    // Android's dialogs, time picker and menus share the glass sheet's
    // surface and the emerald accent (iOS uses sheets and action sheets).
    final sheet =
        paper?.glass.withValues(alpha: 0.97) ??
        (isLight ? const Color(0xF7F2F2F7) : const Color(0xF51C1C1E));
    final accent = scheme.tertiary;
    final onAccent = scheme.onTertiary;
    final track = isLight ? const Color(0x14000000) : const Color(0x1FFFFFFF);
    final muted = isLight ? const Color(0x9E3C3C43) : const Color(0x9EEBEBF5);
    Color selected(Color on, Color off) => WidgetStateColor.resolveWith(
      (s) => s.contains(WidgetState.selected) ? on : off,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffold,
      // No bundled font → platform system font (SF on iOS).
      // Material's default tracking (+0.1 to +0.5) reads as Android on an
      // iPhone; tighten it the way the system font is tracked natively.
      extensions: [?paper],
      textTheme: _tightType(
        ThemeData(brightness: scheme.brightness, useMaterial3: true).textTheme,
      ).apply(bodyColor: paper?.ink, displayColor: paper?.ink),
      splashFactory: NoSplash.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: scaffold,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_cardRadius),
          side: BorderSide(
            color: scheme.outlineVariant,
            width: isLight ? 1 : 0.5,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_ctrlRadius),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(50),
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outline),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_ctrlRadius),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: scheme.primary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_ctrlRadius),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_ctrlRadius),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_ctrlRadius),
          borderSide: BorderSide(color: scheme.onSurface, width: 1.5),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      chipTheme: ChipThemeData(
        side: BorderSide(color: scheme.outlineVariant),
        backgroundColor: scheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 0.5,
        space: 0.5,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? scheme.primary : null,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: sheet,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: sheet,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        dialHandColor: accent,
        dialBackgroundColor: track,
        dialTextColor: selected(onAccent, scheme.onSurface),
        hourMinuteColor: selected(accent.withValues(alpha: 0.18), track),
        hourMinuteTextColor: selected(accent, scheme.onSurface),
        dayPeriodColor: selected(
          accent.withValues(alpha: 0.18),
          Colors.transparent,
        ),
        dayPeriodTextColor: selected(accent, scheme.onSurface),
        dayPeriodBorderSide: BorderSide(color: track),
        entryModeIconColor: muted,
        helpTextStyle: TextStyle(color: muted, fontWeight: FontWeight.w600),
        cancelButtonStyle: TextButton.styleFrom(foregroundColor: muted),
        confirmButtonStyle: TextButton.styleFrom(foregroundColor: accent),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: sheet,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
