import { Canvas, Fill, RadialGradient, vec } from '@shopify/react-native-skia';
import { Image, StyleSheet, useColorScheme, useWindowDimensions, View } from 'react-native';

export function usePaper() {
  const dark = useColorScheme() === 'dark';
  return {
    dark,
    ink: dark ? '#fff3e2' : '#513523',
    text: dark ? '#fafafa' : '#0a0a0a',
    muted: dark ? '#ddd3c8' : '#6f5747',
    accent: dark ? '#85caff' : '#416078',
    pop: dark ? '#215078' : '#b3e3ff',
    glass: dark ? '#363647' : '#fffcf4',
    background: dark ? '#262638' : '#fff3de',
    dash: dark ? '#8d8898' : '#a8937f',
    warm: dark ? '#503125' : '#ffe4b1',
    cool: dark ? '#203451' : '#d4efff',
  };
}
export const card = {
  shadowColor: '#14304a',
  shadowOpacity: 0.25,
  shadowRadius: 7,
  shadowOffset: { width: 0, height: 3 },
  elevation: 4,
};
export const hand = { fontFamily: 'Gaegu-Bold', letterSpacing: -0.6 };
export function Paper() {
  const { width, height } = useWindowDimensions();
  const p = usePaper();
  return (
    <View
      pointerEvents="none"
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
      <Image source={require('../assets/grain.png')} resizeMode="repeat" style={StyleSheet.absoluteFill} />
    </View>
  );
}
