import 'package:flutter/material.dart';

import 'colour_setting.dart';
import 'glass.dart';

/// The sign-in screen's open sky around its paper buttons: the glows behind
/// them and the colours of the lines above them, in light and dark.
class RaisedPaper {
  /// Glows behind the buttons, on top of the sky.
  final List<Glow> glows;

  /// Error and offline text above the buttons.
  final Color error;

  /// The "Environment: pichu" line: stronger than the usual muted grey.
  final Color environment;

  const RaisedPaper._({
    required this.glows,
    required this.error,
    required this.environment,
  });

  static const light = RaisedPaper._(
    glows: [
      (
        at: Alignment(-0.3, 0.6),
        size: Size(840, 660),
        color: Color(0x472BB7E3),
      ),
    ],
    error: Color(0xFFB91C1C),
    environment: Color(0xD93C3C43),
  );

  static final moonlit = RaisedPaper._(
    glows: [
      (
        at: const Alignment(0, 0.72),
        size: const Size(1240, 880),
        color: Paper.skyDark.coolGlow,
      ),
      (
        at: const Alignment(-0.1, 0.64),
        size: const Size(760, 600),
        color: const Color(0x1F5BD3F5),
      ),
    ],
    error: const Color(0xFFFFA3A3),
    environment: const Color(0xB3EBEBF5),
  );

  static RaisedPaper of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? moonlit : light;
}
