import 'dart:async';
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: flow,
      builder: (context, _) {
        final code = flow.step == EmailStep.code;
        void back() => code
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
                        )
                      : _EmailStep(
                          key: const ValueKey('email'),
                          flow: flow,
                          onBack: back,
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

/// The page frame both steps share: back, Wisp, then [top] (scrolling when
/// large text needs it) and [bottom] at the foot.
class _StepPage extends StatelessWidget {
  final VoidCallback onBack;
  final Widget wisp;
  final List<Widget> top;
  final List<Widget> bottom;
  const _StepPage({
    required this.onBack,
    required this.wisp,
    required this.top,
    required this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    final ios = isCupertino(context);
    return SafeArea(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 44,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ios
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
                  ),
                ),
                // Large text scrolls; the buttons stay above the keyboard.
                Expanded(
                  child: SingleChildScrollView(
                    clipBehavior: Clip.none,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: top,
                    ),
                  ),
                ),
                ...bottom,
              ],
            ),
          ),
          wisp,
        ],
      ),
    );
  }
}

/// The page heading: 24, semibold, 42 under the back button.
class _Title extends StatelessWidget {
  final String text;
  const _Title(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 42, 0, 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: TextStyle(
          color: _Ink.of(context).ink,
          fontSize: 24,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
          height: 1.2,
        ),
      ),
    ),
  );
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
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: color,
                      ),
                    )
                  : Icon(
                      ok ? Icons.check_circle_rounded : Icons.error_rounded,
                      size: 18,
                      color: color,
                    ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: color,
                  fontSize: 16,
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

String _locked(BuildContext context) =>
    'Email sign-in is locked for 1 hour. You can go back and use '
    '${isCupertino(context) ? 'Apple or Google' : 'Google'}.';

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
  const _EmailStep({super.key, required this.flow, required this.onBack});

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
      wisp: const Positioned(
        right: 24,
        top: 51,
        width: 126,
        child: _BranchFade(child: Wisp(WispClip.swing, semanticLabel: null)),
      ),
      top: [
        const _Title('What’s your email?'),
        Text('We’ll send you a 6-digit code.', style: _sub(ink)),
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 18, 0, 6),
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
        Rect.fromLTWH(0, size.height * 0.24, size.width, size.height * 0.76),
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
  const _CodeStep({super.key, required this.flow, required this.onBack});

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
    unawaited(_findMail());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _announce(
        context,
        'Code sent. You can send a new code in '
        '${flow.resendWait.inSeconds} seconds.',
      );
    });
  }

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

  String _issueText(CodeIssue issue) => switch (issue) {
    CodeIssue.wrong =>
      '${_spaced(flow.wrongCode ?? '')} isn’t right. '
          'Check the email and type it again.',
    CodeIssue.locked => _locked(context),
    _ => issue.message,
  };

  static String _spaced(String code) =>
      code.length == 6 ? '${code.substring(0, 3)} ${code.substring(3)}' : code;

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
    final action = switch (issue) {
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
    if (!dead && !flow.resendBlocked) {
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
    return _StepPage(
      onBack: widget.onBack,
      wisp: const Positioned(
        right: -10,
        top: 33.5,
        width: 162,
        child: Wisp(WispClip.lookAround, semanticLabel: null),
      ),
      top: [
        const _Title('Enter your code'),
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
        const SizedBox(height: 20),
        _CodeBoxes(
          controller: _code,
          focusNode: _focus,
          bad: issue == CodeIssue.wrong,
          locked: checking,
          dead: dead,
          onChanged: _typed,
        ),
        if (checking)
          const _Message('Checking…', ok: true, busy: true)
        else if (issue != null)
          _Message(_issueText(issue))
        else if (flow.newCode)
          const _Message('New code sent. Use the newest email.', ok: true),
      ],
      bottom: [
        if (action != null) ...[
          PaperButton(
            label: action,
            busy: action == 'Send a new code' ? flow.resending : checking,
            onPressed: locked
                ? null
                : action == 'Send a new code'
                ? flow.resend
                : () => flow.check(_code.text),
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
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Text(
            'No email? Check your spam folder.',
            style: foot,
            textAlign: TextAlign.center,
          ),
        ),
        if (resend != null)
          Padding(padding: const EdgeInsets.only(top: 6), child: resend),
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
