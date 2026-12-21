import 'package:flutter/material.dart';

/// Wisp above the painted Gaegu Wash "LazyTax" wordmark: the splash and the
/// sign-in mark. The wordmark has a light and a dark painting.
class BrandMark extends StatelessWidget {
  final double wisp;
  final double wordmark;
  const BrandMark({super.key, this.wisp = 200, this.wordmark = 54});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: 'LazyTax',
      image: true,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset('assets/brand/wisp0.webp', height: wisp),
          SizedBox(height: wordmark * 0.19),
          Image.asset(
            dark ? 'assets/brand/gaegu1.png' : 'assets/brand/gaegu0.png',
            height: wordmark,
          ),
        ],
      ),
    );
  }
}
