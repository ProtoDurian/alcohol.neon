import { Image, View } from 'react-native';
import type { HabitArtProps } from './types';

/**
 * An image, not a drawing: the phone decodes it beside the main thread. A canvas
 * for each row cost Android a surface and a first drawing on the main thread.
 * scripts/art.sh makes the files from Flutter's own.
 */
export function HabitArt({ asset, size = 52, radius = 12 }: HabitArtProps) {
  if (asset === habits.default)
    return (
      <View
        importantForAccessibility="no-hide-descendants"
        style={{
          width: size,
          height: size,
          backgroundColor: '#94b9a6',
          padding: size * 0.07,
          borderRadius: radius,
          overflow: 'hidden',
        }}
      >
        <Image source={asset} style={{ width: '100%', height: '100%' }} resizeMode="contain" />
      </View>
    );
  return (
    <Image
      accessible={false}
      importantForAccessibility="no-hide-descendants"
      source={asset}
      fadeDuration={0}
      style={{ width: size, height: size, borderRadius: radius }}
    />
  );
}

const habits: Record<string, number> = {
  default: require('../../assets/brand/wisp/sit.webp'),
  clean: require('../../assets/clean.webp'),
  cook: require('../../assets/cook.webp'),
  dog: require('../../assets/dog.webp'),
  gym: require('../../assets/gym.webp'),
  journal: require('../../assets/journal.webp'),
  meditate: require('../../assets/meditate.webp'),
  music: require('../../assets/music.webp'),
  offline: require('../../assets/offline.webp'),
  read: require('../../assets/read.webp'),
  run: require('../../assets/run.webp'),
  sleep: require('../../assets/sleep.webp'),
  stretch: require('../../assets/stretch.webp'),
  study: require('../../assets/study.webp'),
  wake: require('../../assets/wake.webp'),
  walk: require('../../assets/walk.webp'),
  water: require('../../assets/water.webp'),
};
const sports: Record<string, number> = {
  Balance: require('../../assets/sport_art/Balance.webp'),
  Climb: require('../../assets/sport_art/Climb.webp'),
  Court: require('../../assets/sport_art/Court.webp'),
  Cricket: require('../../assets/sport_art/Cricket.webp'),
  Cycle: require('../../assets/sport_art/Cycle.webp'),
  Dance: require('../../assets/sport_art/Dance.webp'),
  Golf: require('../../assets/sport_art/Golf.webp'),
  Hike: require('../../assets/sport_art/Hike.webp'),
  Paddle: require('../../assets/sport_art/Paddle.webp'),
  Racket: require('../../assets/sport_art/Racket.webp'),
  Row: require('../../assets/sport_art/Row.webp'),
  Run: require('../../assets/sport_art/Run.webp'),
  Sail: require('../../assets/sport_art/Sail.webp'),
  Skate: require('../../assets/sport_art/Skate.webp'),
  Ski: require('../../assets/sport_art/Ski.webp'),
  Snowboard: require('../../assets/sport_art/Snowboard.webp'),
  Snowshoe: require('../../assets/sport_art/Snowshoe.webp'),
  Soccer: require('../../assets/sport_art/Soccer.webp'),
  Step: require('../../assets/sport_art/Step.webp'),
  Surf: require('../../assets/sport_art/Surf.webp'),
  Swim: require('../../assets/sport_art/Swim.webp'),
  Walk: require('../../assets/sport_art/Walk.webp'),
  Weight: require('../../assets/sport_art/Weight.webp'),
  Wheel: require('../../assets/sport_art/Wheel.webp'),
  Workout: require('../../assets/sport_art/Workout.webp'),
};
export const habitArt = (name: string): number | undefined => (Object.hasOwn(habits, name) ? habits[name] : undefined);
export const sportArt = (name: string): number | undefined => (Object.hasOwn(sports, name) ? sports[name] : undefined);

const poses: Record<string, number> = {
  cheer: require('../../assets/brand/wisp/cheer.webp'),
  hello: require('../../assets/brand/wisp/hello.webp'),
  hold: require('../../assets/brand/wisp/hold.webp'),
  nap: require('../../assets/brand/wisp/nap.webp'),
  puzzled: require('../../assets/brand/wisp/puzzled.webp'),
  search: require('../../assets/brand/wisp/search.webp'),
  sit: require('../../assets/brand/wisp/sit.webp'),
  wave: require('../../assets/brand/wisp/wave.webp'),
};
const faces: Record<string, number> = {
  cheer: require('../../assets/brand/wisp/face/cheer.webp'),
  hello: require('../../assets/brand/wisp/face/hello.webp'),
  nap: require('../../assets/brand/wisp/face/nap.webp'),
  puzzled: require('../../assets/brand/wisp/face/puzzled.webp'),
  search: require('../../assets/brand/wisp/face/search.webp'),
  sit: require('../../assets/brand/wisp/face/sit.webp'),
  wave: require('../../assets/brand/wisp/face/wave.webp'),
};
/** A still Wisp on the floor of its box, as Flutter aligns it: lying, they are wide and low. */
export function WispPicture({ pose, height = 200 }: { pose: string; height?: number }) {
  return (
    <View style={{ height, justifyContent: 'flex-end' }}>
      <Image
        accessible={false}
        source={wispPicture(pose)}
        resizeMode="contain"
        style={{ width: '100%', maxHeight: height, aspectRatio: pose.includes('nap') ? 520 / 189 : 366 / 400 }}
      />
    </View>
  );
}
export function wispPicture(path: string) {
  const key = path.split('/').pop()?.replace('.webp', '') ?? 'sit';
  return path.includes('/face/') ? faces[key] : poses[key];
}
