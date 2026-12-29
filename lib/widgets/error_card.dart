import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../auth/auth_service.dart';
import '../config/app_config.dart';
import '../config/landscape.dart';
import '../core/error_log.dart';
import '../core/error_words.dart';
import '../core/problem.dart';
import '../features/dashboard/owed_view.dart';
import '../features/nfc/tag_scanner.dart';
import '../features/quest/quest_scaffold.dart';
import '../features/quest/quest_style.dart';
import '../features/subscription/subscription_view.dart';

/// One error card, with Wisp (option A of the error cards spec): what went
/// wrong in plain words, one button that fixes it, and on pichu a Details box
/// for support. Never shows the server's own words.
///
/// Sizes: [ErrorCard] sits in the page by the thing that failed,
/// [ErrorPage] fills a page that couldn't load, [showErrorSheet] asks the
/// person to choose, [showErrorToast] is for a quick thing with nothing to
/// fix.
class ErrorCard extends StatefulWidget {
  final Problem problem;

  /// What the screen was doing: "tick Run", "save Run".
  final String? doing;

  /// What the screen is about: "habit", "quest".
  final String? thing;

  /// The habit's name, for "Run is already ticked".
  final String? name;

  /// Where it shows, for the log: "habit_editor".
  final String screen;

  /// Try again. Without it a card that would say Try again says OK.
  final VoidCallback? onRetry;

  /// Closes the card (the X, OK, Not now).
  final VoidCallback? onDismiss;

  /// The screen's own handlers, for Fix it, Choose another, Scan again,
  /// Tick by hand and the like, or to replace the card's own.
  final Map<ErrorAction, VoidCallback> actions;

  /// The main button's words, when the screen knows better ("Go to Today").
  final String? actionLabel;

  const ErrorCard({
    super.key,
    required this.problem,
    required this.screen,
    this.doing,
    this.thing,
    this.name,
    this.onRetry,
    this.onDismiss,
    this.actions = const {},
    this.actionLabel,
  });

  @override
  State<ErrorCard> createState() => _ErrorCardState();
}

