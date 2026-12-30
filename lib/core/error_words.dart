import '../config/stakes_feature.dart';
import 'problem.dart';

/// The 12 kinds of error a person can meet. Each has its own Wisp face,
/// default words and buttons (the error cards spec, "What went wrong").
enum ErrorScenario {
  offline,
  down,
  signedOut,
  planLimit,
  alreadyDone,
  gone,
  fix,
  notNow,
  taken,
  card,
  device,
  unknown,
}

/// What an error card's main button does. The screen handles [retry],
/// [fix], [chooseAnother], [scan] and [tickByHand]; the card itself handles
/// the rest ([ok] and [goBack] close it, [signIn], [seePlans], [changeCard],
/// [addCard], [openSettings] and [getHelp] go where they say).
enum ErrorAction {
  retry,
  signIn,
  seePlans,
  ok,
  goBack,
  fix,
  chooseAnother,
  changeCard,
  addCard,
  scan,
  tickByHand,
  openSettings,
  getHelp,
  seeOwed,
}

/// The words, face and buttons for one problem on one screen.
class ErrorWords {
  final ErrorScenario scenario;
  final String headline;
  final String line;

  /// The short reason, after what failed: "You're offline." The line when
  /// the scenario has none.
  final String reason;
  final ErrorAction action;

  /// A second, quieter button: "Not now", "Tick by hand", "Get help".
  final ErrorAction? second;

  /// Show nothing at all (the person cancelled a tag scan).
  final bool silent;

  /// Log level: an error for our side or an unknown code, a warning for
  /// down, busy or card problems, info for the rest.
  final ErrorLevel level;

  const ErrorWords({
    required this.scenario,
    required this.headline,
    required this.line,
    required this.reason,
    required this.action,
    this.second,
    this.silent = false,
    required this.level,
  });

  /// The words for [p]. [doing] is what the screen was doing, as a verb
  /// phrase: "tick Run", "open Quests". [thing] names what the screen is
  /// about: "habit", "quest". [name] is the habit's own name, for
  /// "Run is already ticked".
  ///
  /// Read the code from [Problem.code]; when it isn't one we know, use the
  /// status number. A new code still gets a full card (scenario unknown).
  factory ErrorWords.of(
    Problem p, {
    String? doing,
    String? thing,
    String? name,
    String? planName,
  }) {
    final e = _entry(p, thing: thing, name: name, planName: planName);
    final s = e.scenario;
    final d = _defaults[s]!;
    var headline = e.headline ?? d.headline;
    var line = e.line ?? d.line;
    // Offline, down or unknown with a screen that says what it was doing:
    // "Couldn't tick Run" and the short reason.
    if (doing != null &&
        e.headline == null &&
        (s == ErrorScenario.offline ||
            s == ErrorScenario.down ||
            s == ErrorScenario.unknown)) {
      headline = 'Couldn’t $doing';
      line = d.reason!;
    }
    return ErrorWords(
      scenario: s,
      headline: headline,
      line: line,
      reason: e.headline == null ? (d.reason ?? line) : line,
      action: e.action ?? d.action,
      second: e.noSecond ? null : d.second,
      silent: e.silent,
      level: _isBug(p) ? ErrorLevel.error : _level(s),
    );
  }

  /// Codes that only an app bug can cause: always logged as errors.
  static bool _isBug(Problem p) => const {
    'invalid_json',
    'invalid_subscription_tier',
    'friend_request_id_required',
    'like_race_condition',
    'apple_code_rejected',
    'neon:decoding',
  }.contains(p.code);

  static ErrorLevel _level(ErrorScenario s) => switch (s) {
    ErrorScenario.unknown => ErrorLevel.error,
    ErrorScenario.down || ErrorScenario.card => ErrorLevel.warning,
    _ => ErrorLevel.info,
  };

  /// The Wisp face of [scenario]: a 132 px crop under
  /// assets/brand/wisp/face/.
  static String face(ErrorScenario scenario) =>
      'assets/brand/wisp/face/${_faces[scenario]}.webp';

  /// The whole Wisp, for a full page or a sheet.
  static String pose(ErrorScenario scenario) =>
      'assets/brand/wisp/${_faces[scenario]}.webp';

  static const _faces = {
    ErrorScenario.offline: 'search',
    ErrorScenario.down: 'nap',
    ErrorScenario.signedOut: 'hello',
    ErrorScenario.planLimit: 'sit',
    ErrorScenario.alreadyDone: 'cheer',
    ErrorScenario.gone: 'wave',
    ErrorScenario.fix: 'puzzled',
    ErrorScenario.notNow: 'sit',
    ErrorScenario.taken: 'puzzled',
    ErrorScenario.card: 'puzzled',
    ErrorScenario.device: 'search',
    ErrorScenario.unknown: 'puzzled',
  };

