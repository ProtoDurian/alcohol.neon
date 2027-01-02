import { StakesFeature } from '../config/features';
import type { Problem } from './problem';
// fallow-ignore-next-line unused-type
export type ErrorAction =
  | 'retry'
  | 'signIn'
  | 'seePlans'
  | 'ok'
  | 'goBack'
  | 'fix'
  | 'chooseAnother'
  | 'changeCard'
  | 'addCard'
  | 'scan'
  | 'tickByHand'
  | 'openSettings'
  | 'getHelp'
  | 'seeOwed';
// fallow-ignore-next-line unused-type
export type ErrorScenario =
  | 'offline'
  | 'down'
  | 'signedOut'
  | 'planLimit'
  | 'alreadyDone'
  | 'gone'
  | 'fix'
  | 'notNow'
  | 'taken'
  | 'card'
  | 'device'
  | 'unknown';

export type ErrorLevel = 'info' | 'warning' | 'error';
type Context = {
  doing?: string | null;
  thing?: string | null;
  name?: string | null;
  planName?: string | null;
  stakes?: boolean;
};
type Entry = {
  scenario: ErrorScenario;
  headline?: string;
  line?: string;
  action?: ErrorAction;
  noSecond?: boolean;
  silent?: boolean;
};
type Default = { headline: string; line: string; action: ErrorAction; reason?: string; second?: ErrorAction };
const defaults: Record<ErrorScenario, Default> = {
  offline: {
    headline: 'You’re offline',
    line: 'Connect to the internet, then try again.',
    action: 'retry',
    reason: 'You’re offline.',
  },
  down: {
    headline: 'LazyTax isn’t answering',
    line: 'It’s us, not you. Try again in a minute.',
    action: 'retry',
    reason: 'LazyTax isn’t answering.',
  },
  signedOut: { headline: 'Please sign in again', line: 'You were signed out. Your habits are safe.', action: 'signIn' },
  planLimit: {
    headline: 'That’s your plan’s limit',
    line: 'See what other plans give you.',
    action: 'seePlans',
    second: 'ok',
  },
  alreadyDone: { headline: 'This is already done', line: 'Nothing more to do.', action: 'ok' },
  gone: { headline: 'This isn’t here any more', line: 'It was removed or has ended.', action: 'goBack' },
  fix: { headline: 'Check one thing', line: 'Look at the part marked below.', action: 'fix' },
  notNow: { headline: 'You can’t change this now', line: 'This part is locked.', action: 'ok' },
  taken: { headline: 'That one is taken', line: 'Please use a different one.', action: 'chooseAnother' },
  card: { headline: 'Your card didn’t work', line: 'Check it, or use a new one.', action: 'changeCard', second: 'ok' },
  device: {
    headline: 'We couldn’t read the tag',
    line: 'Hold your phone still on the tag.',
    action: 'scan',
    second: 'tickByHand',
  },
  unknown: {
    headline: 'Something broke on our side',
    line: 'Try again. If it keeps happening, tell us.',
    action: 'retry',
    reason: 'Something broke on our side.',
    second: 'getHelp',
  },
};
const faces: Record<ErrorScenario, string> = {
  offline: 'search',
  down: 'nap',
  signedOut: 'hello',
  planLimit: 'sit',
  alreadyDone: 'cheer',
  gone: 'wave',
  fix: 'puzzled',
  notNow: 'sit',
  taken: 'puzzled',
  card: 'puzzled',
  device: 'search',
  unknown: 'puzzled',
};
const labels: Record<ErrorAction, string> = {
  retry: 'Try again',
  signIn: 'Sign in',
  seePlans: 'See plans',
  ok: 'OK',
  goBack: 'Go back',
  fix: 'Fix it',
  chooseAnother: 'Choose another',
  changeCard: 'Change card',
  addCard: 'Add card',
  scan: 'Scan again',
  tickByHand: 'Tick by hand',
  openSettings: 'Open settings',
  getHelp: 'Get help',
  seeOwed: 'See what I owe',
};
const bugs = [
  'invalid_json',
  'invalid_subscription_tier',
  'friend_request_id_required',
  'like_race_condition',
  'apple_code_rejected',
  'neon:decoding',
];
export const ErrorWords = {
  face: (s: ErrorScenario) => `assets/brand/wisp/face/${faces[s]}.webp`,
  pose: (s: ErrorScenario) => `assets/brand/wisp/${faces[s]}.webp`,
  label: (a: ErrorAction) => labels[a],
  of(p: Problem, context: Context = {}) {
    const e = entry(p, context);
    const scenario = e.scenario;
    const d = defaults[scenario];
    let headline = e.headline ?? d.headline;
    let line = e.line ?? d.line;
    if (context.doing != null && !e.headline && d.reason) {
      headline = `Couldn’t ${context.doing}`;
      line = d.reason;
    }
    const level: ErrorLevel =
      bugs.includes(p.code) || scenario === 'unknown'
        ? 'error'
        : scenario === 'down' || scenario === 'card'
          ? 'warning'
          : 'info';
    return {
      scenario,
      headline,
      line,
      reason: e.headline ? line : (d.reason ?? line),
      action: e.action ?? d.action,
      second: e.noSecond ? null : (d.second ?? null),
      silent: e.silent ?? false,
      level,
    };
  },
};
export type ErrorWords = ReturnType<typeof ErrorWords.of>;
function limitThing(key: unknown) {
  switch (key) {
    case 'ent.habits.max':
      return 'habits';
    case 'ent.skips.monthly':
      return 'skips a month';
    case 'ent.vacation.days.max':
      return 'vacation days';
    case 'ent.vacation.windows.yearly':
      return 'vacations a year';
    case 'ent.freeze.base':
    case 'ent.freeze.starter':
      return 'freezes';
    default:
      return 'of these';
  }
}
function entry(p: Problem, { thing, name, planName, stakes = StakesFeature.value }: Context): Entry {
  const data = p.data ?? {};
  const reason = data.reason;
  const it = thing ?? 'item';
  const fields = Object.keys(p.errors ?? {}).length > 0;
  if (p.code === 'strava_not_allowed' && reason === 'quest')
    return { scenario: 'notNow', headline: 'Strava is off in this quest', line: 'You can tick by hand.' };
  if (p.code === 'nudge_not_allowed' && reason === 'done')
    return { scenario: 'alreadyDone', headline: 'They’re already done', line: 'No nudge needed.' };
  if (p.code === 'account_deletion_blocked' && !stakes)
    return {
      scenario: 'notNow',
      headline: 'Your account can’t be deleted yet',
      line: 'Get help and we’ll sort it out.',
      action: 'getHelp',
    };
  switch (p.code) {
    case 'neon:offline':
      return { scenario: 'offline' };
    case 'neon:timeout':
    case 'neon:network':
    case 'neon:decoding':
      return { scenario: 'down' };
    // zinc had no open day though the fresh list still shows one: it is
    // settling that day right now.
    case 'neon:busy':
      return { scenario: 'down', line: 'Try again soon.' };
    case 'user_busy':
      return { scenario: 'down', headline: 'Your last tap is still saving', line: 'Try again in a moment.' };
    case 'renewal_in_progress':
      return { scenario: 'down', headline: 'Your plan is renewing', line: 'Try again in a moment.' };
    case 'store_billing_unavailable':
      return { scenario: 'down', headline: 'The store isn’t answering', line: 'Try again in a minute.' };
    case 'apple_unavailable':
      return { scenario: 'down', headline: 'Apple isn’t answering', line: 'Try again in a minute.' };
    case 'unauthenticated':
    case 'invalid_user_token':
    case 'neon:unauthenticated':
      return { scenario: 'signedOut' };
    case 'tier_insufficient': {
      const limit = data.limitValue;
      return {
        scenario: 'planLimit',
        line: limit == null ? undefined : `Your plan has ${limit} ${limitThing(data.limitKey)}.`,
        // On the top plan there is nothing to see: only OK.
        action: planName === 'Ultimate' ? 'ok' : undefined,
        noSecond: planName === 'Ultimate',
      };
    }

    case 'strava_not_allowed':
      return {
        scenario: 'planLimit',
        headline: `Strava comes with ${planName ?? 'Pro'}`,
        line: 'You can still tick by hand.',
      };
    case 'habit_day_not_open': {
      const status = data.dayStatus;
      if (status === 'done' || status === 'skipped' || status === 'frozen') {
        return {
          scenario: 'alreadyDone',
          headline: name == null ? 'This is already done' : `${name} is already ticked`,
        };
      }
      return { scenario: 'notNow', headline: 'That day is closed', line: 'It can’t be changed now.' };
    }
    case 'friend_request_resolved':
      return { scenario: 'alreadyDone', headline: 'Already answered' };
    case 'already_nudged':
      return { scenario: 'alreadyDone', headline: 'Already nudged today', line: 'You can nudge again tomorrow.' };

    case 'nudge_not_allowed':
      // Don't say why: it is private.
      return { scenario: 'notNow', headline: 'You can’t nudge them now' };
    case 'already_subscribed':
      return { scenario: 'alreadyDone', headline: 'You already have this plan' };
    case 'no_active_subscription':
      return { scenario: 'alreadyDone', headline: 'You’re on Free', line: 'There is no plan to stop.' };
    case 'entity_not_found':
    case 'multiple_entity_not_found':
      return _gone(it);
    case 'invite_expired':
      return { scenario: 'gone', headline: 'This link has expired', line: 'Ask your friend for a new one.' };
    case 'quest_ended':
      return { scenario: 'gone', headline: 'This quest has ended' };
    case 'validation_error':
      // Fields to mark: the person can fix it. None: an app bug.
      return fields ? { scenario: 'fix' } : { scenario: 'unknown' };
    case 'file_too_large':
      return {
        scenario: 'fix',
        headline: 'That file is too big',
        line: 'Pick a smaller one.',
        action: 'chooseAnother',
      };
    case 'invalid_file_ext':
    case 'invalid_file_type':
    case 'invalid_file_upload':
    case 'unknown_file_type':
      return {
        scenario: 'fix',
        headline: 'That file won’t work',
        line: 'Pick a different one.',
        action: 'chooseAnother',
      };
    case 'habit_day_locked':
    case 'strava_day_locked':
      return { scenario: 'notNow', headline: 'That day is closed', line: 'It can’t be changed now.' };
    case 'completion_not_undoable':
      return { scenario: 'notNow', headline: 'This tick can’t be undone' };
    case 'quest_locked':
      return { scenario: 'notNow', headline: 'The quest has started', line: 'Goal and length stay the same now.' };
    case 'quest_full':
      return { scenario: 'notNow', headline: 'This quest is full', line: 'Ask your friend to start another.' };
    case 'challenge_habit_locked':
      return { scenario: 'notNow', headline: 'This habit is part of a quest', line: 'Leave the quest to remove it.' };
    case 'not_host':
      return { scenario: 'notNow', headline: 'Only the host can do this' };
    case 'friend_request_wrong_role':
    case 'unauthorized':
      return _forbidden;
    case 'handoff_not_available':
      return { scenario: 'notNow', headline: 'You can’t open this here' };
    case 'billing_source_conflict': {
      const where = _store(String(data.holder ?? ''));
      return {
        scenario: 'notNow',
        headline: 'You pay for your plan elsewhere',
        line: where == null ? 'Change it where you bought it.' : `Change it in ${where}.`,
      };
    }

    case 'account_deletion_blocked':
      return {
        scenario: 'notNow',
        headline: 'Pay what you owe first',
        line: 'Then you can delete your account.',
        action: 'seeOwed',
      };
    case 'entity_conflict':
      return _taken(it);
    case 'subscription_charge_failed':
      return { scenario: 'card' };
    case 'no_payment_consent':
      return {
        scenario: 'card',
        headline: 'Add a card first',
        line: 'You need one for money habits.',
        action: 'addCard',
      };
    case 'neon:payment':
      return {
        scenario: 'card',
        headline: 'Your card wasn’t saved',
        line: 'Try again, or use another card.',
        action: 'retry',
      };
    case 'neon:nfc':
      if (reason === 'cancelled') {
        return { scenario: 'device', silent: true };
      }
      if (reason === 'off') {
        return {
          scenario: 'device',
          headline: 'NFC is off',
          line: 'Turn it on in Settings, then scan again.',
          action: 'openSettings',
        };
      }
      return { scenario: 'device' };
    case 'neon:handoff':
      return {
        scenario: 'device',
        headline: 'Your browser didn’t open',
        line: 'Try again.',
        action: 'retry',
        noSecond: true,
      };
    case 'invalid_json':
    case 'invalid_subscription_tier':
    case 'friend_request_id_required':
    case 'like_race_condition':
    case 'apple_code_rejected':
      // App bugs: logged as errors.
      return { scenario: 'unknown' };
  }

  switch (p.status) {
    case 401:
      return { scenario: 'signedOut' };
    case 402:
      return { scenario: 'card' };
    case 403:
      return _forbidden;
    case 404:
      return _gone(it);
    case 409:
      return _taken(it);
    case 410:
      return { scenario: 'gone', headline: 'This link has expired', line: 'Ask your friend for a new one.' };
    case 429:
      return {
        scenario: 'down',
        headline: 'Too many tries',
        line: `Wait ${Math.min(3600, Math.max(1, p.retryAfter ?? 30))} seconds, then try again.`,
      };
    case 502:
    case 503:
    case 504:
      return { scenario: 'down' };
    case 400:
      if (fields) return { scenario: 'fix' };
  }
  return { scenario: 'unknown' };
}
const _forbidden: Entry = { scenario: 'notNow', headline: 'You can’t do this here' };
function _gone(thing: string): Entry {
  return { scenario: 'gone', headline: `This ${thing} isn’t here any more` };
}
function _taken(thing: string): Entry {
  return {
    scenario: 'taken',
    headline: thing === 'tag' || thing === 'Strava' ? `This ${thing} is on another account` : `This ${thing} is taken`,
  };
}
function _store(source: string) {
  switch (source.toLowerCase()) {
    case 'apple':
    case 'app_store':
    case 'appstore':
      return 'the App Store';
    case 'google':
    case 'play':
    case 'google_play':
      return 'Google Play';
    case 'web':
    case 'airwallex':
      return 'LazyTax on the web';
    default:
      return null;
  }
}
