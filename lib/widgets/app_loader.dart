import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/glass.dart';
import 'brand_mark.dart';

/// Shared full-screen loading indicator: the Butterfly loop. Wisp's
/// butterfly lifts off the hand, flies one small loop and lands, while Wisp
/// leans in to watch. Centered, looping; a drop-in replacement for
/// `Center(child: CircularProgressIndicator())` on page-level loads.
///
/// Shows nothing for the first [delay]: most waits end sooner, and a loader
/// that appears for a split second reads as a glitch. It then fades in.
class AppLoader extends StatefulWidget {
  final double size;
  const AppLoader({super.key, this.size = 140});

  static const delay = Duration(milliseconds: 300);

  /// Off under `flutter test`, where an endless loop would keep
  /// `pumpAndSettle` from ever settling.
  static bool loops = !Platform.environment.containsKey('FLUTTER_TEST');

  @override
  State<AppLoader> createState() => _AppLoaderState();
}

class _AppLoaderState extends State<AppLoader>
    with SingleTickerProviderStateMixin {
  static const _body = AssetImage('assets/brand/wisp_loader_body.webp');
  static const _fly = AssetImage('assets/brand/wisp_loader_butterfly.webp');

  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );
  Timer? _timer;
  bool _show = false;
  bool _cached = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(AppLoader.delay, () {
      if (!mounted) return;
      setState(() => _show = true);
      _run();
    });
  }

  /// Loops from the start once shown, unless motion is off.
  void _run() {
    if (_show && AppLoader.loops && !MediaQuery.disableAnimationsOf(context)) {
      if (!_loop.isAnimating) _loop.repeat();
    } else {
      _loop
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_cached) {
      _cached = true;
      // Decoded during the delay, so the first frame has both layers.
      precacheImage(_body, context);
      precacheImage(_fly, context);
    }
    _run();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return Center(
      child: SizedBox.square(
        dimension: size,
        child: AnimatedOpacity(
          opacity: _show ? 1 : 0,
          duration: _show ? const Duration(milliseconds: 200) : Duration.zero,
          curve: Curves.easeOut,
          child: !_show
              ? null
              : Semantics(
                  label: 'Loading',
                  image: true,
                  excludeSemantics: true,
                  child: RepaintBoundary(
                    child: FittedBox(
                      child: SizedBox.square(
                        dimension: 140,
                        child: AnimatedBuilder(
                          animation: _loop,
                          builder: (_, _) => _frame(_loop.value),
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  /// One frame of the loop at [t] (0 to 1), in the 140 square of the
  /// approved mockup (wisp-loader-options, option 1).
  static Widget _frame(double t) {
    const deg = math.pi / 180;
    // The butterfly flies for the first 80%, then rests on the hand.
    final u = math.min(t / 0.8, 1.0);
    final flying = t < 0.8;
    final lean = flying ? math.pow(math.sin(math.pi * u), 2).toDouble() : 0.0;
    final theta = 2 * math.pi * (1 - math.pow(1 - u, 1.5));
    final x = 10 * math.sin(theta) + 4 * math.sin(2 * theta);
    final y = -13 * (1 - math.cos(theta));
    final turn = -14 * deg * math.sin(theta);
    final grow = 1 + 0.25 * (1 - math.cos(theta)) / 2;
    final flap = flying
        ? 1 - 0.5 * math.pow(math.sin(11 * math.pi * u), 2)
        : 1 - 0.3 * math.pow(math.sin(math.pi * (t - 0.8) / 0.2), 2);
    return Stack(
      children: [
        Positioned(
          left: 6,
          top: 10,
          width: 113.4,
          height: 128,
          child: Transform(
            origin: const Offset(56.7, 128),
            transform: Matrix4.rotationZ(1.2 * deg * lean)
              ..scaleByDouble(1, 1 + 0.018 * lean, 1, 1),
            child: const Image(image: _body, fit: BoxFit.fill),
          ),
        ),
        Positioned(
          left: 104.1,
          top: 28.4,
          width: 19.1,
          height: 17.5,
          child: Transform(
            origin: const Offset(19.1 / 2, 17.5 / 2),
            transform: Matrix4.translationValues(x, y, 0)
              ..rotateZ(turn)
              ..scaleByDouble(grow, grow, 1, 1),
            child: Transform(
              // Wings squash along an axis turned 33°.
              origin: const Offset(19.1 * 0.21, 17.5 * 0.8),
              transform: Matrix4.rotationZ(33 * deg)
                ..scaleByDouble(1, flap.toDouble(), 1, 1)
                ..rotateZ(-33 * deg),
              child: const Image(image: _fly, fit: BoxFit.fill),
            ),
          ),
        ),
      ],
    );
  }
}

/// A full-screen loading state: [AppLoader] on the glass backdrop, the same
/// as Today's own loading state.
///
/// [GlassLoadingScreen.launch] is the launch screen instead: Wisp and the
/// wordmark, centred where the native launch screen shows them, so launch
/// reads as one screen. Auth restore and session bootstrap use it.
class GlassLoadingScreen extends StatelessWidget {
  final bool _launch;
  const GlassLoadingScreen({super.key}) : _launch = false;
  const GlassLoadingScreen.launch({super.key}) : _launch = true;

  @override
  Widget build(BuildContext context) => AmbientBackdrop(
    child: Scaffold(
      backgroundColor: Colors.transparent,
      body: _launch ? const Center(child: BrandMark()) : const AppLoader(),
    ),
  );
}
