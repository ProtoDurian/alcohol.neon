import { Canvas, Fill, ImageShader, RadialGradient, type SkImage, useImage, vec } from '@shopify/react-native-skia';
import { memo } from 'react';
import { Image, type ImageStyle, StyleSheet, useWindowDimensions, View } from 'react-native';

import { usePaper } from '../theme';

export { hand, usePaper } from '../theme';

const grain = require('../../assets/grain.png');
// Kept, so only the first page of a run waits for it.
let loadedGrain: SkImage | null = null;

/** The paper grain of a card or button. A picture is as big as its file unless told otherwise. */
export function Grain({ opacity, style }: { opacity: number; style?: ImageStyle }) {
  return (
    <Image
      source={grain}
      resizeMode="repeat"
      style={[StyleSheet.absoluteFill, { width: '100%', height: '100%', opacity }, style]}
    />
  );
}

export const Paper = memo(function Paper() {
  const { width, height } = useWindowDimensions();
  const p = usePaper();
  const image = useImage(loadedGrain ? null : grain);
  loadedGrain ??= image;
  return (
    <View
      pointerEvents="none"
      renderToHardwareTextureAndroid
      shouldRasterizeIOS
      style={[StyleSheet.absoluteFill, { backgroundColor: p.background }]}
      importantForAccessibility="no-hide-descendants"
    >
      <Canvas style={StyleSheet.absoluteFill}>
        <Fill>
          <RadialGradient c={vec(width * 0.05, height * 0.72)} r={width * 0.9} colors={[p.warm, `${p.warm}00`]} />
        </Fill>
        <Fill>
          <RadialGradient c={vec(width * 0.98, height * 0.21)} r={width * 0.8} colors={[p.cool, `${p.cool}00`]} />
        </Fill>
        {loadedGrain && (
          <Fill>
            <ImageShader image={loadedGrain} fit="none" tx="repeat" ty="repeat" transform={[{ scale: 0.5 }]} />
          </Fill>
        )}
      </Canvas>
    </View>
  );
});
