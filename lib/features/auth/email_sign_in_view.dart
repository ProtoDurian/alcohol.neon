import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../auth/auth_service.dart';
import '../../auth/email_flow.dart';
import '../../auth/mail_apps.dart';
import '../../theme/colour_setting.dart';
import '../../theme/glass.dart';
import '../../theme/raised_paper.dart';
import '../../widgets/glass_page.dart';
import '../../widgets/paper_button.dart';
import '../../widgets/wisp.dart';
import 'find_account_sheets.dart';

/// In-app email sign-in: "What's your email?", then "Enter your code", on
/// the sign-in screen's open sky. Back goes one step back; from the email
/// screen it ends the sign-in.
class EmailSignInView extends StatefulWidget {
  final EmailFlow flow;
  const EmailSignInView({super.key, required this.flow});

  @override
  State<EmailSignInView> createState() => _EmailSignInViewState();
}

class _EmailSignInViewState extends State<EmailSignInView> {
  EmailFlow get flow => widget.flow;
  double _keyboard = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    // Android's Back hides the keyboard but keeps the box focused; let go,
    // so Wisp stops talking.
    if (_keyboard > 0 && keyboard == 0 && !isCupertino(context)) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => FocusManager.instance.primaryFocus?.unfocus(),
      );
    }
    _keyboard = keyboard;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The Scaffold hides the keyboard from its body, so read it here.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return ListenableBuilder(
      listenable: flow,
      builder: (context, _) {
        final code = flow.step == EmailStep.code;
        void back() => code && flow.linking == null
            ? flow.changeEmail()
            : context.read<AuthService>().cancelEmail();
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) back();
          },
          child: AmbientBackdrop(
            accent: AppColour.sky.accent(theme.brightness),
            glows: RaisedPaper.of(context).glows,
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: _EdgeSwipe(
                onBack: back,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) {
                    final forward = child.key == const ValueKey('code');
                    return SlideTransition(
                      position: Tween(
                        begin: Offset(forward ? 1 : -1, 0),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    );
                  },
                  child: code
                      ? _CodeStep(
                          key: const ValueKey('code'),
                          flow: flow,
                          onBack: back,
                          keyboard: keyboard,
                        )
                      : _EmailStep(
                          key: const ValueKey('email'),
                          flow: flow,
                          onBack: back,
                          keyboard: keyboard,
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// iPhone: a swipe from the left edge goes back, as on a pushed page.
class _EdgeSwipe extends StatelessWidget {
  final VoidCallback onBack;
  final Widget child;
  const _EdgeSwipe({required this.onBack, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!isCupertino(context)) return child;
    var dx = 0.0;
    return Stack(
      children: [
        child,
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: 20,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (_) => dx = 0,
            onHorizontalDragUpdate: (d) => dx += d.delta.dx,
            onHorizontalDragEnd: (d) {
              if (dx > 80 || (d.primaryVelocity ?? 0) > 600) onBack();
            },
          ),
        ),
      ],
    );
  }
}

/// The mockup's colours on the sky, from the Paper look.
class _Ink {
  final Color ink, muted, link, error, accent, field, line, box, note;
  const _Ink._(
    this.ink,
    this.muted,
    this.link,
    this.error,
    this.accent,
    this.field,
    this.line,
    this.box,
    this.note,
  );

  factory _Ink.of(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final paper = dark ? Paper.skyDark : Paper.skyLight;
    return _Ink._(
      paper.ink,
      paper.muted,
      paper.link,
      RaisedPaper.of(context).error,
      AppColour.sky.accent(theme.brightness),
      dark ? const Color(0xB81C1C1E) : const Color(0xC7FFFFFF),
      dark ? const Color(0x20FFFFFF) : const Color(0x243C3C43),
      paper.ink.withValues(alpha: dark ? 0.32 : 0.35),
      paper.pop.withValues(alpha: dark ? 0.6 : 0.4),
    );
  }
}

/// The screen's height under the status bar, which sets Wisp's size and
/// the layout: the same typing or not.
double _tall(BuildContext context) =>
    MediaQuery.sizeOf(context).height - MediaQuery.paddingOf(context).top;

/// Short screens put the title in the back button's row, unless large text
/// needs the room.
bool _oneRow(BuildContext context) =>
    _tall(context) < 770 && MediaQuery.textScalerOf(context).scale(24) <= 29;

/// The page frame both steps share: back, the title, then [top], Wisp in
/// the space left (all scrolling when large text needs it) and [bottom] at
/// the foot. A tap outside the box closes the keyboard.
class _StepPage extends StatelessWidget {
  final VoidCallback onBack;
  final String title;

  /// The box Wisp watches: he talks while it is in use.
  final FocusNode focusNode;

  /// Wisp's word: "Email!" or "Code!".
  final String line;
  final double keyboard;
  final List<Widget> top;
  final List<Widget> bottom;
  const _StepPage({
    required this.onBack,
    required this.title,
    required this.focusNode,
    required this.line,
    required this.keyboard,
    required this.top,
    required this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    final ios = isCupertino(context);
    final one = _oneRow(context);
    final small = _tall(context) < 700;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: focusNode.unfocus,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(24, 4, 24, keyboard > 0 ? 8 : 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 44,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    ios
                        ? GlassIconButton(
                            icon: Icons.chevron_left_rounded,
                            label: 'Back',
                            size: 26,
                            onTap: onBack,
                          )
                        : Transform.translate(
                            offset: const Offset(-14, 0),
                            child: IconButton(
                              tooltip: 'Back',
                              onPressed: onBack,
                              color: _Ink.of(context).ink,
                              icon: const Icon(Icons.arrow_back_rounded),
                            ),
                          ),
                    if (one)
                      Padding(
                        padding: EdgeInsets.only(left: ios ? 46 : 38),
                        child: _Title(title, inRow: true),
                      ),
                  ],
                ),
              ),
              // Large text scrolls; the buttons stay above the keyboard.
              Expanded(
                child: CustomScrollView(
                  clipBehavior: Clip.none,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (one) const SizedBox(height: 8) else _Title(title),
                          ...top,
                        ],
                      ),
                    ),
                    SliverLayoutBuilder(
                      builder: (context, c) => SliverToBoxAdapter(
                        child: _WispSpot(
                          height: math.max(
                            0,
                            c.viewportMainAxisExtent - c.precedingScrollExtent,
                          ),
                          small: small,
                          focusNode: focusNode,
                          line: line,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ...bottom,
            ],
          ),
        ),
      ),
    );
  }
}

