import { expect, test } from 'bun:test';
import { isValidUsername, usernameProblem } from '../src/auth/usernameRules';
import { logoTaps, resendTime, validEmail } from '../src/ui/signInRules';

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
