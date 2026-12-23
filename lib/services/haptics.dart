import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Haptics Flutter's [HapticFeedback] can't make: a very light tap at a
/// chosen strength. iPhone: a light impact at that intensity. Android: the
/// lightest vibration primitive the phone has (low tick, else tick), scaled.
/// Phones without either get no tap.
class Haptics {
  Haptics._();

  static const _channel = MethodChannel('neon/haptics');

  /// The perfect-week lift-off: 1 medium impact.
  static void liftOff() => HapticFeedback.mediumImpact();

  /// A very light tap, [strength] 0 to 1.
  static void wingTap(double strength) {
    if (kIsWeb) return;
    _channel
        .invokeMethod<void>('tap', strength.clamp(0.0, 1.0))
        .catchError((_) {});
  }
}
