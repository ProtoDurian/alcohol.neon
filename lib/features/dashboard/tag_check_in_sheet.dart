import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../config/app_config.dart';
import '../../core/error_log.dart';
import '../../core/error_words.dart';
import '../../core/problem.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_modal.dart';
import '../nfc/nfc_service.dart';
import '../nfc/tag_scanner.dart';

/// How the user checked in from the tag sheet: by hand, or with the tag
/// [tagId] read in the sheet.
class TagCheckIn {
  final String? tagId;
  const TagCheckIn.hand() : tagId = null;
  const TagCheckIn.tag(String this.tagId);
}

/// The tag sheet's phone access, behind one class so tests can fake it.
class TagReader {
  const TagReader();

  Future<NfcState> state() => const TagScanner().state();

  Future<Result<NfcScanResult>> scan() =>
      NfcService().scan(base: AppConfig.current.nfcTagBaseUrl);

  Future<void> cancel() => NfcService.cancel();

  /// iPhone shows Apple's own scan sheet; Android has none.
  bool get systemSheet => Platform.isIOS;
}

/// Option J: a tag habit's tick. On iPhone it opens Apple's scanner at once
/// and shows our sheet only when the scan is cancelled or fails, or NFC is
/// off or missing. On Android our sheet opens already scanning ("Hold your
/// phone near the tag"). "Check in without the tag" checks in by hand.
/// Returns a [TagCheckIn], or null on Cancel.
Future<TagCheckIn?> showTagCheckInSheet(
  BuildContext context,
  String name,
) async {
  final reader = TagCheckInSheet.reader;
  String? message;
  if (reader.systemSheet && await reader.state() == NfcState.on) {
    final res = await reader.scan();
    switch (res) {
      case Ok(value: NfcScanResult(kind: NfcTagKind.lazytax, :final tagId?)):
        HapticFeedback.mediumImpact();
        return TagCheckIn.tag(tagId);
      case Ok():
        message = 'That isn’t a LazyTax tag.';
      case Err(:final problem):
        // Short enough for the sheet title: "We couldn’t read the tag.",
        // "NFC is off." A cancelled scan is no error, but the sheet still
        // needs a title to offer the hand check-in.
        final words = ErrorWords.of(problem, thing: 'tag');
        _log(problem);
        message = words.silent ? 'Scan cancelled.' : '${words.headline}.';
    }
  }
  if (!context.mounted) return null;
  return showGlassSheet<TagCheckIn>(
    context,
    (_) => TagCheckInSheet(name: name, message: message),
    radius: 30,
  );
}

/// A scan problem made on the phone never went through ApiClient: log it
/// here, once, as shown in this sheet.
void _log(Problem p) =>
    (ErrorLog.of(p) ?? ErrorLog.record(p)).shown ??= 'tag_check_in sheet';

class TagCheckInSheet extends StatefulWidget {
  final String name;

  /// Why Apple's scan ended without a tag; the sheet then only offers the
  /// hand check-in.
  final String? message;
  const TagCheckInSheet({super.key, required this.name, this.message});

  /// Swapped in tests.
  static TagReader reader = const TagReader();

  @override
  State<TagCheckInSheet> createState() => _TagCheckInSheetState();
}

class _TagCheckInSheetState extends State<TagCheckInSheet> {
  NfcState? _nfc;
  bool _scanning = false;
  bool _closed = false;
  String? _error;

  TagReader get _reader => TagCheckInSheet.reader;