class _ErrorCardState extends State<ErrorCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final args = _Args(
      widget.problem,
      doing: widget.doing,
      thing: widget.thing,
      name: widget.name,
      onRetry: widget.onRetry,
      onDismiss: widget.onDismiss,
      actions: widget.actions,
      actionLabel: widget.actionLabel,
    );
    final w = _words(args);
    _shown(widget.problem, widget.screen, 'inline');
    if (w.silent) return const SizedBox.shrink();
    final buttons = _Buttons.of(context, w, args);
    return Semantics(
      container: true,
      liveRegion: true,
      child: QuestCard(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _Face(w.scenario, size: 56),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: widget.onDismiss != null ? 24 : 0,
                        ),
                        child: _Words(w, k, big: false),
                      ),
                    ),
                  ],
                ),
                if (_open) _Details(widget.problem, w),
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (buttons.main != null)
                      Expanded(
                        child: QuestButton(
                          buttons.mainLabel!,
                          secondary: true,
                          onPressed: buttons.main,
                        ),
                      ),
                    // In the page there is room for one button: a second
                    // choice (Not now, Get help) needs a sheet or a page.
                    if (ErrorDetails.shown)
                      _DetailsLink(
                        open: _open,
                        onTap: () => setState(() => _open = !_open),
                      ),
                  ],
                ),
              ],
            ),
            if (widget.onDismiss != null)
              Positioned(
                right: -14,
                top: -14,
                child: IconButton(
                  tooltip: 'Close',
                  onPressed: widget.onDismiss,
                  icon: Icon(Icons.close_rounded, color: k.muted, size: 22),
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A page that couldn't load: Wisp over a card, the button under the words.
class ErrorPage extends StatefulWidget {
  final Problem problem;
  final String screen;
  final String? doing;
  final String? thing;

  /// The habit's name, for "Run is already ticked".
  final String? name;
  final VoidCallback? onRetry;
  final Map<ErrorAction, VoidCallback> actions;
  final String? actionLabel;

  const ErrorPage({
    super.key,
    required this.problem,
    required this.screen,
    this.doing,
    this.thing,
    this.name,
    this.onRetry,
    this.actions = const {},
    this.actionLabel,
  });

  @override
  State<ErrorPage> createState() => _ErrorPageState();
}

class _ErrorPageState extends State<ErrorPage> {
  bool _open = false;

  /// Wisp's height over the card, per pose (the spec's full pages).
  static double _height(ErrorScenario s) => switch (s) {
    ErrorScenario.down => 132,
    ErrorScenario.unknown || ErrorScenario.fix => 150,
    _ => 200,
  };

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final args = _Args(
      widget.problem,
      doing: widget.doing,
      thing: widget.thing,
      name: widget.name,
      onRetry: widget.onRetry,
      actions: widget.actions,
      actionLabel: widget.actionLabel,
    );
    final w = _words(args);
    if (w.silent) return const SizedBox.shrink();
    _shown(widget.problem, widget.screen, 'full');
    final buttons = _Buttons.of(context, w, args);
    final nap = w.scenario == ErrorScenario.down;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.translate(
                offset: Offset(0, nap ? 20 : 14),
                child: Image.asset(
                  ErrorWords.pose(w.scenario),
                  height: _height(w.scenario),
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomCenter,
                  excludeFromSemantics: true,
                ),
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 30, 20, 10),
                decoration: BoxDecoration(
                  color: k.glass,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: k.shadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Words(w, k, big: true),
                    if (_open) ...[
                      const SizedBox(height: 4),
                      _Details(widget.problem, w),
                    ],
                    const SizedBox(height: 20),
                    if (buttons.main != null)
                      QuestButton(buttons.mainLabel!, onPressed: buttons.main),
                    if (buttons.second != null) ...[
                      const SizedBox(height: 6),
                      Center(
                        child: _Link(buttons.secondLabel!, buttons.second!),
                      ),
                    ],
                    if (ErrorDetails.shown)
                      Center(
                        child: _DetailsLink(
                          open: _open,
                          onTap: () => setState(() => _open = !_open),
                        ),
                      )
                    else
                      const SizedBox(height: 10),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A sheet for an error the person must choose about: Change card or Not
/// now. Resolves when it closes.
Future<void> showErrorSheet(
  BuildContext context,
  Problem problem, {
  required String screen,
  String? doing,
  String? thing,
  VoidCallback? onRetry,
  Map<ErrorAction, VoidCallback> actions = const {},
  String? actionLabel,
}) {
  final args = _Args(
    problem,
    doing: doing,
    thing: thing,
    onRetry: onRetry,
    onDismiss: () {},
    actions: actions,
    actionLabel: actionLabel,
  );
  final w = _words(args);
  _shown(problem, screen, 'sheet');
  if (w.silent) return Future.value();
  final k = QuestInk.of(context);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: k.glass,
    showDragHandle: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheet) => _ErrorSheet(problem: problem, words: w, args: args),
  );
}

class _ErrorSheet extends StatefulWidget {
  final Problem problem;
  final ErrorWords words;
  final _Args args;
  const _ErrorSheet({
    required this.problem,
    required this.words,
    required this.args,
  });

  @override
  State<_ErrorSheet> createState() => _ErrorSheetState();
}

class _ErrorSheetState extends State<_ErrorSheet> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final w = widget.words;
    // Every button closes the sheet first, then does its thing.
    final nav = Navigator.of(context);
    VoidCallback closing(VoidCallback f) => () {
      nav.pop();
      f();
    };
    final b = _Buttons.of(context, w, widget.args);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Image.asset(
                ErrorWords.pose(w.scenario),
                height: 150,
                fit: BoxFit.contain,
                alignment: Alignment.bottomCenter,
                excludeFromSemantics: true,
              ),
              const SizedBox(height: 12),
              _Words(w, k, big: true),
              if (_open) _Details(widget.problem, w),
              const SizedBox(height: 20),
              if (b.main != null)
                QuestButton(b.mainLabel!, onPressed: closing(b.main!)),
              if (b.second != null) ...[
                const SizedBox(height: 12),
                QuestButton(
                  b.secondLabel!,
                  secondary: true,
                  onPressed: closing(b.second!),
                ),
              ],
              if (ErrorDetails.shown)
                Center(
                  child: _DetailsLink(
                    open: _open,
                    onTap: () => setState(() => _open = !_open),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A toast: nothing to fix, or one tap fixes it. No Details (still logged).
/// A new toast replaces the one showing. [failed] says what didn't happen,
/// such as "No nudge sent"; without it [doing] gives "Couldn't nudge Sam".
void showErrorToast(
  BuildContext context,
  Problem problem, {
  required String screen,
  String? doing,
  String? thing,
  String? failed,
  VoidCallback? onRetry,
}) {
  final w = _words(
    _Args(problem, doing: doing, thing: thing, onRetry: onRetry),
  );
  _shown(problem, screen, 'toast');
  if (w.silent) return;
  // Offline, down or unknown: what failed and the short reason, "No nudge
  // sent. You're offline." The rest: the headline alone.
  final why =
      w.scenario == ErrorScenario.offline ||
      w.scenario == ErrorScenario.down ||
      w.scenario == ErrorScenario.unknown;
  final text = why && failed != null
      ? '$failed. ${w.reason}'
      : why && doing != null
      ? '${w.headline}. ${w.line}'
      : w.headline;
  showToast(
    context,
    text,
    scenario: w.scenario,
    action: w.action == ErrorAction.retry ? onRetry : null,
  );
}

/// The toast itself: Wisp's face and one line, over the tab bar.
void showToast(
  BuildContext context,
  String text, {
  ErrorScenario scenario = ErrorScenario.alreadyDone,
  VoidCallback? action,
  String actionLabel = 'Try again',
}) {
  final k = QuestInk.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      elevation: 0,
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      duration: const Duration(seconds: 4),
      content: Semantics(
        liveRegion: true,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.fromLTRB(10, 8, 16, 8),
          decoration: BoxDecoration(
            color: k.button2,
            borderRadius: BorderRadius.circular(20),
            boxShadow: k.shadow,
          ),
          child: Row(
            children: [
              _Face(scenario, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: k.ink,
                  ),
                ),
              ),
              if (action != null)
                _Link(actionLabel, () {
                  messenger.hideCurrentSnackBar();
                  action();
                }),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Whether the Details box and "Copy details" show: on pichu only. Every
/// landscape still logs everything.
class ErrorDetails {
  ErrorDetails._();

  @visibleForTesting
  static bool? override;

  static bool get shown {
    if (override != null) return override!;
    try {
      return AppConfig.current.landscape == Landscape.pichu;
    } catch (_) {
      return false; // no config (a widget test)
    }
  }

  /// What "Copy details" copies, and what "Get help" puts in its email.
  static String text(Problem p, ErrorWords w) {
    final at = (p.at ?? DateTime.now()).toLocal();
    final off = at.timeZoneOffset;
    final sign = off.isNegative ? '-' : '+';
    final oh = off.inHours.abs().toString().padLeft(2, '0');
    final om = (off.inMinutes.abs() % 60).toString().padLeft(2, '0');
    final said = (p.detail?.trim().isNotEmpty ?? false) ? p.detail! : p.title;
    return [
      '${ErrorLog.app}, ${ErrorLog.os}',
      '${w.headline}. ${w.line}',
      '${at.day} ${_months[at.month - 1]} ${at.year}, '
          '${_two(at.hour)}:${_two(at.minute)} $sign$oh:$om',
      'Code: ${_code(p)}',
      if (p.traceId != null) 'Reference: ${p.traceId}',
      if (p.request != null) 'Request: ${p.request}',
      'Server said: $said',
    ].join('\n');
  }
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _two(int n) => n.toString().padLeft(2, '0');

String _code(Problem p) {
  final c = p.code.isEmpty ? null : p.code;
  if (p.status == 0) return c ?? '-';
  return c == null ? '${p.status}' : '$c (${p.status})';
}

class _Args {
  final Problem problem;
  final String? doing, thing, name, actionLabel;
  final VoidCallback? onRetry, onDismiss;
  final Map<ErrorAction, VoidCallback> actions;
  const _Args(
    this.problem, {
    this.doing,
    this.thing,
    this.name,
    this.onRetry,
    this.onDismiss,
    this.actions = const {},
    this.actionLabel,
  });
}

ErrorWords _words(_Args a) =>
    ErrorWords.of(a.problem, doing: a.doing, thing: a.thing, name: a.name);

/// Notes where [p] showed. A problem made on the phone (a tag, a card, the
/// store) never went through ApiClient, so it is logged here, once.
void _shown(Problem p, String screen, String size) {
  final e = ErrorLog.of(p) ?? ErrorLog.record(p);
  e.shown ??= '$screen $size';
}

/// The card's buttons, with the screen's handlers or the card's own.
class _Buttons {
  final String? mainLabel, secondLabel;
  final VoidCallback? main, second;
  const _Buttons(this.mainLabel, this.main, this.secondLabel, this.second);

  static _Buttons of(BuildContext context, ErrorWords w, _Args a) {
    VoidCallback? handler(ErrorAction act) {
      final own = a.actions[act];
      if (own != null) return own;
      final nav = Navigator.of(context);
      void push(Widget page) =>
          nav.push(MaterialPageRoute<void>(builder: (_) => page));
      return switch (act) {
        ErrorAction.retry => a.onRetry,
        ErrorAction.ok => a.onDismiss ?? () {},
        ErrorAction.goBack => () {
          a.onDismiss?.call();
          nav.maybePop();
        },
        ErrorAction.signIn => () => context.read<AuthService>().signOut(),
        ErrorAction.seePlans => () => push(const SubscriptionView()),
        ErrorAction.seeOwed => () => push(const OwedView()),
        ErrorAction.changeCard ||
        ErrorAction.addCard => () => push(const SubscriptionView()),
        ErrorAction.getHelp => () => _getHelp(w, a),
        // NFC is the only setting a card sends people to; only Android has
        // a page for it.
        ErrorAction.openSettings
            when Theme.of(context).platform == TargetPlatform.android =>
          () => const TagScanner().openSettings(),
        _ => null, // the screen's own: without a handler, no button
      };
    }

    var main = handler(w.action);
    var mainLabel = a.actionLabel ?? ErrorWords.label(w.action);
    // No settings page on this phone: scanning again is the way on.
    if (main == null && w.action == ErrorAction.openSettings) {
      main = a.onRetry;
      mainLabel = ErrorWords.label(ErrorAction.retry);
    }
    // Without a way to try again (a payment with an unknown result), the
    // card only closes.
    if (main == null && a.onDismiss != null) {
      main = a.onDismiss;
      mainLabel = ErrorWords.label(ErrorAction.ok);
    }
    final secondAct = w.second;
    var second = secondAct == null ? null : handler(secondAct);
    String? secondLabel;
    if (secondAct == ErrorAction.ok && second != null) {
      secondLabel = 'Not now';
    } else if (secondAct != null && second != null) {
      secondLabel = ErrorWords.label(secondAct);
    }
    if (secondAct == ErrorAction.getHelp && main == null) second = null;
    return _Buttons(mainLabel, main, secondLabel, second);
  }

  static Future<void> _getHelp(ErrorWords w, _Args a) async {
    final body = ErrorDetails.text(a.problem, w);
    await launchUrl(
      Uri(
        scheme: 'mailto',
        path: 'support@lazytax.club',
        query: _query({'subject': 'LazyTax: ${w.headline}', 'body': body}),
      ),
    );
  }

  static String _query(Map<String, String> q) => q.entries
      .map((e) => '${e.key}=${Uri.encodeComponent(e.value)}')
      .join('&');
}

class _Face extends StatelessWidget {
  final ErrorScenario scenario;
  final double size;
  const _Face(this.scenario, {required this.size});

  @override
  Widget build(BuildContext context) {
    final dark = QuestInk.of(context).dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: dark ? const Color(0xFF203451) : const Color(0xFFD4EFFF),
        image: DecorationImage(
          image: AssetImage(ErrorWords.face(scenario)),
          fit: BoxFit.cover,
          alignment: Alignment.bottomCenter,
        ),
      ),
    );
  }
}

class _Words extends StatelessWidget {
  final ErrorWords w;
  final QuestInk k;
  final bool big;
  const _Words(this.w, this.k, {required this.big});

  @override
  Widget build(BuildContext context) {
    final align = big ? TextAlign.center : TextAlign.start;
    return Column(
      crossAxisAlignment: big
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(
          w.headline,
          textAlign: align,
          style: TextStyle(
            fontSize: big ? 24 : 19,
            fontWeight: big ? FontWeight.w700 : FontWeight.w600,
            height: big ? 1.2 : 1.28,
            letterSpacing: big ? -0.24 : 0,
            color: k.ink,
          ),
        ),
        SizedBox(height: big ? 8 : 2),
        Text(
          w.line,
          textAlign: align,
          style: TextStyle(fontSize: 17, height: 1.35, color: k.ink),
        ),
      ],
    );
  }
}

class _Link extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _Link(this.label, this.onTap);

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 48),
        foregroundColor: k.link,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: DefaultTextStyle.of(
          context,
        ).style.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
      ),
      child: Text(label),
    );
  }
}

