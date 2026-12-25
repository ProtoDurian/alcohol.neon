import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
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
import 'wisp_tree.dart';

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
              // The keyboard slides over the tree; the form stays put.
              resizeToAvoidBottomInset: false,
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
      // The box's outline: ink at 70%, 40% in dark.
      paper.ink.withValues(alpha: dark ? 0.4 : 0.7),
      paper.ink.withValues(alpha: dark ? 0.4 : 0.7),
      paper.pop.withValues(alpha: dark ? 0.6 : 0.4),
    );
  }
}

/// Large text: Wisp hides and the red line shows.
bool _largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 14;

/// Each keyboard's height (letters, or the number pad) once it has settled
/// open. Wisp and his branch are placed for it, so they stay put while the
/// keyboard slides. Before it ever opens: 40% of the screen for letters,
/// 34% for numbers.
final _keyboardSeen = <bool, double>{};

/// What Wisp does on a step: hang from the branch (while the box is in use
/// or an error shows), with [clip], saying [word]; [error] when the word is
/// an error.
typedef _WispPlan = ({
  bool hang,
  WispClip clip,
  bool error,
  String? word,
  bool cheer,
});

/// The page frame both steps share (look C3 with branch D and size S2): the
/// tree scene at the back, the back button, then the form, 56 below the
/// status bar with 24 at each side. The form doesn't move when the keyboard
/// opens; large text scrolls it. Wisp hangs at 60% of his C3 size (when his
/// branch sat [gap] under the form), in the middle of the free sky. A tap
/// outside the box closes the keyboard.
class _StepPage extends StatefulWidget {
  final VoidCallback onBack;
  final FocusNode focusNode;
  final double keyboard;
  final double gap;

  /// The box opens the number pad.
  final bool numberPad;
  final _WispPlan wisp;

  /// The form, title first. [wispShown] false: Wisp is hidden, so errors
  /// show as today's red line.
  final List<Widget> Function(bool wispShown) form;
  const _StepPage({
    required this.onBack,
    required this.focusNode,
    required this.keyboard,
    required this.gap,
    required this.numberPad,
    required this.wisp,
    required this.form,
  });

  @override
  State<_StepPage> createState() => _StepPageState();
}

class _StepPageState extends State<_StepPage> {
  double _formHeight = 0;
  double _lastKeyboard = 0;