  static String label(ErrorAction a) => switch (a) {
    ErrorAction.retry => 'Try again',
    ErrorAction.signIn => 'Sign in',
    ErrorAction.seePlans => 'See plans',
    ErrorAction.ok => 'OK',
    ErrorAction.goBack => 'Go back',
    ErrorAction.fix => 'Fix it',
    ErrorAction.chooseAnother => 'Choose another',
    ErrorAction.changeCard => 'Change card',
    ErrorAction.addCard => 'Add card',
    ErrorAction.scan => 'Scan again',
    ErrorAction.tickByHand => 'Tick by hand',
    ErrorAction.openSettings => 'Open settings',
    ErrorAction.getHelp => 'Get help',
    ErrorAction.seeOwed => 'See what I owe',
  };
}

enum ErrorLevel { info, warning, error }

class _Default {
  final String headline, line;
  final String? reason;
  final ErrorAction action;
  final ErrorAction? second;
  const _Default(
    this.headline,
    this.line,
    this.action, {
    this.reason,
    this.second,
  });
}

const _defaults = {
  ErrorScenario.offline: _Default(
    'You’re offline',
    'Connect to the internet, then try again.',
    ErrorAction.retry,
    reason: 'You’re offline.',
  ),
  ErrorScenario.down: _Default(
    'LazyTax isn’t answering',
    'It’s us, not you. Try again in a minute.',
    ErrorAction.retry,
    reason: 'LazyTax isn’t answering.',
  ),
  ErrorScenario.signedOut: _Default(
    'Please sign in again',
    'You were signed out. Your habits are safe.',
    ErrorAction.signIn,
  ),
  ErrorScenario.planLimit: _Default(
    'That’s your plan’s limit',
    'See what other plans give you.',
    ErrorAction.seePlans,
    second: ErrorAction.ok,
  ),
  ErrorScenario.alreadyDone: _Default(
    'This is already done',
    'Nothing more to do.',
    ErrorAction.ok,
  ),
  ErrorScenario.gone: _Default(
    'This isn’t here any more',
    'It was removed or has ended.',
    ErrorAction.goBack,
  ),
  ErrorScenario.fix: _Default(
    'Check one thing',
    'Look at the part marked below.',
    ErrorAction.fix,
  ),
  ErrorScenario.notNow: _Default(
    'You can’t change this now',
    'This part is locked.',
    ErrorAction.ok,
  ),
  ErrorScenario.taken: _Default(
    'That one is taken',
    'Please use a different one.',
    ErrorAction.chooseAnother,
  ),
  ErrorScenario.card: _Default(
    'Your card didn’t work',
    'Check it, or use a new one.',
    ErrorAction.changeCard,
    second: ErrorAction.ok,
  ),
  ErrorScenario.device: _Default(
    'We couldn’t read the tag',
    'Hold your phone still on the tag.',
    ErrorAction.scan,
    second: ErrorAction.tickByHand,
  ),
  ErrorScenario.unknown: _Default(
    'Something broke on our side',
    'Try again. If it keeps happening, tell us.',
    ErrorAction.retry,
    reason: 'Something broke on our side.',
    second: ErrorAction.getHelp,
  ),
};

class _Entry {
  final ErrorScenario scenario;
  final String? headline, line;
  final ErrorAction? action;
  final bool noSecond, silent;
  const _Entry(
    this.scenario, {
    this.headline,
    this.line,
    this.action,
    this.noSecond = false,
    this.silent = false,
  });
}

/// "ent.habits.max" → "habits".
String _limitThing(String? key) => switch (key) {
  'ent.habits.max' => 'habits',
  'ent.skips.monthly' => 'skips a month',
  'ent.vacation.days.max' => 'vacation days',
  'ent.vacation.windows.yearly' => 'vacations a year',
  'ent.freeze.base' || 'ent.freeze.starter' => 'freezes',
  _ => 'of these',
};

