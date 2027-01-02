import { Canvas, Group, ImageSVG, useSVG } from '@shopify/react-native-skia';
import { Asset } from 'expo-asset';
import { Image, View } from 'react-native';
import type { HabitArtProps } from './types';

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
  return <SvgArt asset={asset} size={size} radius={radius} />;
}

function SvgArt({ asset, size, radius }: { asset: number; size: number; radius: number }) {
  const svg = useSVG(Asset.fromModule(asset).uri || asset);
  return (
    <Canvas
      style={{ width: size, height: size, borderRadius: radius, overflow: 'hidden' }}
      importantForAccessibility="no-hide-descendants"
    >
      {/* Skia draws these at the 60 points the file says, whatever size is asked: scale them, or they are cut off. */}
      <Group transform={[{ scale: size / 60 }]}>
        <ImageSVG svg={svg} x={0} y={0} width={60} height={60} />
      </Group>
    </Canvas>
  );
}

const habits: Record<string, number> = {
  default: require('../../assets/brand/wisp/sit.webp'),
  clean: require('../../assets/clean.svg'),
  cook: require('../../assets/cook.svg'),
  dog: require('../../assets/dog.svg'),
  gym: require('../../assets/gym.svg'),
  journal: require('../../assets/journal.svg'),
  meditate: require('../../assets/meditate.svg'),
  music: require('../../assets/music.svg'),
  offline: require('../../assets/offline.svg'),
  read: require('../../assets/read.svg'),
  run: require('../../assets/run.svg'),
  sleep: require('../../assets/sleep.svg'),
  stretch: require('../../assets/stretch.svg'),
  study: require('../../assets/study.svg'),
  wake: require('../../assets/wake.svg'),
  walk: require('../../assets/walk.svg'),
  water: require('../../assets/water.svg'),
};
const sports: Record<string, number> = {
  Balance: require('../../assets/sport_art/Balance.svg'),
  Climb: require('../../assets/sport_art/Climb.svg'),
  Court: require('../../assets/sport_art/Court.svg'),
  Cricket: require('../../assets/sport_art/Cricket.svg'),
  Cycle: require('../../assets/sport_art/Cycle.svg'),
  Dance: require('../../assets/sport_art/Dance.svg'),
  Golf: require('../../assets/sport_art/Golf.svg'),
  Hike: require('../../assets/sport_art/Hike.svg'),
  Paddle: require('../../assets/sport_art/Paddle.svg'),
  Racket: require('../../assets/sport_art/Racket.svg'),
  Row: require('../../assets/sport_art/Row.svg'),
  Run: require('../../assets/sport_art/Run.svg'),
  Sail: require('../../assets/sport_art/Sail.svg'),
  Skate: require('../../assets/sport_art/Skate.svg'),
  Ski: require('../../assets/sport_art/Ski.svg'),
  Snowboard: require('../../assets/sport_art/Snowboard.svg'),
  Snowshoe: require('../../assets/sport_art/Snowshoe.svg'),
  Soccer: require('../../assets/sport_art/Soccer.svg'),
  Step: require('../../assets/sport_art/Step.svg'),
  Surf: require('../../assets/sport_art/Surf.svg'),
  Swim: require('../../assets/sport_art/Swim.svg'),
  Walk: require('../../assets/sport_art/Walk.svg'),
  Weight: require('../../assets/sport_art/Weight.svg'),
  Wheel: require('../../assets/sport_art/Wheel.svg'),
  Workout: require('../../assets/sport_art/Workout.svg'),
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
