import 'package:flutter/material.dart';

import 'colour_setting.dart';
import 'glass.dart';

/// The sign-in screen's raised-paper buttons: matte paper lifted off the open
/// sky by a soft shadow and a thin paper edge underneath. Light uses warm
/// white paper; dark uses Moonlit paper, the same warm paper a little softer.
class RaisedPaper {
  /// The email button's paper and its label.
  final Color paper;
  final Color ink;

  /// The paper's thickness: a solid line just below each button.
  final Color paperEdge;
  final Color providerEdge;

  /// The light catching the email paper's top edge.
  final Color rim;

  /// The soft shadow that lifts every button.
  final List<BoxShadow> lift;

  /// Glows behind the buttons, on top of the sky.
  final List<Glow> glows;

  /// Error and offline text above the buttons.
  final Color error;

  /// The "Environment: pichu" line: stronger than the usual muted grey.
  final Color environment;

  const RaisedPaper._({
    required this.paper,
    required this.ink,
    required this.paperEdge,
    required this.providerEdge,
    required this.rim,
    required this.lift,
    required this.glows,
    required this.error,
    required this.environment,
  });

  static const _navy = Color(0xFF14304A);

  static final light = RaisedPaper._(
    paper: Paper.skyLight.glass,
    ink: Paper.skyLight.link,
    paperEdge: const Color(0xFFE3DCCB),
    providerEdge: const Color(0xFFD5DEE6),
    rim: Colors.white,
    lift: [
      BoxShadow(
        color: _navy.withValues(alpha: 0.15),
        blurRadius: 4,
        offset: const Offset(0, 2),
      ),
      BoxShadow(
        color: _navy.withValues(alpha: 0.5),
        blurRadius: 24,
        offset: const Offset(0, 10),
        spreadRadius: -10,
      ),
      BoxShadow(
        color: _navy.withValues(alpha: 0.18),
        blurRadius: 12,
        offset: const Offset(0, 6),
        spreadRadius: -4,
      ),
    ],
    glows: const [
      (
        at: Alignment(-0.3, 0.6),
        size: Size(840, 660),
        color: Color(0x472BB7E3),
      ),
    ],
    error: const Color(0xFFB91C1C),
    environment: const Color(0xD93C3C43),
  );

  static final moonlit = RaisedPaper._(
    paper: const Color(0xFFF7F1E6),
    ink: const Color(0xFF1D4668),
    paperEdge: const Color(0xFFC8BBA2),
    providerEdge: const Color(0xFFAEBCCB),
    rim: Colors.white,
    lift: [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.6),
        blurRadius: 4,
        offset: const Offset(0, 2),
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.8),
        blurRadius: 24,
        offset: const Offset(0, 12),
        spreadRadius: -8,
      ),
      BoxShadow(
        color: Paper.skyDark.link.withValues(alpha: 0.18),
        blurRadius: 26,
        spreadRadius: -2,
      ),
    ],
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