/// Wisp in the space under the box: 170 wide (132 on short screens), a
/// touch left of the middle so his body looks centred, the same size and
/// place typing or not. He climbs; while [focusNode] is in use he swings
/// and says [line]. With no room for all of him, he and the bubble hide.
class _WispSpot extends StatelessWidget {
  final double height;
  final bool small;
  final FocusNode focusNode;
  final String line;
  const _WispSpot({
    required this.height,
    required this.small,
    required this.focusNode,
    required this.line,
  });

  /// Room kept to Wisp's right for the bubble.
  static const bubbleRoom = 96.0;

  @override
  Widget build(BuildContext context) {
    final w = small ? 132.0 : 170.0;
    if (height < w * 484 / 776 + 4) return SizedBox(height: height);
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, box) {
          // The bubble's room ends at least 12 from the screen edge (the
          // page has 24 sides), so on narrow screens he moves left.
          final left = math.min(
            box.maxWidth / 2 - 0.55 * w,
            box.maxWidth + 24 - 12 - bubbleRoom - 3 - w,
          );
          return ListenableBuilder(
            listenable: focusNode,
            builder: (context, _) {
              final talk = focusNode.hasFocus;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: left,
                    top: 4,
                    width: w,
                    child: _BranchFade(
                      child: Wisp(
                        talk ? WispClip.swing : WispClip.climb,
                        semanticLabel: null,
                      ),
                    ),
                  ),
                  Positioned(
                    left: left + w + 3,
                    top: small ? 24 : 36,
                    child: _Bubble(line, show: talk),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Wisp's speech bubble: PaperButton's secondary paper, Gaegu Bold 25, its
/// tail pointing left at his mouth. Pops in 120 ms after the box is in use,
/// with a small bounce; fades out when it isn't.
class _Bubble extends StatefulWidget {
  final String text;
  final bool show;
  const _Bubble(this.text, {required this.show});

  @override
  State<_Bubble> createState() => _BubbleState();
}

class _BubbleState extends State<_Bubble> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this);
  late final _scale = CurvedAnimation(
    parent: _c,
    curve: const Cubic(0.34, 1.45, 0.64, 1),
    reverseCurve: Curves.easeIn,
  );
  late final _fade = CurvedAnimation(
    parent: _c,
    curve: const Interval(0, 150 / 280, curve: Curves.easeOut),
    reverseCurve: Curves.easeIn,
  );
  Timer? _wait;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c
      ..duration = GlassMotion.of(context, const Duration(milliseconds: 280))
      ..reverseDuration = GlassMotion.of(
        context,
        const Duration(milliseconds: 160),
      );
    if (widget.show) _go();
  }

  @override
  void didUpdateWidget(_Bubble old) {
    super.didUpdateWidget(old);
    if (old.show != widget.show) _go();
  }

  void _go() {
    _wait?.cancel();
    if (!widget.show) {
      _c.reverse();
      return;
    }
    final wait = GlassMotion.of(context, const Duration(milliseconds: 120));
    if (wait == Duration.zero) {
      _c.forward();
    } else {
      _wait = Timer(wait, _c.forward);
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    _scale.dispose();
    _fade.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) => _c.value == 0
            ? const SizedBox.shrink()
            : Opacity(
                opacity: _fade.value.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 0.6 + 0.4 * _scale.value,
                  alignment: Alignment.centerLeft,
                  origin: const Offset(-10, 0),
                  child: child,
                ),
              ),
        child: CustomPaint(
          painter: _BubblePaper(dark),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 9, 13, 10),
            child: Text(
              widget.text,
              maxLines: 1,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontFamily: 'Gaegu',
                fontSize: 25,
                fontWeight: FontWeight.w700,
                height: 1.1,
                letterSpacing: 0.2,
                wordSpacing: -3,
                color: dark ? const Color(0xFFFFF3E2) : const Color(0xFF513523),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bubble's paper with its tail, its edge and soft shadow.
class _BubblePaper extends CustomPainter {
  final bool dark;
  const _BubblePaper(this.dark);

  @override
  void paint(Canvas canvas, Size size) {
    final dy = size.height / 2 - 6;
    final shape = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(18)),
      )
      ..addPath(
        Path()
          ..moveTo(14, 0)
          ..cubicTo(12, 6, 7, 9, 0, 10)
          ..relativeCubicTo(5, 3, 10, 3, 14, 1)
          ..close(),
        Offset(-11, dy),
      );
    canvas.drawPath(
      shape.shift(const Offset(0, 4)),
      Paint()
        ..color = dark ? const Color(0x99000000) : const Color(0x3314304A)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, dark ? 3.5 : 3),
    );
    canvas.drawPath(
      shape.shift(const Offset(0, 1.5)),
      Paint()..color = dark ? const Color(0xFF1F1F2D) : const Color(0xFFE3DCCB),
    );
    canvas.drawPath(
      shape,
      Paint()..color = dark ? const Color(0xFF48485C) : const Color(0xFFFFFCF4),
    );
  }

