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
