import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Wisp holding up a blackboard with a short chalk message: the empty
/// Friends tab, the invite poster, the waiting screen and the end of a quest.
/// Dark slate, cream Gaegu chalk, a frame made from the Today branch with 2
/// leaves. Sways slowly unless [still] or Reduce Motion is on. Only one
/// moving Wisp per screen.
///
/// Drawn on the approved mockup's 204 wide layout and scaled to [width].
/// The board hangs from Wisp's paws: its bottom twig runs through both paw
/// points read from hold.webp, and Wisp is drawn in front, so the claws wrap
/// over the twig at every size.
class WispBoard extends StatefulWidget {
  final String message;
  final double width;
  final bool still;

  const WispBoard({
    super.key,
    this.message = 'You don’t\nhave to do\nthis alone',
    this.width = 204,
    this.still = false,
  });

  static const _w = 204.0, _h = 378.0;

  /// Where Wisp sits in the layout.
  static const _hold = Rect.fromLTWH(10, 163.13, 184, 208.18);

  /// hold.webp is 312 px wide. The middle of each paw's fingers, in its
  /// pixels: where the bottom twig must pass to sit in the grip.
  static const _holdPx = 312.0;
  static const _pawL = Offset(11, 36), _pawR = Offset(292, 34);

  /// The board, and the board-local height of the middle of its bottom twig
  /// (141.4 + 17.2 / 2).
  static const _boardW = 167.88, _boardH = 150.0, _twigMid = 150.0;

  @override
  State<WispBoard> createState() => _WispBoardState();
}

class _WispBoardState extends State<WispBoard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sway = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  );
  ui.Image? _chalk;
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(
    (info, _) => setState(() => _chalk = info.image),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still =
        widget.still ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);
    if (still) {
      _sway.stop();
    } else if (!_sway.isAnimating) {
      _sway.repeat();
    }
    final stream = const AssetImage(
      'assets/brand/board/chalk.webp',
    ).resolve(createLocalImageConfiguration(context));
    if (stream.key != _stream?.key) {
      _stream?.removeListener(_listener);
      _stream = stream..addListener(_listener);
    }
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _sway.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final slate = dark ? const Color(0xFF3F625A) : const Color(0xFF34504A);
    final slate2 = dark ? const Color(0xFF34524C) : const Color(0xFF2A413D);
    final scale = widget.width / WispBoard._w;
    final label = widget.message.replaceAll('\n', ' ');

    Widget twig(String side, double l, double t, double w, double h) =>
        Positioned(
          left: l,
          top: t,
          width: w,
          height: h,
          child: _Twig(asset: 'assets/brand/board/tw-$side.webp', dark: dark),
        );

    const chalkStyle = TextStyle(
      fontFamily: 'Gaegu',
      fontWeight: FontWeight.w700,
      fontSize: 31,
      height: 1.08,
      wordSpacing: -31 * 0.17,
      color: Color(0xFFFFFAEC),
    );
    // The message breaks only where it says; no-break spaces keep a line
    // whole when the centred relayout comes out a hair narrow (iPhone).
    final chalkText = Text.rich(
      chalkSpans(widget.message.replaceAll(' ', '\u00A0'), chalkStyle),
      textAlign: TextAlign.center,
      softWrap: false,
      style: chalkStyle,
    );
    final chalk = _chalk;

    final board = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.1, -0.3),
                radius: 1.1,
                colors: [slate, slate2],
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x5914304A),
                  offset: Offset(0, 6),
                  blurRadius: 14,
                  spreadRadius: -4,
                ),
              ],
            ),
            child: Image.asset(
              'assets/brand/board/smudge.webp',
              fit: BoxFit.fill,
            ),
          ),
        ),
        Positioned.fill(
          child: Padding(
            // The slate shows between the top and bottom twigs (8.6 each);
            // the chalk sits in the middle of it, whatever its line count.
            padding: const EdgeInsets.symmetric(vertical: 11.9),
            child: Align(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: chalk == null
                    ? chalkText
                    : ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (_) => ImageShader(
                          chalk,
                          TileMode.repeated,
                          TileMode.repeated,
                          (Matrix4.identity()..scaleByDouble(
                                64 / chalk.width,
                                64 / chalk.height,
                                1,
                                1,
                              ))
                              .storage,
                        ),
                        child: chalkText,
                      ),
              ),
            ),
          ),
        ),
        twig('l', -8.1, -13.5, 16.2, 177.1),
        twig('r', 159.8, -13.5, 16.2, 177.1),
        twig('t', -13.5, -31.6, 195.0, 40.2),
        twig('b', -13.5, 141.4, 195.0, 17.2),
      ],
    );

    // The paws in layout points; the twig's middle runs from one to the other.
    final k = WispBoard._hold.width / WispBoard._holdPx;
    final pawL = WispBoard._hold.topLeft + WispBoard._pawL * k;
    final pawR = WispBoard._hold.topLeft + WispBoard._pawR * k;
    final grip = (pawL + pawR) / 2;
    final tilt = math.atan2(pawR.dy - pawL.dy, pawR.dx - pawL.dx);

    final scene = SizedBox(
      width: WispBoard._w,
      height: WispBoard._h,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: grip.dx - WispBoard._boardW / 2,
            top: grip.dy - WispBoard._twigMid,
            width: WispBoard._boardW,
            height: WispBoard._boardH,
            child: Transform.rotate(
              angle: tilt,
              alignment: Alignment(
                0,
                2 * WispBoard._twigMid / WispBoard._boardH - 1,
              ),
              child: board,
            ),
          ),
          // In front of the board, so the paws cover the twig.
          Positioned.fromRect(
            rect: WispBoard._hold,
            child: Image.asset('assets/brand/wisp/hold.webp', fit: BoxFit.fill),
          ),
        ],
      ),
    );

    return Semantics(
      image: true,
      label: 'Wisp holds up a blackboard: $label',
      child: ExcludeSemantics(
        child: SizedBox(
          width: WispBoard._w * scale,
          height: WispBoard._h * scale,
          child: FittedBox(
            child: AnimatedBuilder(
              animation: _sway,
              builder: (context, child) {
                // CSS "br": -1° to 1.6° and back, eased, about the feet.
                final t = Curves.easeInOut.transform(
                  1 - (2 * _sway.value - 1).abs(),
                );
                final deg = -1 + 2.6 * t;
                return Transform.rotate(
                  angle: deg * math.pi / 180,
                  alignment: Alignment.bottomCenter,
                  child: child,
                );
              },
              child: scene,
            ),
          ),
        ),
      ),
    );
  }
}

