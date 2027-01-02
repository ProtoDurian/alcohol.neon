import { expect, test } from 'bun:test';
import { buildRows, buildText } from '../src/features/dev/buildInfo';

const app = { version: '1.85.1', build: '204', id: 'cloud.durian.pichu.alcohol.neon.app' };
const commit = '27df809b221036a50603c5a19f9ea844f152cb96';
const stamp = { commit, branch: 'feat/expo-sloth', time: '2027-01-02T17:30:00Z' };
const shown = (...rest: Parameters<typeof buildRows>) =>
  Object.fromEntries(buildRows(...rest).map(row => [row.label, row.value]));

test('The page names the app, the branch and seven letters of the commit', () => {
  const rows = shown(app, stamp, 'Asia/Singapore');
  expect(rows).toMatchObject({
    'Made with': 'Expo',
    Version: '1.85.1',
    Build: '204',
    App: 'pichu',
    Branch: 'feat/expo-sloth',
    Commit: '27df809',
  });
  expect(Object.keys(rows)).toHaveLength(7);
});
test("The build time is the phone's: in Singapore it is the next day", () => {
  expect(shown(app, stamp, 'Asia/Singapore')['Built at']).toMatch(/3.*2027.*1:30/);
  expect(shown(app, stamp, 'UTC')['Built at']).toMatch(/2.*2027.*(5|17):30/);
});
test('A copy has the whole commit and the whole app id', () => {
  const text = buildText(buildRows(app, stamp));
  expect(text).toContain(`Commit: ${commit}\n`);
  expect(text).toContain('App: pichu (cloud.durian.pichu.alcohol.neon.app)\n');
  expect(text.split('\n')).toHaveLength(7);
});
test('Without a commit it is a local build', () => {
  for (const none of [undefined, {}, { commit: '', branch: '', time: 'soon' }]) {
    const rows = buildRows(app, none);
    expect(rows.map(row => row.label)).toEqual(['Made with', 'Version', 'Build', 'App', 'Commit']);
    expect(buildText(rows)).toEndWith('Commit: local build');
  }
});
