const rules = [
  { key: 'dog', label: 'Dog walk', words: ['dog', 'pup', 'puppy'] },
  { key: 'offline', label: 'No phone', words: ['phone', 'offline', 'unplug', 'scrolling', 'screen'] },
  { key: 'run', label: 'Run', words: ['run', 'running', 'jog', 'jogging', 'sprint', '5k', 'marathon'] },
  { key: 'gym', label: 'Gym', words: ['gym', 'workout', 'weight', 'strength', 'lift', 'lifting'] },
  { key: 'meditate', label: 'Meditate', words: ['meditate', 'meditation', 'mindfulness', 'breathe', 'breathing'] },
  { key: 'study', label: 'Study', words: ['study', 'studying', 'learn', 'learning', 'homework', 'lesson'] },
  { key: 'stretch', label: 'Stretch', words: ['stretch', 'stretching', 'yoga', 'mobility', 'pilates'] },
  { key: 'clean', label: 'Clean', words: ['clean', 'cleaning', 'tidy', 'sweep', 'vacuum', 'laundry'] },
  { key: 'walk', label: 'Walk', words: ['walk', 'walking', 'hike', 'hiking', 'stroll', 'step'] },
  { key: 'read', label: 'Read', words: ['read', 'reading', 'book', 'chapter', 'page'] },
  { key: 'water', label: 'Water', words: ['drink', 'water', 'hydrate', 'hydration'] },
  { key: 'journal', label: 'Journal', words: ['journal', 'journaling', 'diary', 'write', 'writing', 'gratitude'] },
  { key: 'music', label: 'Music', words: ['music', 'piano', 'guitar', 'violin', 'sing', 'singing', 'drum'] },
  { key: 'wake', label: 'Wake early', words: ['wake', 'waking', 'sunrise', 'alarm'] },
  { key: 'sleep', label: 'Sleep', words: ['sleep', 'sleeping', 'bed', 'bedtime', 'nap'] },
  { key: 'cook', label: 'Cook', words: ['cook', 'cooking', 'bake', 'baking', 'meal', 'dinner', 'lunch'] },
];
const fallback = { key: 'default', label: 'Sloth', words: [] };
export const habitPictureKeys = [
  'walk',
  'read',
  'water',
  'journal',
  'run',
  'gym',
  'sleep',
  'meditate',
  'study',
  'stretch',
  'cook',
  'offline',
  'dog',
  'music',
  'clean',
  'wake',
  'default',
];
export function pictureByKey(key?: string | null) {
  return key === 'default' ? fallback : rules.find(rule => rule.key === key);
}
export function suggestPicture(name: string) {
  const words = new Set<string>();
  for (const word of name.toLowerCase().split(/[^\p{L}\p{N}]+/u)) {
    words.add(word);
    if (word.endsWith('s')) words.add(word.slice(0, -1));
  }
  return rules.find(rule => rule.words.some(word => words.has(word)))?.key ?? 'default';
}
export function shownPicture(key?: string | null, name?: string | null) {
  return key ? (pictureByKey(key)?.key ?? 'default') : suggestPicture(name ?? '');
}
