import { expect, test } from 'bun:test';
import { isValidUsername, usernameProblem } from '../src/auth/usernameRules';
import {
  codeBox,
  hillPosition,
  logoTaps,
  resendTime,
  stepCurves,
  stepDuration,
  usernameWisp,
  validEmail,
} from '../src/ui/signInRules';

test('the username cheer sits in the top right of each safe area', () => {
  expect(usernameWisp(false, 40)).toEqual({ width: 136, right: 4, top: 38 });
  expect(usernameWisp(true, 40)).toEqual({ width: 118, right: 0, top: 56 });
});

test('the keyboard lifts the hill and a crowded form hides Wisp', () => {
  const email = hillPosition(412, false, 615, 300);
  expect(email.crest + 4 - (email.size * 448) / 860).toBeCloseTo(496.93);
  expect(hillPosition(412, true, 915 * 0.66, 300).crest).toBeCloseTo(583.9);
  expect(hillPosition(412, false, 400, 380).hidden).toBe(true);
});

test('the code row has a wider middle gap and keeps the last digit active', () => {
  expect(codeBox(3, 3, true, true, false)).toEqual({ on: true, height: 60, marginLeft: 12, borderWidth: 2.5 });
  expect(codeBox(5, 6, true, false, true)).toEqual({ on: true, height: 54, marginLeft: 0, borderWidth: 2 });
  expect(codeBox(1, 1, false, true, false).borderWidth).toBe(1.5);
  expect(codeBox(0, 1, true, false, false).borderWidth).toBe(1);
});

test('the outgoing slide reverses the cubic curve over the same 280 ms', () => {
  expect(stepDuration).toBe(280);
  expect(stepCurves.leave).toEqual([0.325, 0.81, 0.45, 0.945]);
  expect(stepCurves.enter).toEqual([0.215, 0.61, 0.355, 1]);
});

test('username rules keep case and distinguish an empty field from an invalid name', () => {
  const cases = [
    ['', null],
    ['sa', 'Use at least 3 characters.'],
    ['sam', null],
    ['Sam_1', null],
    ['_sam', null],
    ['1sam', 'Start with a letter or _.'],
    ['sam runs', 'Use letters, numbers or _ only.'],
    ['sám', 'Use letters, numbers or _ only.'],
    ['a'.repeat(20), null],
    ['a'.repeat(21), 'Use 20 characters or fewer.'],
  ] as const;
  for (const [name, error] of cases) {
    expect(usernameProblem(name)).toBe(error);
    expect(isValidUsername(name)).toBe(name.length > 0 && error === null);
  }
});

test('email shape and resend clock', () => {
  expect(validEmail('  a@example.test  ')).toBe(true);
  expect(validEmail('a@example')).toBe(false);
  expect(validEmail('a b@example.test')).toBe(false);
  expect(resendTime(65)).toBe('1:05');
  expect(resendTime(0)).toBe('0:00');
});

test('the seventh tap opens the menu and a two second pause resets the count', () => {
  let state = { last: 0, taps: 0 };
  for (let i = 1; i <= 7; i++) {
    state = logoTaps(state, i * 100);
    expect(state.taps).toBe(i % 7);
  }
  expect(logoTaps({ last: 100, taps: 6 }, 2100).taps).toBe(1);
});