  @override
  Widget build(BuildContext context) {
    final ios = isCupertino(context);
    final screen = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top;
    final keyboard = widget.keyboard;
    final pad = widget.numberPad;
    if (keyboard > 0 && keyboard == _lastKeyboard) {
      _keyboardSeen[pad] = keyboard;
    } else if (keyboard > 0) {
      // Still sliding: look again next frame, to catch where it stops.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
    _lastKeyboard = keyboard;
    final formTop = top + 56;
    final formBottom = formTop + _formHeight;
    final keyboardTop =
        screen.height -
        (_keyboardSeen[pad] ?? screen.height * (pad ? .34 : .4));
    // Size S2: 60% of his C3 size, which hung [gap] under the form.
    final hangWidth =
        .6 *
        WispTree.hangWidthFor(
          screen.width,
          keyboardTop,
          formBottom + widget.gap,
        );
    // The free sky between the form and the keyboard splits 45% above him
    // and 55% below.
    final led =
        formBottom +
        .45 *
            math.max(
              0.0,
              keyboardTop - formBottom - WispTree.hangHeight * hangWidth,
            );
    final plan = widget.wisp;
    final hidden =
        _largeText(context) ||
        _formHeight == 0 ||
        (plan.hang && hangWidth < WispTree.minWidth);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.focusNode.unfocus,
      child: Stack(
        children: [
          Positioned.fill(
            child: WispTree(
              led: led,
              hang: plan.hang,
              clip: plan.clip,
              error: plan.error,
              word: hidden ? null : plan.word,
              cheer: plan.cheer,
              hangWidth: hangWidth,
              hidden: hidden,
              keyboard: keyboard,
            ),
          ),
          Positioned(
            top: top + 4,
            left: ios ? 16 : 8,
            child: ios
                ? GlassIconButton(
                    icon: Icons.chevron_left_rounded,
                    label: 'Back',
                    size: 26,
                    dimension: 44,
                    onTap: widget.onBack,
                  )
                : IconButton(
                    tooltip: 'Back',
                    onPressed: widget.onBack,
                    color: _Ink.of(context).ink,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
          ),
          Positioned(
            top: formTop,
            left: 0,
            right: 0,
            bottom: keyboard,
            child: SingleChildScrollView(
              clipBehavior: Clip.none,
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: _Measured(
                onHeight: (h) {
                  if (h != _formHeight) setState(() => _formHeight = h);
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: widget.form(!hidden),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Reports its child's height after each layout.
class _Measured extends SingleChildRenderObjectWidget {
  final ValueChanged<double> onHeight;
  const _Measured({required this.onHeight, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasured(onHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasured r) =>
      r.onHeight = onHeight;
}

class _RenderMeasured extends RenderProxyBox {
  ValueChanged<double> onHeight;
  double? _told;
  _RenderMeasured(this.onHeight);

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (h != _told) {
      _told = h;
      SchedulerBinding.instance.addPostFrameCallback((_) => onHeight(h));
    }
  }
}

/// The page heading: 24, semibold.
class _Title extends StatelessWidget {
  final String text;
  const _Title(this.text);

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: TextStyle(
        color: _Ink.of(context).ink,
        fontSize: 24,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
        height: 29 / 24,
      ),
    ),
  );
}

/// What Wisp says for an error: always 1 short line, with a straight
/// apostrophe for his handwriting.
String _emailWord(EmailIssue issue) => switch (issue) {
  EmailIssue.invalid => 'Check that email?',
  EmailIssue.offline => "You're offline.",
  EmailIssue.failed => "It didn't send.",
  EmailIssue.tooMany => 'Wait 10 minutes.',
  EmailIssue.locked => 'Locked 1 hour.',
};

String _codeWord(CodeIssue issue, {required bool unsent}) => switch (issue) {
  CodeIssue.wrong => 'Wrong code.',
  CodeIssue.expired => 'Code ran out.',
  CodeIssue.tooManyTries => 'Too many tries.',
  CodeIssue.locked => 'Locked 1 hour.',
  CodeIssue.offline => "You're offline.",
  CodeIssue.failed => unsent ? "It didn't send." : "That didn't work.",
  CodeIssue.tooManySent => 'Wait 10 minutes.',
};

/// Read out by screen readers in place of Wisp's short line: today's full
/// error, as hidden live text by the box.
class _HeardError extends StatelessWidget {
  final String? text;
  const _HeardError(this.text);

  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Semantics(
          liveRegion: true,
          label: text,
          child: const SizedBox(width: double.infinity, height: 0),
        );
}

TextStyle _sub(_Ink ink) =>
    TextStyle(color: ink.muted, fontSize: 16, height: 1.5, letterSpacing: -0.2);

/// A line under the box: an error with its round "!", [ok] plain news in
/// ink, [busy] a spinner instead of the icon, or a quiet [hint] in muted
/// text with no icon.
class _Message extends StatelessWidget {
  final String text;
  final bool ok;
  final bool busy;
  final bool hint;
  const _Message(
    this.text, {
    this.ok = false,
    this.busy = false,
    this.hint = false,
  });

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final small = WispTree.small(MediaQuery.sizeOf(context));
    final color = hint ? ink.muted : (ok || busy ? ink.ink : ink.error);
    final text = Text(
      this.text,
      style: TextStyle(
        color: color,
        fontSize: hint ? 16 : 15,
        height: 22 / (hint ? 16 : 15),
        fontWeight: hint ? FontWeight.w400 : FontWeight.w600,
      ),
    );
    return Padding(
      padding: EdgeInsets.only(top: small ? 8 : 10),
      child: Semantics(
        liveRegion: !hint,
        child: hint
            ? text
            : Row(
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
                            ok
                                ? Icons.check_circle_rounded
                                : Icons.error_rounded,
                            size: 18,
                            color: color,
                          ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: text),
                ],
              ),
      ),
    );
  }
}

/// The line under the box, in room that is always kept (2 lines), so a
/// message never moves the branch.
class _Under extends StatelessWidget {
  final List<Widget> children;
  const _Under({required this.children});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      minHeight:
          (WispTree.small(MediaQuery.sizeOf(context)) ? 8 : 10) +
          MediaQuery.textScalerOf(context).scale(44),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

String _locked(BuildContext context) =>
    'Locked for 1 hour. Try ${isCupertino(context) ? 'Apple or Google' : 'Google'}.';

/// The quiet hint under the box while Wisp says "Locked 1 hour."
String _lockedHint(BuildContext context) =>
    'Try ${isCupertino(context) ? 'Apple or Google' : 'Google'} instead.';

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
    // He hangs while the box is in use.
    _focus.addListener(_refocused);
  }

  void _refocused() => setState(() {});

  @override
  void dispose() {
    flow.removeListener(_changed);
    _focus.removeListener(_refocused);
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
    final small = WispTree.small(MediaQuery.sizeOf(context));
    final issue = flow.issue;
    final sending = flow.sending;
    final retry = issue == EmailIssue.offline || issue == EmailIssue.failed;
    final hang = _focus.hasFocus || sending || issue != null;
    return _StepPage(
      onBack: widget.onBack,
      focusNode: _focus,
      keyboard: widget.keyboard,
      gap: small ? 8 : (ios ? 24 : 14),
      numberPad: false,
      wisp: (
        hang: hang,
        clip: WispClip.swing,
        error: issue != null,
        word: issue != null ? _emailWord(issue) : (hang ? 'Email!' : null),
        cheer: false,
      ),
      form: (wispShown) => [
        const _Title('What’s your email?'),
        Padding(
          padding: EdgeInsets.only(top: small ? 10 : 12, bottom: 6),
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
          children: [
            if (sending)
              const _Message('Sending your code', busy: true)
            else if (issue != null && !wispShown)
              _Message(_issueText(issue))
            else if (issue == EmailIssue.locked)
              _Message(_lockedHint(context), hint: true)
            else
              const _Message('We’ll send you a 6-digit code.', hint: true),
            if (issue != null && wispShown) _HeardError(_issueText(issue)),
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
          ],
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
        SizedBox(height: small ? 10 : 14),
        PaperButton(
          label: retry ? 'Try again' : 'Send code',
          busy: sending,
          offInk: ink.ink,
          onPressed: flow.canSend ? _send : null,
        ),
      ],
    );
  }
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
        height: WispTree.small(MediaQuery.sizeOf(context)) ? 56 : 60,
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
            hintStyle: TextStyle(color: ink.muted, fontWeight: FontWeight.w600),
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
    // He hangs while the box is in use.
    _focus.addListener(() => setState(() {}));
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _second());
    _waiting = flow.resendWait > Duration.zero;
    _sending = flow.resending;
    unawaited(_findMail());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // The email box keeps focus while it slides away, so autofocus alone
      // would leave the keyboard down. Not when linking's first code
      // already failed: then the keyboard stays closed.
      if (!_dead && !flow.canRecheck) _focus.requestFocus();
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

  String _issueText(CodeIssue issue) => switch (issue) {
    CodeIssue.locked => _locked(context),
    // Linking's first code didn't go.
    CodeIssue.failed when flow.unsent => 'Couldn’t send the code. Try again.',
    _ => issue.message,
  };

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
    final small = WispTree.small(MediaQuery.sizeOf(context));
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
    final hang = _focus.hasFocus || issue != null;
    // The spam line waits for the keyboard to close.
    final keyboardUp = widget.keyboard > 0;
    final email = linking == null ? flow.sentTo : flow.email;
    return _StepPage(
      onBack: widget.onBack,
      focusNode: _focus,
      keyboard: widget.keyboard,
      gap: small ? -2 : 0,
      numberPad: true,
      wisp: (
        hang: hang,
        // Code or linking: he naps; any error wakes him up to swing.
        clip: issue != null ? WispClip.swing : WispClip.hangNap,
        error: issue != null,
        word: issue != null
            ? _codeWord(issue, unsent: unsent)
            : (hang ? 'Code!' : null),
        cheer: checking && flow.signedIn,
      ),
      form: (wispShown) => [
        _Title(
          linking == null ? 'Enter your code' : 'Link $linking to your account',
        ),
        Padding(
          padding: EdgeInsets.only(top: small ? 0 : 2),
          child: linking != null
              ? Text.rich(
                  TextSpan(
                    // Before a code went, it isn't sent yet.
                    text: unsent
                        ? 'We’ll send a code to '
                        : 'We sent a code to ',
                    children: [
                      TextSpan(text: email, style: bold),
                      const TextSpan(text: '.'),
                    ],
                  ),
                  style: _sub(ink),
                )
              : Text.rich(
                  TextSpan(
                    text: 'We sent it to ',
                    children: [
                      TextSpan(text: email, style: bold),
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
        ),
        SizedBox(height: small ? 8 : 12),
        _CodeBoxes(
          controller: _code,
          focusNode: _focus,
          // Every error outlines the boxes in red, except too many codes:
          // the last code still works.
          bad: issue != null && issue != CodeIssue.tooManySent,
          locked: checking,
          dead: dead,
          autofocus: !dead && !flow.canRecheck,
          onChanged: _typed,
        ),
        _Under(
          children: [
            if (checking)
              const _Message('Checking…', busy: true)
            else if (issue != null && !wispShown)
              _Message(_issueText(issue))
            else if (locked)
              _Message(_lockedHint(context), hint: true)
            else if (issue != null)
              const SizedBox.shrink()
            else if (flow.newCode)
              const _Message('New code sent.', ok: true)
            else if (flow.sentTo != null)
              const _Message('Code sent.', ok: true),
            if (issue != null && wispShown) _HeardError(_issueText(issue)),
          ],
        ),
        if (action != null) ...[
          SizedBox(height: small ? 10 : 14),
          PaperButton(
            label: action,
            busy: action == 'Check code again' ? checking : flow.resending,
            offInk: ink.ink,
            onPressed: locked
                ? null
                : switch (action) {
                    'Send code' => flow.sendLinkCode,
                    'Send a new code' => flow.resend,
                    _ => () => flow.check(_code.text),
                  },
          ),
        ],
        if (_mail.isNotEmpty) ...[
          SizedBox(
            height: action != null ? (small ? 12 : 16) : (small ? 8 : 12),
          ),
          PaperButton(
            label: 'Open email app',
            kind: PaperButtonKind.secondary,
            icon: Icons.mail_outline,
            onPressed: _openMail,
          ),
        ],
        if (!keyboardUp)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: SizedBox(
              height: 24,
              child: Text(
                'No email? Check your spam folder.',
                style: foot,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        if (resend != null)
          SizedBox(
            height: small ? 37 : 44,
            child: Center(child: resend),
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
  final bool autofocus;
  final ValueChanged<String> onChanged;
  const _CodeBoxes({
    required this.controller,
    required this.focusNode,
    required this.bad,
    required this.locked,
    required this.dead,
    required this.autofocus,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final ink = _Ink.of(context);
    final text = controller.text;
    return SizedBox(
      height: WispTree.small(MediaQuery.sizeOf(context)) ? 54 : 60,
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
                          opacity: locked ? 0.65 : 1,
                          child: _Box(
                            digit: i < text.length ? text[i] : null,
                            on: i == on,
                            bad: bad,
                            dead: dead,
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
                autofocus: autofocus,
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

  /// The code can't be used: the paper fades, the outline stays.
  final bool dead;
  final _Ink ink;
  const _Box({
    required this.digit,
    required this.on,
    required this.bad,
    required this.dead,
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
        color: dead ? ink.field.withValues(alpha: ink.field.a * .4) : ink.field,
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
