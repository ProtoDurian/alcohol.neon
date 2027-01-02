export const stepDuration = 280;
export function usernameWisp(ios: boolean, top: number) {
  return ios ? { width: 118, top: top + 16, right: 0 } : { width: 136, top: top - 2, right: 4 };
}

export function hillPosition(width: number, code: boolean, keyboardTop: number, formBottom: number) {
  const size = width * (code ? 0.411 : 0.4756);
  const crest = Math.max(keyboardTop - 20, formBottom + 8 + (size * 298) / 860 - 4);
  const hidden = crest + 4 - (size * 150) / 860 > keyboardTop - 4;
  return { size, crest, hidden };
}

export const stepCurves = {
  enter: [0.215, 0.61, 0.355, 1],
  // The outgoing step runs easeInCubic backwards.
  leave: [0.325, 0.81, 0.45, 0.945],
} as const;

export function codeBox(index: number, count: number, focused: boolean, bad: boolean, small: boolean) {
  const on = focused && index === Math.min(count, 5);
  return {
    on,
    height: small ? 54 : 60,
    marginLeft: index === 3 ? 12 : 0,
    borderWidth: (bad ? 1.5 : 1) + Number(on),
  };
}

// The code step's troubles, as Flutter names them (lib/auth/email_flow.dart).
type CodeIssue = 'wrong' | 'expired' | 'tooManyTries' | 'locked' | 'offline' | 'failed' | 'tooManySent';
type CodeAction = 'Send code' | 'Send a new code' | 'Check code again';

/**
 * Which trouble the sign-in's answer means. [offline] is the text it uses when the phone is offline;
 * an answer it does not know is a failure.
 */
export function codeIssue(message: string | undefined, offline?: string): CodeIssue | undefined {
  if (!message) return undefined;
  if (message === offline) return 'offline';
  if (message.includes('Wrong code')) return 'wrong';
  // "Send a new code." stands for Logto not knowing the code any more.
  if (message.includes('expired') || message === 'Send a new code.') return 'expired';
  if (message.includes('Too many tries')) return 'tooManyTries';
  if (message.includes('Too many attempts')) return 'locked';
  if (message.includes('Too many codes')) return 'tooManySent';
  return 'failed';
}

/** What Wisp says about it. */
export function codeWord(issue: CodeIssue, unsent: boolean) {
  switch (issue) {
    case 'wrong':
      return 'Wrong code.';
    case 'expired':
      return 'Code ran out.';
    case 'tooManyTries':
      return 'Too many tries.';
    case 'locked':
      return 'Locked 1 hour.';
    case 'offline':
      return "You're offline.";
    case 'tooManySent':
      return 'Wait 10 minutes.';
    default:
      return unsent ? "It didn't send." : "That didn't work.";
  }
}

/** The red line under the boxes when Wisp has no room, and what a screen reader hears in his place. */
export function codeLine(issue: CodeIssue, unsent: boolean, apple: boolean) {
  switch (issue) {
    case 'wrong':
      return 'Wrong code. Try again.';
    case 'expired':
      return 'Code expired. Get a new one.';
    case 'tooManyTries':
      return 'Too many tries. Get a new code.';
    case 'locked':
      return `Locked for 1 hour. Try ${apple ? 'Apple or Google' : 'Google'}.`;
    case 'offline':
      return 'You’re offline. Try again.';
    case 'tooManySent':
      return 'Too many codes. Wait 10 minutes.';
    default:
      return unsent ? 'Couldn’t send the code. Try again.' : 'Something went wrong. Try again.';
  }
}

/** The quiet hint under the boxes while Wisp says "Locked 1 hour." */
export function codeHint(apple: boolean) {
  return `Try ${apple ? 'Apple or Google' : 'Google'} instead.`;
}

/** The button under the boxes, if the trouble has one. */
export function codeAction(issue: CodeIssue | undefined, unsent: boolean): CodeAction | undefined {
  if (!issue) return undefined;
  if (unsent && issue !== 'locked') return 'Send code';
  if (issue === 'expired' || issue === 'tooManyTries') return 'Send a new code';
  if (issue === 'offline' || issue === 'failed') return 'Check code again';
  return undefined;
}

/** The code can't be used: only a new one helps. */
export function codeDead(issue: CodeIssue | undefined) {
  return issue === 'expired' || issue === 'tooManyTries' || issue === 'locked';
}

/** Whether the foot of the step offers a new code. */
export function codeResend(issue: CodeIssue | undefined, unsent: boolean) {
  return !unsent && !codeDead(issue) && issue !== 'tooManySent';
}

export function validEmail(email: string) {
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim());
}

export function resendTime(seconds: number) {
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;
}

export function logoTaps(previous: { last: number; taps: number }, now: number) {
  const count = now - previous.last >= 2000 ? 1 : previous.taps + 1;
  return { last: now, taps: count === 7 ? 0 : count };
}