class _DetailsLink extends StatelessWidget {
  final bool open;
  final VoidCallback onTap;
  const _DetailsLink({required this.open, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 48),
        foregroundColor: k.ink,
        padding: const EdgeInsets.only(left: 12, right: 8),
        textStyle: DefaultTextStyle.of(
          context,
        ).style.copyWith(fontSize: 17, fontWeight: FontWeight.w600),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Details'),
          const SizedBox(width: 2),
          AnimatedRotation(
            turns: open ? 0.5 : 0,
            duration: const Duration(milliseconds: 180),
            child: const Icon(Icons.keyboard_arrow_down_rounded, size: 22),
          ),
        ],
      ),
    );
  }
}

/// Code, reference and time, and Copy details: for support, pichu only.
class _Details extends StatelessWidget {
  final Problem problem;
  final ErrorWords words;
  const _Details(this.problem, this.words);

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final at = (problem.at ?? DateTime.now()).toLocal();
    Widget row(String a, String b) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(a, style: TextStyle(fontSize: 17, color: k.ink)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              b,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: k.ink,
              ),
            ),
          ),
        ],
      ),
    );
    final code = problem.code.isEmpty ? null : problem.code;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      decoration: BoxDecoration(
        color: k.flat,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          row(
            'Code',
            problem.status == 0
                ? (code ?? '-')
                : (code == null
                      ? '${problem.status}'
                      : '$code, ${problem.status}'),
          ),
          if (problem.reference != null) row('Reference', problem.reference!),
          row(
            'Time',
            '${at.day} ${_months[at.month - 1]}, ${at.hour}:${_two(at.minute)}',
          ),
          Divider(height: 13, thickness: 1, color: k.sep),
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: ErrorDetails.text(problem, words)),
              );
              if (context.mounted) showToast(context, 'Details copied');
            },
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 44),
              foregroundColor: k.link,
              textStyle: DefaultTextStyle.of(
                context,
              ).style.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            icon: const Icon(Icons.copy_rounded, size: 20),
            label: const Text('Copy details'),
          ),
        ],
      ),
    );
  }
}
