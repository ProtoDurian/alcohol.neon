const activities: Record<string, [string, string]> = {
  AlpineSki: ['Ski', 'Alpine skiing'],
  BackcountrySki: ['Ski', 'Backcountry skiing'],
  Badminton: ['Racket', 'Badminton'],
  Basketball: ['Court', 'Basketball'],
  Canoeing: ['Paddle', 'Canoeing'],
  Cricket: ['Cricket', 'Cricket'],
  Crossfit: ['Workout', 'CrossFit'],
  Dance: ['Dance', 'Dance'],
  EBikeRide: ['Cycle', 'E-bike ride'],
  Elliptical: ['Step', 'Elliptical'],
  EMountainBikeRide: ['Cycle', 'E-mountain bike ride'],
  Golf: ['Golf', 'Golf'],
  GravelRide: ['Cycle', 'Gravel ride'],
  Handcycle: ['Wheel', 'Handcycle'],
  HighIntensityIntervalTraining: ['Workout', 'HIIT workout'],
  Hike: ['Hike', 'Hike'],
  IceSkate: ['Skate', 'Ice skating'],
  InlineSkate: ['Skate', 'Inline skating'],
  Kayaking: ['Paddle', 'Kayaking'],
  Kitesurf: ['Sail', 'Kitesurfing'],
  MountainBikeRide: ['Cycle', 'Mountain bike ride'],
  NordicSki: ['Ski', 'Nordic skiing'],
  Padel: ['Racket', 'Padel'],
  PhysicalTherapy: ['Balance', 'Physical therapy'],
  Pickleball: ['Racket', 'Pickleball'],
  Pilates: ['Balance', 'Pilates'],
  Racquetball: ['Racket', 'Racquetball'],
  Ride: ['Cycle', 'Ride'],
  RockClimbing: ['Climb', 'Rock climbing'],
  RollerSki: ['Ski', 'Roller skiing'],
  Rowing: ['Row', 'Rowing'],
  Run: ['Run', 'Run'],
  Sail: ['Sail', 'Sailing'],
  Skateboard: ['Skate', 'Skateboarding'],
  Snowboard: ['Snowboard', 'Snowboarding'],
  Snowshoe: ['Snowshoe', 'Snowshoeing'],
  Soccer: ['Soccer', 'Soccer'],
  Squash: ['Racket', 'Squash'],
  StairStepper: ['Step', 'Stair stepper'],
  StandUpPaddling: ['Paddle', 'Stand-up paddling'],
  Surfing: ['Surf', 'Surfing'],
  Swim: ['Swim', 'Swim'],
  TableTennis: ['Racket', 'Table tennis'],
  Tennis: ['Racket', 'Tennis'],
  TrailRun: ['Run', 'Trail run'],
  Velomobile: ['Cycle', 'Velomobile'],
  VirtualRide: ['Cycle', 'Virtual ride'],
  VirtualRow: ['Row', 'Virtual rowing'],
  VirtualRun: ['Run', 'Virtual run'],
  Volleyball: ['Court', 'Volleyball'],
  Walk: ['Walk', 'Walk'],
  WeightTraining: ['Weight', 'Weight training'],
  Wheelchair: ['Wheel', 'Wheelchair'],
  Windsurf: ['Sail', 'Windsurfing'],
  Workout: ['Workout', 'Workout'],
  Yoga: ['Balance', 'Yoga'],
};
export const knownActivities = Object.keys(activities);
const popular = ['Run', 'TrailRun', 'Walk', 'Hike', 'Ride', 'Swim', 'WeightTraining', 'Workout', 'Yoga'];
export function activityFamily(type: string) {
  return Object.hasOwn(activities, type) ? activities[type][0] : null;
}
export function activityLabel(type: string) {
  if (Object.hasOwn(activities, type)) return activities[type][1];
  return type
    .replace(/(?<=[a-z])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])/g, ' ')
    .split(' ')
    .map((word, i) => (i && word.length > 1 ? word.toLowerCase() : word))
    .join(' ');
}
export function orderActivities(types: Iterable<string>) {
  const all = new Set(types);
  const first = popular.filter(type => all.delete(type));
  const rest = [...all].sort((a, b) => activityLabel(a).localeCompare(activityLabel(b), 'en'));
  return [...first, ...rest];
}
function normalize(value: string) {
  return value.toLowerCase().replace(/[\s-]/g, '');
}
export function activityMatches(type: string, query: string) {
  const q = normalize(query);
  return [type, activityLabel(type), activityFamily(type) === 'Cycle' ? 'bike' : ''].some(value =>
    normalize(value).includes(q),
  );
}
export const stravaPluginKey = 'strava';
function strings(items: unknown) {
  return Array.isArray(items) ? items.filter((v): v is string => typeof v === 'string') : [];
}
export function sportTypesFromSchema(schema?: string | null) {
  try {
    return orderActivities(strings(JSON.parse(schema ?? '').properties.sportTypes.items.enum));
  } catch {
    return [];
  }
}
export function sportTypesFromSettings(settings?: string | null) {
  try {
    return strings(JSON.parse(settings ?? '').sportTypes);
  } catch {
    return [];
  }
}
export function encodeStravaSettings(sportTypes: string[]) {
  return JSON.stringify({ sportTypes });
}
