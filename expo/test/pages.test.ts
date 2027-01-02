import { expect, test } from 'bun:test';
import { readdirSync, readFileSync } from 'node:fs';
import { sheetPages } from '../src/ui/landing';

const app = `${import.meta.dir}/../app`;

test('Every sheet has its page', () => {
  const files = readdirSync(app);
  expect(sheetPages.filter(name => !files.includes(`${name}.tsx`))).toEqual([]);
});

test('Signed out, the app opens the gate: no free page has a name as short', () => {
  const layout = readFileSync(`${app}/_layout.tsx`, 'utf8');
  const free = layout.slice(layout.indexOf('guard={!ready}'), layout.indexOf('</Stack>'));
  const names = [...free.matchAll(/<Stack\.Screen name="([^"]+)"/g)].map(found => found[1] ?? '');
  expect(names.length).toBeGreaterThan(1);
  expect(names.filter(name => name.length <= 'gate'.length)).toEqual(['gate']);
});