  @override
  bool shouldRepaint(_BubblePaper old) => old.dark != dark;
}

/// The page heading: 24, semibold, 10 under the back button, or in its row
/// ([inRow]) on short screens.
class _Title extends StatelessWidget {
  final String text;
  final bool inRow;
  const _Title(this.text, {this.inRow = false});

  @override
  Widget build(BuildContext context) {
    final heading = Semantics(
      header: true,
      child: Text(
        text,
        maxLines: inRow ? 1 : null,
        overflow: inRow ? TextOverflow.ellipsis : null,
        style: TextStyle(
          color: _Ink.of(context).ink,
          fontSize: 24,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
          height: 1.2,
        ),
      ),
    );
    return inRow
        ? heading
        : Padding(
            padding: const EdgeInsets.fromLTRB(0, 10, 0, 8),
            child: heading,
          );
  }
}

TextStyle _sub(_Ink ink) =>
    TextStyle(color: ink.muted, fontSize: 16, height: 1.5, letterSpacing: -0.2);

/// An error under a field, with its round "!"; [ok] is plain news in ink,
/// [busy] shows a spinner instead of the icon.
class _Message extends StatelessWidget {
  final String text;
  final bool ok;
  final bool busy;
  const _Message(this.text, {this.ok = false, this.busy = false});

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final color = ok ? ink.ink : ink.error;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: busy
                  ? SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: color,
                      ),
                    )
                  : Icon(
                      ok ? Icons.check_circle_rounded : Icons.error_rounded,
                      size: 16,
                      color: color,
                    ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: color,
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Everything under the box, in room that is always kept (a two-line
/// message, plus [extra]), so a message never moves Wisp.
class _Under extends StatelessWidget {
  final double extra;
  final List<Widget> children;
  const _Under({this.extra = 0, required this.children});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      minHeight: 10 + MediaQuery.textScalerOf(context).scale(45) + extra,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

String _locked(BuildContext context) =>
    'Locked for 1 hour. Try ${isCupertino(context) ? 'Apple or Google' : 'Google'}.';

void _announce(BuildContext context, String message) => unawaited(
  SemanticsService.sendAnnouncement(
    View.of(context),
    message,
    TextDirection.ltr,
  ),
);

/// Screen A: "What's your email?"
class _EmailStep extends StatefulWidget {
  final EmailFlow flow;
  final VoidCallback onBack;
  final double keyboard;
  const _EmailStep({
    super.key,
    required this.flow,
    required this.onBack,
    required this.keyboard,
  });

  @override
  State<_EmailStep> createState() => _EmailStepState();
}

class _EmailStepState extends State<_EmailStep> {
  late final _email = TextEditingController(text: widget.flow.email);
  final _focus = FocusNode();
  EmailIssue? _said;

  EmailFlow get flow => widget.flow;

  @override
  void initState() {
    super.initState();
    flow.addListener(_changed);
  }

  @override
  void dispose() {
    flow.removeListener(_changed);
    _email.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    // "Type that email" empties the field.
    if (flow.email != _email.text) {
      _email.text = flow.email;
      _focus.requestFocus();
    }
    final issue = flow.issue;
    if (issue != null && issue != _said) {
      _announce(context, _issueText(issue));
    }
    _said = issue;
  }

  String _issueText(EmailIssue issue) =>
      issue == EmailIssue.locked ? _locked(context) : issue.message;

  Future<void> _send() async {
    if (!flow.canSend) return;
    _announce(context, 'Sending code');
    await flow.sendCode();
  }

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final ios = isCupertino(context);
    final issue = flow.issue;
    final sending = flow.sending;
    final retry = issue == EmailIssue.offline || issue == EmailIssue.failed;
    return _StepPage(
      onBack: widget.onBack,
      title: 'What’s your email?',
      focusNode: _focus,
      line: 'Email!',
      keyboard: widget.keyboard,
      top: [
        Text('We’ll send you a 6-digit code.', style: _sub(ink)),
        Padding(
          padding: EdgeInsets.fromLTRB(0, _oneRow(context) ? 14 : 18, 0, 6),
          child: Text(
            'Email',
            style: TextStyle(
              color: ink.ink,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Opacity(
          opacity: sending ? 0.65 : 1,
          child: _Field(
            controller: _email,
            focusNode: _focus,
            hint: 'name@email.com',
            label: 'Email',
            error: issue != null,
            enabled: !sending,
            onChanged: flow.setEmail,
            onSubmitted: (_) => _send(),
          ),
        ),
        _Under(
          extra: ios ? 0 : 44,
          children: [
            if (issue != null) _Message(_issueText(issue)),
            if (flow.notice case final notice?) _Message(notice, ok: true),
            if (flow.relayHint)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'Hidden Apple emails end in\n'
                  'privaterelay.appleid.com or private.icloud.com',
                  style: TextStyle(
                    color: ink.muted,
                    fontSize: 15,
                    height: 1.4,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
            if (!ios)
              Align(
                alignment: Alignment.centerLeft,
                child: Opacity(
                  opacity: sending ? 0.45 : 1,
                  child: _QuietLink(
                    text: 'Joined with Apple? ',
                    link: 'Find your email',
                    onTap: sending
                        ? null
                        : () => showAppleEmailSheet(
                            context,
                            typeIt: () => flow.startOver(hint: true),
                          ),
                  ),
                ),
              ),
          ],
        ),
      ],
      bottom: [
        PaperButton(
          label: retry ? 'Try again' : 'Send code',
          busy: sending,
          onPressed: flow.canSend ? _send : null,
        ),
      ],
    );
  }
}

/// The hanging Wisp's branch fades out at both ends, as in the mockup: the
/// top quarter fades over its outer 9%, the rest shows whole.
class _BranchFade extends StatelessWidget {
  final Widget child;
  const _BranchFade({required this.child});

  static ui.Image? _mask;
  static Size? _maskSize;

  static Shader _shader(Rect bounds) {
    final size = bounds.size;
    if (_maskSize != size || _mask == null) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final top = size.height * 0.245;
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, top),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(size.width, 0),
            const [
              Color(0x00000000),
              Color(0xFF000000),
              Color(0xFF000000),
              Color(0x00000000),
            ],
            const [0, 0.09, 0.91, 1],
          ),
      );
      canvas.drawRect(
        Rect.fromLTWH(0, size.height * 0.21, size.width, size.height * 0.79),
        Paint()..color = const Color(0xFF000000),
      );
      _mask = recorder.endRecording().toImageSync(
        size.width.ceil(),
        size.height.ceil(),
      );
      _maskSize = size;
    }
    return ImageShader(
      _mask!,
      TileMode.clamp,
      TileMode.clamp,
      Matrix4.translationValues(bounds.left, bounds.top, 0).storage,
    );
  }

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: _shader,
    child: child,
  );
}

/// The mockup's field: 60 high, 18 round, 21 semibold; a 2 sky edge while
/// typing, a 2 red one after an error.
class _Field extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final String label;
  final bool error;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  const _Field({
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.label,
    required this.error,
    required this.enabled,
    required this.onChanged,
    required this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    OutlineInputBorder edge(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: c, width: w),
    );
    return Semantics(
      label: label,
      child: SizedBox(
        height: 60,
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          autofocus: true,
          // Locked while sending, keyboard still up (readOnly would close it).
          inputFormatters: [
            TextInputFormatter.withFunction(
              (old, value) => enabled ? value : old,
            ),
          ],
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.send,
          autofillHints: const [AutofillHints.email],
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.none,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          // The keyboard's Send keeps the keyboard up, as the button does.
          onEditingComplete: () {},
          cursorColor: ink.accent,
          cursorWidth: 2,
          cursorHeight: 26,
          style: TextStyle(
            color: ink.ink,
            fontSize: 21,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              color: ink.muted.withValues(alpha: 0.85),
              fontWeight: FontWeight.w600,
            ),
            filled: true,
            fillColor: ink.field,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            border: edge(ink.line),
            enabledBorder: error ? edge(ink.error, 2) : edge(ink.line),
            disabledBorder: edge(ink.line),
            // Locked while sending: the plain edge, keyboard still up.
            focusedBorder: enabled
                ? edge(error ? ink.error : ink.accent, 2)
                : edge(ink.line),
          ),
        ),
      ),
    );
  }
}