/// Gaegu's apostrophe is as wide as a letter; handwriting tucks it in, so it
/// gets 0.24 em, as in the mockup. Shared with other chalk and Gaegu titles.
TextSpan chalkSpans(String text, TextStyle style) {
  final size = style.fontSize ?? 14;
  final parts = text.split('’');
  return TextSpan(
    children: [
      for (var i = 0; i < parts.length; i++) ...[
        if (i > 0)
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: SizedBox(
              width: size * 0.24,
              child: Transform.translate(
                offset: Offset(-size * 0.08, 0),
                child: Text(
                  '’',
                  style: style,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                ),
              ),
            ),
          ),
        TextSpan(text: parts[i]),
      ],
    ],
  );
}

/// One side of the twig frame, with the mockup's soft shadow.
class _Twig extends StatelessWidget {
  final String asset;
  final bool dark;
  const _Twig({required this.asset, required this.dark});

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(asset, fit: BoxFit.fill);
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        Transform.translate(
          offset: const Offset(0, 1),
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 0.6, sigmaY: 0.6),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                dark ? const Color(0x80000000) : const Color(0x731E1414),
                BlendMode.srcIn,
              ),
              child: image,
            ),
          ),
        ),
        if (dark)
          ColorFiltered(
            colorFilter: const ColorFilter.matrix([
              1.12, 0, 0, 0, 0, //
              0, 1.12, 0, 0, 0, //
              0, 0, 1.12, 0, 0, //
              0, 0, 0, 1, 0,
            ]),
            child: image,
          )
        else
          image,
      ],
    );
  }
}