  @override
  void initState() {
    super.initState();
    if (widget.message != null) {
      _nfc = NfcState.on;
      return;
    }
    _reader.state().then((s) {
      if (!mounted) return;
      setState(() => _nfc = s);
      if (s == NfcState.on) _scan();
    });
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _stop() {
    if (_closed) return;
    _closed = true;
    if (_scanning) unawaited(_reader.cancel());
  }

  /// Listens for the tag. The last error stays until the next answer.
  Future<void> _scan() async {
    if (_scanning || _closed) return;
    setState(() => _scanning = true);
    final res = await _reader.scan();
    if (!mounted || _closed) return;
    setState(() => _scanning = false);
    switch (res) {
      case Ok(value: NfcScanResult(kind: NfcTagKind.lazytax, :final tagId?)):
        HapticFeedback.mediumImpact();
        _closed = true;
        _error = null;
        Navigator.of(context).pop(TagCheckIn.tag(tagId));
        return;
      case Ok():
        setState(
          () => _error =
              'That isn’t a LazyTax tag. Hold your phone near the tag for '
              '${widget.name}.',
        );
      case Err(:final problem):
        // Closing Apple's scanner is not an error worth a line.
        final words = ErrorWords.of(problem, thing: 'tag');
        _log(problem);
        setState(
          () =>
              _error = words.silent ? null : '${words.headline}. ${words.line}',
        );
    }
    unawaited(_scan());
  }

  void _close([TagCheckIn? result]) {
    _stop();
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final theme = Theme.of(context);
    final nfc = _nfc;
    final unavailable =
        widget.message ??
        switch (nfc) {
          NfcState.off => 'NFC is off. Turn it on in Settings to scan.',
          NfcState.none => 'This phone has no tag reader.',
          _ => null,
        };
    final small = TextStyle(fontSize: 13, height: 18 / 13, color: t.muted);
    Widget title(String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 250),
          child: Semantics(
            header: true,
            liveRegion: true,
            child: _BalancedText(
              text,
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 22,
                height: 1.18,
                letterSpacing: -0.6,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.name, textAlign: TextAlign.center, style: small),
            if (nfc == null)
              const SizedBox(height: 150)
            else if (unavailable != null)
              title(unavailable)
            else ...[
              const SizedBox(height: 20),
              Center(child: _Beacon(pulse: _scanning)),
              const SizedBox(height: 20),
              title('Hold your phone near the tag'),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(error, textAlign: TextAlign.center, style: small),
                ),
            ],
            _SheetLink(
              'Check in without the tag',
              color: t.accent,
              underline: true,
              onTap: () => _close(const TagCheckIn.hand()),
            ),
            Text(
              'Once done, you can’t undo this check-in.',
              textAlign: TextAlign.center,
              style: small,
            ),
            _SheetLink('Cancel', color: t.muted, onTap: _close),
          ],
        ),
      ),
    );
  }
}

/// A 48 high text button across the sheet.
class _SheetLink extends StatelessWidget {
  final String label;
  final Color color;
  final bool underline;
  final VoidCallback onTap;
  const _SheetLink(
    this.label, {
    required this.color,
    required this.onTap,
    this.underline = false,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: color,
                decoration: underline ? TextDecoration.underline : null,
                decorationColor: color,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The tag in a 64 accent-tinted circle, pulsing while the phone listens.
class _Beacon extends StatefulWidget {
  final bool pulse;
  const _Beacon({required this.pulse});

  @override
  State<_Beacon> createState() => _BeaconState();
}

class _BeaconState extends State<_Beacon> with SingleTickerProviderStateMixin {
  late final _ring = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1650),
  );

  @override
  void dispose() {
    _ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = GlassTokens.of(context).accent;
    final still = MediaQuery.of(context).disableAnimations || !widget.pulse;
    if (still) {
      _ring.stop();
    } else if (!_ring.isAnimating) {
      _ring.repeat();
    }
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _ring,
        builder: (_, child) {
          final v = still ? 1.0 : Curves.easeOut.transform(_ring.value);
          return Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withValues(alpha: 0.12),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.3 * (1 - v)),
                  spreadRadius: 16 * v,
                ),
              ],
            ),
            alignment: Alignment.center,
            child: child,
          );
        },
        child: TagGlyph(size: 32, color: accent),
      ),
    );
  }
}

/// The tag with radio waves, from the J mockup.
class TagGlyph extends StatelessWidget {
  final double size;
  final Color color;
  const TagGlyph({super.key, required this.size, required this.color});

  static const _svg =
      '<svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="1.9" '
      'stroke-linecap="round" stroke-linejoin="round"><path d="M3 5.5h6.7a2 2 '
      '0 0 1 1.4.6l7 7a2 2 0 0 1 0 2.8l-5.2 5.2a2 2 0 0 1-2.8 0l-7-7a2 2 0 0 '
      '1-.6-1.4V6a.5.5 0 0 1 .5-.5Z"/><circle cx="7.1" cy="10.1" r="1.4" '
      'stroke="none" fill="#000"/><path d="M15.1 5.7a5 5 0 0 1 3.2 3.2M16.1 '
      '2a9 9 0 0 1 5.9 5.9"/></svg>';

  @override
  Widget build(BuildContext context) => SvgPicture.string(
    _svg,
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

/// Centred text whose lines are about the same length, like CSS
/// `text-wrap: balance`: the narrowest width that keeps the line count.
class _BalancedText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  const _BalancedText(this.text, {this.style});

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final dir = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        int lines(double w) {
          final p = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: dir,
            textScaler: scaler,
          )..layout(maxWidth: w);
          final n = p.computeLineMetrics().length;
          p.dispose();
          return n;
        }

        final max = box.maxWidth;
        final target = lines(max);
        var lo = 0.0, hi = max;
        while (hi - lo > 1) {
          final mid = (lo + hi) / 2;
          lines(mid) > target ? lo = mid : hi = mid;
        }
        return SizedBox(
          width: max,
          child: Center(
            child: SizedBox(
              width: hi.ceilToDouble(),
              child: Text(text, textAlign: TextAlign.center, style: style),
            ),
          ),
        );
      },
    );
  }
}
