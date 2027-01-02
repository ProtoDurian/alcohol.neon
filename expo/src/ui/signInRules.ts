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
