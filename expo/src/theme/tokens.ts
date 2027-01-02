import type { TextStyle } from 'react-native';

export const appColour = 'Sky';
export const appColors = {
  brandTeal: '#1b5453',
  money: '#059669',
  moneyDark: '#34d399',
  freeze: '#2563eb',
  freezeDark: '#60a5fa',
  streak: '#f59e0b',
  best: '#eab308',
  vacation: '#ca8a04',
  fail: '#dc2626',
};
export const habitPalette = ['#f97316', '#8b5cf6', '#10b981', '#3b82f6', '#ec4899', '#eab308', '#14b8a6', '#f43f5e'];
const cardGradients = [
  ['#3b82f6', '#818cf8', '#a855f7'],
  ['#34d399', '#2dd4bf', '#22d3ee'],
  ['#fb923c', '#e879f9', '#8b5cf6'],
  ['#ec4899', '#fb7185', '#fb923c'],
];
export function gradientFor(id?: string | null) {
  let hash = 0;
  for (let i = 0; i < (id?.length ?? 0); i++) hash = (Math.imul(31, hash) + (id?.charCodeAt(i) ?? 0)) >>> 0;
  return cardGradients[hash % cardGradients.length];
}
const paperLight = {
  background: '#fff3de',
  glass: '#fffcf4',
  ink: '#513523',
  pop: '#b3e3ff',
  flame: '#944c23',
  link: '#235b82',
  warmGlow: '#ffe4b1',
  coolGlow: '#d4efff',
  accent: '#416078',
  onAccent: '#ffffff',
  dash: '#a8937f',
  primary: '#171717',
  onPrimary: '#fafafa',
  primaryContainer: '#f5f5f5',
  onPrimaryContainer: '#171717',
  secondary: '#f5f5f5',
  onSecondary: '#171717',
  tertiaryContainer: '#d1fae5',
  onTertiaryContainer: '#064e3b',
  error: '#dc2626',
  onError: '#ffffff',
  errorContainer: '#fee2e2',
  onErrorContainer: '#7f1d1d',
  surfaceContainerLow: '#fafafa',
  surfaceContainer: '#f5f5f5',
  surfaceContainerHigh: '#f0f0f0',
  surfaceContainerHighest: '#eaeaea',
  outline: '#d9d9d9',
  outlineVariant: '#e5e5e5',
  shadow: '#00000014',
  highlight: '#ffffffe6',
  edge: '#0000000f',
  separator: '#3c3c4324',
  track: '#00000014',
  raisedError: '#b91c1c',
  environment: '#3c3c43d9',
  rim: '#ffffff',
  dark: false,
};
const paperDark = {
  background: '#262638',
  glass: '#363647',
  ink: '#fff3e2',
  pop: '#215078',
  flame: '#ffc078',
  link: '#b3e3ff',
  warmGlow: '#503125',
  coolGlow: '#203451',
  accent: '#85caff',
  onAccent: '#132f45',
  dash: '#8d8898',
  primary: '#e5e5e5',
  onPrimary: '#171717',
  primaryContainer: '#262626',
  onPrimaryContainer: '#fafafa',
  secondary: '#262626',
  onSecondary: '#fafafa',
  tertiaryContainer: '#064e3b',
  onTertiaryContainer: '#d1fae5',
  error: '#f87171',
  onError: '#450a0a',
  errorContainer: '#7f1d1d',
  onErrorContainer: '#fecaca',
  surfaceContainerLow: '#141414',
  surfaceContainer: '#1c1c1c',
  surfaceContainerHigh: '#262626',
  surfaceContainerHighest: '#303030',
  outline: '#333333',
  outlineVariant: '#242424',
  shadow: '#00000033',
  highlight: '#ffffff1a',
  edge: '#ffffff1a',
  separator: '#ffffff1a',
  track: '#ffffff1f',
  raisedError: '#ffa3a3',
  environment: '#ebebf5b3',
  rim: '#ffffff2b',
  dark: true,
};
export function alpha(color: string, opacity: number) {
  return (
    color.slice(0, 7) +
    Math.round(255 * opacity)
      .toString(16)
      .padStart(2, '0')
  );
}
function tokens(p: typeof paperLight) {
  const muted = `#${[1, 3, 5]
    .map(i => {
      const a = parseInt(p.glass.slice(i, i + 2), 16);
      const b = parseInt(p.ink.slice(i, i + 2), 16);
      return Math.round(a + (b - a) * 0.83)
        .toString(16)
        .padStart(2, '0');
    })
    .join('')}`;
  return {
    ...p,
    muted,
    fill: alpha(p.glass, 0.81),
    strongFill: alpha(p.glass, 0.88),
    sheet: alpha(p.glass, 0.97),
    surface: p.glass,
    surfaceContainerLowest: p.glass,
    onSurface: p.ink,
    onSurfaceVariant: muted,
    tertiary: p.accent,
    onTertiary: p.onAccent,
    text: p.ink,
    warm: p.warmGlow,
    cool: p.coolGlow,
  };
}
export const light = tokens(paperLight);
export const dark = tokens(paperDark);
export const paperTints = {
  sky: ['#d4efff', '#235b82', '#215078', '#b3e3ff'],
  amber: ['#ffe4b1', '#944c23', '#5d3a29', '#ffc078'],
  rose: ['#fbdcd2', '#a03a2c', '#5f3338', '#ffb9b2'],
  sand: ['#eee3d1', '#6f5747', '#4c4c5f', '#ddd3c8'],
  strava: ['#e04400', '#ffffff', '#c93d00', '#ffffff'],
};
export const glassMotion = { fast: 220, slow: 480, curve: [0.22, 1, 0.36, 1] as const };
export const hand = { fontFamily: 'Gaegu-Bold', letterSpacing: -0.6 };
function type(
  fontSize: number,
  lineHeight: number,
  letterSpacing: number,
  fontWeight: TextStyle['fontWeight'] = '400',
) {
  return { fontSize, lineHeight, letterSpacing, fontWeight };
}
export const textTheme = {
  displayLarge: type(57, 64, -0.8),
  displayMedium: type(45, 52, -0.6),
  displaySmall: type(36, 44, -0.5),
  headlineLarge: type(32, 40, -0.5),
  headlineMedium: type(28, 36, -0.4),
  headlineSmall: type(24, 32, -0.3),
  titleLarge: type(22, 28, -0.3),
  titleMedium: type(16, 24, -0.2, '500'),
  titleSmall: type(14, 20, -0.1, '500'),
  bodyLarge: type(16, 24, -0.2),
  bodyMedium: type(14, 20, -0.1),
  bodySmall: type(12, 16, 0),
  labelLarge: type(14, 20, -0.1, '500'),
  labelMedium: type(12, 16, 0, '500'),
  labelSmall: type(11, 16, 0, '500'),
};
