import 'package:flutter/material.dart';
import 'package:puppet/puppet.dart';

/// How Wisp is drawn. Each is its own character file in `assets/puppets/`.
enum WispPose {
  sitting(1),
  crawling(860 / 540),
  hanging(776 / 484);

  /// Width over height, so the space is right before the file has loaded.
  final double aspect;
  const WispPose(this.aspect);

  String get asset => 'assets/puppets/wisp-$name';
}

/// Everything Wisp can do. A clip belongs to one [WispPose].
enum WispClip {
  daydream(WispPose.sitting, 'dream'),
  butterflyFlight(WispPose.sitting, 'flight'),
  wave(WispPose.sitting, 'wave'),
  sway(WispPose.sitting, 'sway'),
  cheer(WispPose.sitting, 'cheer'),
  sleepy(WispPose.sitting, 'sleepy'),
  crawl(WispPose.crawling, 'crawl'),
  lookAround(WispPose.crawling, 'rest'),
  crawlNap(WispPose.crawling, 'nap'),
  climb(WispPose.hanging, 'climb'),
  swing(WispPose.hanging, 'swing'),
  hangNap(WispPose.hanging, 'nap');

  final WispPose pose;

  /// The clip's name inside the character file.
  final String key;
  const WispClip(this.pose, this.key);
}

/// Wisp, the mascot, alive.
///
/// ```dart
/// const Wisp(WispClip.wave, width: 220)
/// ```
///
/// Change [clip] and Wisp blends into it; a clip from another [WispPose] fades
/// across. Every clip loops until you change it. With Reduce Motion on, Wisp
/// holds still. See docs/wisp.md.
class Wisp extends StatelessWidget {
  final WispClip clip;

  /// Null fills the width it is given.
  final double? width;

  /// Called at the end of each loop, for example to go back to [WispClip.daydream]
  /// after one [WispClip.cheer].
  final VoidCallback? onLoop;

  /// Null hides Wisp from screen readers, for when text nearby says it all.
  final String? semanticLabel;

  /// Puppet parts not drawn, such as [butterfly] when it flies on its own.
  final Set<String> hide;

  /// The sitting Wisp's own butterfly.
  static const butterfly = {'wingFar', 'bug', 'wingNear'};

  const Wisp(
    this.clip, {
    super.key,
    this.width,
    this.onLoop,
    this.semanticLabel = 'Wisp the sloth',
    this.hide = const {},
  });

  static final _loading = <WispPose, Future<PuppetData>>{};
  static final _loaded = <WispPose, PuppetData>{};

  /// Loads a pose early, so it shows on the first frame. Loaded poses are kept
  /// (about 5 MB of picture each).
  static Future<PuppetData> preload(WispPose pose) =>
      _loading[pose] ??= _load(pose);

  static Future<PuppetData> _load(WispPose pose) async {
    try {
      return _loaded[pose] = await PuppetData.asset(pose.asset);
    } catch (_) {
      _loading.remove(pose); // so the next Wisp tries again
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pose = clip.pose;
    return SizedBox(
      width: width,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: AspectRatio(
          key: ValueKey(pose),
          aspectRatio: pose.aspect,
          child: FutureBuilder(
            future: preload(pose),
            initialData: _loaded[pose],
            builder: (context, loaded) {
              if (loaded.hasError) {
                return Image.asset(
                  'assets/brand/wisp0.webp',
                  semanticLabel: semanticLabel,
                  excludeFromSemantics: semanticLabel == null,
                );
              }
              final data = loaded.data;
              if (data == null) return const SizedBox.expand();
              final view = PuppetView(
                data: data,
                clip: clip.key,
                onEnd: onLoop == null ? null : (_) => onLoop!(),
                semanticLabel: semanticLabel,
                hide: hide,
                // Climbing and swinging share the branch: it stays put.
                resume: pose == WispPose.hanging,
              );
              return pose == WispPose.hanging ? _FadedEnds(child: view) : view;
            },
          ),
        ),
      ),
    );
  }
}

/// Fades the branch out at both ends instead of cutting it off.
class _FadedEnds extends StatelessWidget {
  final Widget child;
  const _FadedEnds({required this.child});

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (rect) => const LinearGradient(
      colors: [
        Color(0x00000000),
        Color(0xFF000000),
        Color(0xFF000000),
        Color(0x00000000),
      ],
      stops: [0, .07, .93, 1],
    ).createShader(rect),
    child: child,
  );
}
