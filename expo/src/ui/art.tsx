import { Canvas, ImageSVG, useSVG } from '@shopify/react-native-skia';
import { Asset } from 'expo-asset';
import type { HabitArtProps } from './types';

export function HabitArt({ asset, size = 52 }: HabitArtProps) {
  const svg = useSVG(Asset.fromModule(asset).uri || asset);
  return (
    <Canvas
      style={{ width: size, height: size, borderRadius: 12, overflow: 'hidden' }}
      importantForAccessibility="no-hide-descendants"
    >
      <ImageSVG svg={svg} x={0} y={0} width={size} height={size} />
    </Canvas>
  );
}

const habits: Record<string, number> = {};
const sports: Record<string, number> = {};
export const habitArt = (name: string): number | undefined => habits[name];
export const sportArt = (name: string): number | undefined => sports[name];
