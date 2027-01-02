import { Canvas, Fill, ImageShader, type SkImage, useImage } from '@shopify/react-native-skia';
import { memo } from 'react';
import { Image, type ImageStyle, StyleSheet, useWindowDimensions, View } from 'react-native';

import { usePaper } from '../theme';

export { usePaper } from '../theme';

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

const glow = (color: string, x: number, y: number, r: number) =>
  `radial-gradient(circle ${r}px at ${x}px ${y}px, ${color}, ${color}00)`;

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
      style={[
        StyleSheet.absoluteFill,
        {
          backgroundColor: p.background,
          // The view draws these itself: a canvas has its surface one frame after the page opens.
          backgroundImage: [
            glow(p.cool, width * 0.98, height * 0.21, width * 0.8),
            glow(p.warm, width * 0.05, height * 0.72, width * 0.9),
          ].join(', '),
        },
      ]}
      importantForAccessibility="no-hide-descendants"
    >
      {/* Not before its picture: Android draws a canvas of the whole page on the main thread, also an empty one. */}
      {loadedGrain && (
        <Canvas style={StyleSheet.absoluteFill}>
          <Fill>
            <ImageShader image={loadedGrain} fit="none" tx="repeat" ty="repeat" transform={[{ scale: 0.5 }]} />
          </Fill>
        </Canvas>
      )}
    </View>
  );
});
