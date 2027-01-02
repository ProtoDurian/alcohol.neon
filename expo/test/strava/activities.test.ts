import { expect, test } from 'bun:test';
import {
  activityFamily,
  activityLabel,
  activityMatches,
  encodeStravaSettings,
  knownActivities,
  orderActivities,
  sportTypesFromSchema,
  sportTypesFromSettings,
} from '../../src/features/strava/activities';
import { stravaResultFromUri } from '../../src/features/strava/stravaLink';

test('56 sports, 25 families and readable unknown names', () => {
  expect(knownActivities.length).toBe(56);
  expect(new Set(knownActivities.map(activityFamily)).size).toBe(25);
  for (const [type, label] of Object.entries({
    Crossfit: 'CrossFit',
    EMountainBikeRide: 'E-mountain bike ride',
    StandUpPaddling: 'Stand-up paddling',
    VirtualRow: 'Virtual rowing',
    Sail: 'Sailing',
    SnowKite: 'Snow kite',
    Run: 'Run',
    TrailRun: 'Trail run',
    EBikeRide: 'E-bike ride',
    HighIntensityIntervalTraining: 'HIIT workout',
  }))
    expect(activityLabel(type)).toBe(label);
  expect(activityFamily('SnowKite')).toBeNull();
});
test('popular first then by shown name', () => {
  expect(orderActivities(['Yoga', 'Badminton', 'AlpineSki', 'Run', 'Crossfit', 'TrailRun'])).toEqual([
    'Run',
    'TrailRun',
    'Yoga',
    'AlpineSki',
    'Badminton',
    'Crossfit',
  ]);
  expect(orderActivities(['Hike', 'HighIntensityIntervalTraining', 'Golf'])).toEqual([
    'Hike',
    'Golf',
    'HighIntensityIntervalTraining',
  ]);
});
test('search names, keys and bike ignoring case, spaces and hyphens', () => {
  const find = (query: string) => knownActivities.filter(type => activityMatches(type, query));
  expect(find('run')).toEqual(['Run', 'TrailRun', 'VirtualRun']);
  expect(find('chess')).toEqual([]);
  expect(find('bike')).toEqual([
    'EBikeRide',
    'EMountainBikeRide',
    'GravelRide',
    'MountainBikeRide',
    'Ride',
    'Velomobile',
    'VirtualRide',
  ]);
  for (const query of ['e-bike', 'E bike', 'EBIKE']) expect(find(query)).toContain('EBikeRide');
  expect(find('standup')).toEqual(['StandUpPaddling']);
  expect(find('hiit')).toEqual(['HighIntensityIntervalTraining']);
  expect(find('weighttr')).toEqual(['WeightTraining']);
});
test('manifest and settings JSON', () => {
  const schema = JSON.stringify({
    properties: { sportTypes: { items: { enum: ['AlpineSki', 'Ride', 'Run', 'TrailRun', 'Yoga'] } } },
  });
  expect(sportTypesFromSchema(schema)).toEqual(['Run', 'TrailRun', 'Ride', 'Yoga', 'AlpineSki']);
  expect(sportTypesFromSchema('not json')).toEqual([]);
  expect(sportTypesFromSchema(null)).toEqual([]);
  const settings = encodeStravaSettings(['Run', 'TrailRun']);
  expect(settings).toBe('{"sportTypes":["Run","TrailRun"]}');
  expect(sportTypesFromSettings(settings)).toEqual(['Run', 'TrailRun']);
  expect(sportTypesFromSettings('{}')).toEqual([]);
});
test('OAuth results and unrelated links', () => {
  const parse = (link: string) => stravaResultFromUri(link, 'test');
  for (const result of ['connected', 'denied', 'scope_missing', 'athlete_taken', 'expired', 'error'] as const)
    expect(parse(`test://strava?result=${result}`)).toBe(result);
  expect(parse('test://strava?result=new_thing')).toBe('error');
  expect(parse('test://strava')).toBe('error');
  expect(parse('test://callback?code=abc')).toBeNull();
  expect(parse('other://strava?result=connected')).toBeNull();
  expect(parse('https://tag.test/t/abc')).toBeNull();
});

test('every activity family has bundled artwork', async () => {
  for (const family of new Set(knownActivities.map(activityFamily))) {
    expect(await Bun.file(new URL(`../../assets/sport_art/${family}.webp`, import.meta.url)).exists()).toBeTrue();
  }
});