/// "Joined with Apple? **Find your email**": muted words, a sky link.
class _QuietLink extends StatelessWidget {
  final String text;
  final String link;
  final VoidCallback? onTap;
  const _QuietLink({required this.text, required this.link, this.onTap});

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: '$text$link',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            child: Text.rich(
              TextSpan(
                text: text,
                children: [
                  TextSpan(
                    text: link,
                    style: TextStyle(
                      color: ink.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              style: TextStyle(
                color: ink.muted,
                fontSize: 16,
                letterSpacing: -0.1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Screen B: "Enter your code".
class _CodeStep extends StatefulWidget {
  final EmailFlow flow;
  final VoidCallback onBack;
  final double keyboard;
  const _CodeStep({
    super.key,
    required this.flow,
    required this.onBack,
    required this.keyboard,
  });

  @override
  State<_CodeStep> createState() => _CodeStepState();
}

class _CodeStepState extends State<_CodeStep> {
  final _code = TextEditingController();
  final _focus = FocusNode();
  late int _clears = widget.flow.clears;
  Timer? _tick;
  List<MailApp> _mail = const [];
  CodeIssue? _said;
  bool _waiting = false;

  EmailFlow get flow => widget.flow;

  @override
  void initState() {
    super.initState();
    flow.addListener(_changed);
    _code.addListener(() => setState(() {}));
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _second());
    _waiting = flow.resendWait > Duration.zero;
    _sending = flow.resending;
    unawaited(_findMail());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // The email box keeps focus while it slides away, so autofocus alone
      // would leave the keyboard down.
      _focus.requestFocus();
      if (!_sending) _announceSent();
    });
  }

  /// Linking sends the first code with the screen up.
  bool _sending = false;

  void _announceSent() => _announce(
    context,
    'Code sent. You can send a new code in '
    '${flow.resendWait.inSeconds} seconds.',
  );

  Future<void> _findMail() async {
    final found = await MailApps.current.find();
    if (mounted) setState(() => _mail = found);
  }

  @override
  void dispose() {
    _tick?.cancel();
    flow.removeListener(_changed);
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _second() {
    final waiting = flow.resendWait > Duration.zero;
    if (_waiting && !waiting) _announce(context, 'You can send a new code.');
    _waiting = waiting;
    setState(() {});
  }

  void _changed() {
    if (_sending && !flow.resending) {
      _sending = false;
      if (flow.codeIssue == null) _announceSent();
    }
    if (flow.clears != _clears) {
      _clears = flow.clears;
      _code.clear();
    }
    // A dead code, or no answer (the digits stay for Check code again):
    // the keyboard goes away.
    if (_dead || flow.canRecheck) _focus.unfocus();
    final issue = flow.codeIssue;
    if (issue != null && issue != _said) _announce(context, _issueText(issue));
    if (flow.newCode) {
      _waiting = true;
      _focus.requestFocus();
    }
    _said = issue;
  }

  String _issueText(CodeIssue issue) =>
      issue == CodeIssue.locked ? _locked(context) : issue.message;

  /// The code can't be used: send a new one (or wait out a lock).
  bool get _dead => switch (flow.codeIssue) {
    CodeIssue.expired || CodeIssue.tooManyTries || CodeIssue.locked => true,
    _ => false,
  };

  void _typed(String text) {
    if (text.length == 6) unawaited(flow.check(text));
  }

  Future<void> _openMail() async {
    final apps = _mail;
    if (apps.length == 1) {
      await MailApps.current.open(apps.first);
      return;
    }
    if (!mounted) return;
    await showMailAppSheet(context, apps);
  }

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final issue = flow.codeIssue;
    final checking = flow.checking;
    final dead = _dead;
    final locked = issue == CodeIssue.locked;
    final linking = flow.linking;
    final unsent = flow.unsent;
    final action = switch (issue) {
      _ when unsent && issue != null && !locked => 'Send code',
      CodeIssue.expired || CodeIssue.tooManyTries => 'Send a new code',
      CodeIssue.offline || CodeIssue.failed => 'Check code again',
      _ => null,
    };
    final wait = flow.resendWait;
    final bold = TextStyle(
      color: ink.ink,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final foot = TextStyle(color: ink.muted, fontSize: 16, height: 1.4);
    Widget? resend;
    if (!dead && !flow.resendBlocked && !(unsent && !flow.resending)) {
      if (flow.resending) {
        resend = Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox.square(
              dimension: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: ink.muted,
              ),
            ),
            const SizedBox(width: 8),
            Text('Sending…', style: foot),
          ],
        );
      } else if (wait > Duration.zero) {
        final s = (wait.inMilliseconds / 1000).ceil();
        resend = ExcludeSemantics(
          child: Text.rich(
            TextSpan(
              text: 'Send a new code in ',
              children: [
                TextSpan(
                  text: '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}',
                  style: bold,
                ),
              ],
            ),
            style: foot,
            textAlign: TextAlign.center,
          ),
        );
      } else {
        resend = Center(
          child: Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: flow.resend,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 22),
                child: Text(
                  'Send a new code',
                  style: foot.copyWith(
                    color: ink.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        );
      }
    }
    // Short of room while typing: the spam line waits for the keyboard to
    // close.
    final hush = _tall(context) - widget.keyboard < 500;
    return _StepPage(
      onBack: widget.onBack,
      title: linking == null
          ? 'Enter your code'
          : 'Link $linking to your account',
      focusNode: _focus,
      line: 'Code!',
      keyboard: widget.keyboard,
      top: [
        if (linking != null)
          Text.rich(
            TextSpan(
              text: 'We sent a code to ',
              children: [
                TextSpan(text: flow.email, style: bold),
                const TextSpan(text: '.'),
              ],
            ),
            style: _sub(ink),
          )
        else
          Text.rich(
            TextSpan(
              text: 'We sent it to ',
              children: [
                TextSpan(text: flow.sentTo, style: bold),
                const TextSpan(text: '. '),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: Semantics(
                    button: true,
                    label: 'Change email',
                    excludeSemantics: true,
                    child: GestureDetector(
                      onTap: checking ? null : flow.changeEmail,
                      child: Text(
                        'Change',
                        style: _sub(ink).copyWith(
                          color: ink.link,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                          decorationColor: ink.link,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            style: _sub(ink),
          ),
        SizedBox(height: _oneRow(context) ? 14 : 20),
        _CodeBoxes(
          controller: _code,
          focusNode: _focus,
          bad: issue == CodeIssue.wrong,
          locked: checking,
          dead: dead,
          onChanged: _typed,
        ),
        _Under(
          children: [
            if (checking)
              const _Message('Checking…', ok: true, busy: true)
            else if (issue != null)
              _Message(_issueText(issue))
            else if (flow.newCode)
              const _Message('New code sent.', ok: true),
          ],
        ),
      ],
      bottom: [
        if (action != null) ...[
          PaperButton(
            label: action,
            busy: action == 'Check code again' ? checking : flow.resending,
            onPressed: locked
                ? null
                : switch (action) {
                    'Send code' => flow.sendLinkCode,
                    'Send a new code' => flow.resend,
                    _ => () => flow.check(_code.text),
                  },
          ),
          const SizedBox(height: 16),
        ],
        if (_mail.isNotEmpty)
          PaperButton(
            label: 'Open email app',
            kind: PaperButtonKind.secondary,
            icon: Icons.mail_outline,
            onPressed: _openMail,
          ),
        if (!hush)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'No email? Check your spam folder.',
              style: foot,
              textAlign: TextAlign.center,
            ),
          ),
        if (resend != null)
          Padding(
            padding: EdgeInsets.only(top: hush ? 10 : 6),
            child: resend,
          ),
      ],
    );
  }
}

/// Six boxes, 3 + 3, over one hidden field called "6-digit code", so
/// autofill and paste work. Paste keeps only the digits.
class _CodeBoxes extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool bad;
  final bool locked;
  final bool dead;
  final ValueChanged<String> onChanged;
  const _CodeBoxes({
    required this.controller,
    required this.focusNode,
    required this.bad,
    required this.locked,
    required this.dead,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final text = controller.text;
    return SizedBox(
      height: 60,
      child: Stack(
        children: [
          ListenableBuilder(
            listenable: focusNode,
            builder: (context, _) {
              final on = focusNode.hasFocus && !locked && !dead
                  ? text.length.clamp(0, 5)
                  : -1;
              return ExcludeSemantics(
                child: Row(
                  children: [
                    for (var i = 0; i < 6; i++) ...[
                      if (i > 0) SizedBox(width: i == 3 ? 19 : 7),
                      Expanded(
                        child: Opacity(
                          opacity: dead ? 0.4 : (locked ? 0.65 : 1),
                          child: _Box(
                            digit: i < text.length ? text[i] : null,
                            on: i == on,
                            bad: bad,
                            ink: ink,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          Positioned.fill(
            child: Semantics(
              label: '6-digit code',
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                autofocus: true,
                // Locked while checking, keyboard still up; a dead code
                // closes it.
                readOnly: dead,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  TextInputFormatter.withFunction(
                    (old, value) => locked ? old : value,
                  ),
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                onChanged: onChanged,
                showCursor: false,
                cursorColor: Colors.transparent,
                style: const TextStyle(color: Colors.transparent, fontSize: 1),
                // Invisible: the boxes beside it draw the code.
                decoration: const InputDecoration(
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  counterText: '',
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Box extends StatelessWidget {
  final String? digit;
  final bool on;
  final bool bad;
  final _Ink ink;
  const _Box({
    required this.digit,
    required this.on,
    required this.bad,
    required this.ink,
  });

  @override
  Widget build(BuildContext context) {
    final edge = bad
        ? BorderSide(color: ink.error, width: on ? 2.5 : 1.5)
        : on
        ? BorderSide(color: ink.accent, width: 2)
        : BorderSide(color: ink.box);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ink.field,
        borderRadius: BorderRadius.circular(14),
        border: Border.fromBorderSide(edge),
      ),
      child: Center(
        child: digit != null
            ? Text(
                digit!,
                style: TextStyle(
                  color: ink.ink,
                  fontSize: 27,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              )
            : on
            ? Container(
                width: 2,
                height: 26,
                decoration: BoxDecoration(
                  color: ink.accent,
                  borderRadius: BorderRadius.circular(1),
                ),
              )
            : null,
      ),
    );
  }
}
