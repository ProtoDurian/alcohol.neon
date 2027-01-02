import { Canvas, Fill, RadialGradient, vec } from '@shopify/react-native-skia';
import { memo } from 'react';
import { Image, StyleSheet, useWindowDimensions, View } from 'react-native';

import { usePaper } from '../theme';

export { hand, usePaper } from '../theme';
export const card = {
  shadowColor: '#14304a',
  shadowOpacity: 0.25,
  shadowRadius: 7,
  shadowOffset: { width: 0, height: 3 },
  elevation: 4,
};
export const Paper = memo(function Paper() {
  const { width, height } = useWindowDimensions();
  const p = usePaper();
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
      </Canvas>
      <Image source={require('../../assets/grain.png')} resizeMode="repeat" style={StyleSheet.absoluteFill} />
    </View>
  );
});
