import 'package:flutter/material.dart';

/// The app's accent colour: Sky, the only one. Ticks, links, progress,
/// selection, primary buttons, the check-in burst and the background glow
/// follow it; money, missed, streak and Strava colours and the habit pictures
/// don't. Sky also has a [paper]: a warm Paper background, its own glass,
/// text and flame colours.
enum AppColour {
  sky(
    'Sky',
    Color(0xFF416078),
    Color(0xFF85CAFF),
    Color(0xFF132F45),
    paper: (light: Paper.skyLight, dark: Paper.skyDark),
  );

  const AppColour(this.label, this.light, this.dark, this.onDark, {this.paper});

  final String label;

  /// The Paper look for this colour, or null for the plain glass look.
  final ({Paper light, Paper dark})? paper;

  Paper? paperFor(Brightness b) =>
      b == Brightness.dark ? paper?.dark : paper?.light;

  /// The accent on the light theme; marks and text on it are white.
  final Color light;

  /// The accent on the dark theme; marks and text on it are [onDark].
  final Color dark;
  final Color onDark;

  Color accent(Brightness b) => b == Brightness.dark ? dark : light;
  Color onAccent(Brightness b) =>
      b == Brightness.dark ? onDark : const Color(0xFFFFFFFF);
}

/// The Paper look's colours: one row of the approved shades (shade 4, Sky),
/// read by the theme, the glass, the backdrop, flames and the visit streak.
@immutable
class Paper extends ThemeExtension<Paper> {
  /// The page behind everything, under a faint paper grain.
  final Color background;

  /// Cards, sheets and bars.
  final Color glass;

  /// Text.
  final Color ink;

  /// A soft highlight: the visit card's tint. Taken from the approved
  /// mockup's card, which uses its own pop instead of the shade's.
  final Color pop;

  /// Habit streak flames.
  final Color flame;

  /// Calendar marks and links, such as "Visit streak".
  final Color link;

  /// The two background glows: a warm one low on the left, a cool one top right.
  final Color warmGlow;
  final Color coolGlow;

  const Paper({
    required this.background,
    required this.glass,
    required this.ink,
    required this.pop,
    required this.flame,
    required this.link,
    required this.warmGlow,
    required this.coolGlow,
  });

  static const skyLight = Paper(
    background: Color(0xFFFFF3DE),
    glass: Color(0xFFFFFCF4),
    ink: Color(0xFF513523),
    pop: Color(0xFFB3E3FF),
    flame: Color(0xFF944C23),
    link: Color(0xFF235B82),
    warmGlow: Color(0xFFFFE4B1),
    coolGlow: Color(0xFFD4EFFF),
  );

  static const skyDark = Paper(
    background: Color(0xFF262638),
    glass: Color(0xFF363647),
    ink: Color(0xFFFFF3E2),
    pop: Color(0xFF215078),
    flame: Color(0xFFFFC078),
    link: Color(0xFFB3E3FF),
    warmGlow: Color(0xFF503125),
    coolGlow: Color(0xFF203451),
  );

  /// Secondary text: the ink mixed most of the way from the glass.
  Color get muted => Color.lerp(glass, ink, 0.83)!;

  @override
  Paper copyWith() => this;

  @override
  Paper lerp(Paper? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return Paper(
      background: mix(background, other.background),
      glass: mix(glass, other.glass),
      ink: mix(ink, other.ink),
      pop: mix(pop, other.pop),
      flame: mix(flame, other.flame),
      link: mix(link, other.link),
      warmGlow: mix(warmGlow, other.warmGlow),
      coolGlow: mix(coolGlow, other.coolGlow),
    );
  }
}