/// Every code and its words: the spec's "For the builder" table. A new
/// error is one new line here.
_Entry _entry(Problem p, {String? thing, String? name, String? planName}) {
  final data = p.data ?? const {};
  final reason = '${data['reason'] ?? ''}';
  final it = thing ?? 'item';
  switch (p.code) {
    case 'neon:offline':
      return const _Entry(ErrorScenario.offline);
    case 'neon:timeout' || 'neon:network' || 'neon:decoding':
      return const _Entry(ErrorScenario.down);
    // zinc had no open day though the fresh list still shows one: it is
    // settling that day right now.
    case 'neon:busy':
      return const _Entry(ErrorScenario.down, line: 'Try again soon.');
    case 'user_busy':
      return const _Entry(
        ErrorScenario.down,
        headline: 'Your last tap is still saving',
        line: 'Try again in a moment.',
      );
    case 'renewal_in_progress':
      return const _Entry(
        ErrorScenario.down,
        headline: 'Your plan is renewing',
        line: 'Try again in a moment.',
      );
    case 'store_billing_unavailable':
      return const _Entry(
        ErrorScenario.down,
        headline: 'The store isn’t answering',
        line: 'Try again in a minute.',
      );
    case 'apple_unavailable':
      return const _Entry(
        ErrorScenario.down,
        headline: 'Apple isn’t answering',
        line: 'Try again in a minute.',
      );
    case 'unauthenticated' || 'invalid_user_token' || 'neon:unauthenticated':
      return const _Entry(ErrorScenario.signedOut);
    case 'tier_insufficient':
      final limit = data['limitValue'];
      return _Entry(
        ErrorScenario.planLimit,
        line: limit == null
            ? null
            : 'Your plan has $limit ${_limitThing('${data['limitKey']}')}.',
        // On the top plan there is nothing to see: only OK.
        action: planName == 'Ultimate' ? ErrorAction.ok : null,
        noSecond: planName == 'Ultimate',
      );
    case 'strava_not_allowed' when reason == 'quest':
      return const _Entry(
        ErrorScenario.notNow,
        headline: 'Strava is off in this quest',
        line: 'You can tick by hand.',
      );
    case 'strava_not_allowed':
      return _Entry(
        ErrorScenario.planLimit,
        headline: 'Strava comes with ${planName ?? 'Pro'}',
        line: 'You can still tick by hand.',
      );
    case 'habit_day_not_open':
      final status = '${data['dayStatus'] ?? ''}';
      if (status == 'done' || status == 'skipped' || status == 'frozen') {
        return _Entry(
          ErrorScenario.alreadyDone,
          headline: name == null
              ? 'This is already done'
              : '$name is already ticked',
        );
      }
      return const _Entry(
        ErrorScenario.notNow,
        headline: 'That day is closed',
        line: 'It can’t be changed now.',
      );
    case 'friend_request_resolved':
      return const _Entry(
        ErrorScenario.alreadyDone,
        headline: 'Already answered',
      );
    case 'already_nudged':
      return const _Entry(
        ErrorScenario.alreadyDone,
        headline: 'Already nudged today',
        line: 'You can nudge again tomorrow.',
      );
    case 'nudge_not_allowed' when reason == 'done':
      return const _Entry(
        ErrorScenario.alreadyDone,
        headline: 'They’re already done',
        line: 'No nudge needed.',
      );
    case 'nudge_not_allowed':
      // Don't say why: it is private.
      return const _Entry(
        ErrorScenario.notNow,
        headline: 'You can’t nudge them now',
      );
    case 'already_subscribed':
      return const _Entry(
        ErrorScenario.alreadyDone,
        headline: 'You already have this plan',
      );
    case 'no_active_subscription':
      return const _Entry(
        ErrorScenario.alreadyDone,
        headline: 'You’re on Free',
        line: 'There is no plan to stop.',
      );
    case 'entity_not_found' || 'multiple_entity_not_found':
      return _gone(it);
    case 'invite_expired':
      return const _Entry(
        ErrorScenario.gone,
        headline: 'This link has expired',
        line: 'Ask your friend for a new one.',
      );
    case 'quest_ended':
      return const _Entry(ErrorScenario.gone, headline: 'This quest has ended');
    case 'validation_error':
      // Fields to mark: the person can fix it. None: an app bug.
      return (p.errors?.isNotEmpty ?? false)
          ? const _Entry(ErrorScenario.fix)
          : const _Entry(ErrorScenario.unknown);
    case 'file_too_large':
      return const _Entry(
        ErrorScenario.fix,
        headline: 'That file is too big',
        line: 'Pick a smaller one.',
        action: ErrorAction.chooseAnother,
      );
    case 'invalid_file_ext' ||
        'invalid_file_type' ||
        'invalid_file_upload' ||
        'unknown_file_type':
      return const _Entry(
        ErrorScenario.fix,
        headline: 'That file won’t work',
        line: 'Pick a different one.',
        action: ErrorAction.chooseAnother,
      );
    case 'habit_day_locked' || 'strava_day_locked':
      return const _Entry(
        ErrorScenario.notNow,
        headline: 'That day is closed',
        line: 'It can’t be changed now.',
      );
    case 'completion_not_undoable':
      return const _Entry(
        ErrorScenario.notNow,
        headline: 'This tick can’t be undone',
      );
    case 'quest_locked':
      return const _Entry(
        ErrorScenario.notNow,
        headline: 'The quest has started',
        line: 'Goal and length stay the same now.',
      );
    case 'quest_full':
      return const _Entry(
        ErrorScenario.notNow,
        headline: 'This quest is full',
        line: 'Ask your friend to start another.',
      );
    case 'challenge_habit_locked':
      return const _Entry(
        ErrorScenario.notNow,
        headline: 'This habit is part of a quest',
        line: 'Leave the quest to remove it.',
      );
    case 'not_host':
      return const _Entry(
        ErrorScenario.notNow,
        headline: 'Only the host can do this',
      );
    case 'friend_request_wrong_role' || 'unauthorized':
      return _forbidden;
    case 'handoff_not_available':
      return const _Entry(
        ErrorScenario.notNow,
        headline: 'You can’t open this here',
      );
    case 'billing_source_conflict':
      final where = _store('${data['holder'] ?? ''}');
      return _Entry(
        ErrorScenario.notNow,
        headline: 'You pay for your plan elsewhere',
        line: where == null
            ? 'Change it where you bought it.'
            : 'Change it in $where.',
      );
    case 'account_deletion_blocked' when !StakesFeature.on:
      // What is owed is hidden while stakes are off.
      return const _Entry(
        ErrorScenario.notNow,
        headline: 'Your account can’t be deleted yet',
        line: 'Get help and we’ll sort it out.',
        action: ErrorAction.getHelp,
      );
    case 'account_deletion_blocked':
      return const _Entry(
        ErrorScenario.notNow,
        headline: 'Pay what you owe first',
        line: 'Then you can delete your account.',
        action: ErrorAction.seeOwed,
      );
    case 'entity_conflict':
      return _taken(it);
    case 'subscription_charge_failed':
      return const _Entry(ErrorScenario.card);
    case 'no_payment_consent':
      return const _Entry(
        ErrorScenario.card,
        headline: 'Add a card first',
        line: 'You need one for money habits.',
        action: ErrorAction.addCard,
      );
    case 'neon:payment':
      return const _Entry(
        ErrorScenario.card,
        headline: 'Your card wasn’t saved',
        line: 'Try again, or use another card.',
        action: ErrorAction.retry,
      );
    case 'neon:nfc':
      if (reason == 'cancelled') {
        return const _Entry(ErrorScenario.device, silent: true);
      }
      if (reason == 'off') {
        return const _Entry(
          ErrorScenario.device,
          headline: 'NFC is off',
          line: 'Turn it on in Settings, then scan again.',
          action: ErrorAction.openSettings,
        );
      }
      return const _Entry(ErrorScenario.device);
    case 'neon:handoff':
      return const _Entry(
        ErrorScenario.device,
        headline: 'Your browser didn’t open',
        line: 'Try again.',
        action: ErrorAction.retry,
        noSecond: true,
      );
    case 'invalid_json' ||
        'invalid_subscription_tier' ||
        'friend_request_id_required' ||
        'like_race_condition' ||
        'apple_code_rejected':
      // App bugs: logged as errors.
      return const _Entry(ErrorScenario.unknown);
  }
  // No code we know: the status number decides.
  return switch (p.status) {
    401 => const _Entry(ErrorScenario.signedOut),
    402 => const _Entry(ErrorScenario.card),
    403 => _forbidden,
    404 => _gone(it),
    409 => _taken(it),
    410 => const _Entry(
      ErrorScenario.gone,
      headline: 'This link has expired',
      line: 'Ask your friend for a new one.',
    ),
    429 => _Entry(
      ErrorScenario.down,
      headline: 'Too many tries',
      line:
          'Wait ${(p.retryAfter?.inSeconds ?? 30).clamp(1, 3600)} seconds, '
          'then try again.',
    ),
    502 || 503 || 504 => const _Entry(ErrorScenario.down),
    // A 400 with fields to mark; with none it can't be fixed by the person.
    400 when (p.errors?.isNotEmpty ?? false) => const _Entry(ErrorScenario.fix),
    _ => const _Entry(ErrorScenario.unknown),
  };
}

const _forbidden = _Entry(
  ErrorScenario.notNow,
  headline: 'You can’t do this here',
);

_Entry _gone(String thing) =>
    _Entry(ErrorScenario.gone, headline: 'This $thing isn’t here any more');

_Entry _taken(String thing) => _Entry(
  ErrorScenario.taken,
  headline: switch (thing) {
    'tag' => 'This tag is on another account',
    'Strava' => 'This Strava is on another account',
    _ => 'This $thing is taken',
  },
);

String? _store(String source) => switch (source.toLowerCase()) {
  'apple' || 'app_store' || 'appstore' => 'the App Store',
  'google' || 'play' || 'google_play' => 'Google Play',
  'web' || 'airwallex' => 'LazyTax on the web',
  _ => null,
};
