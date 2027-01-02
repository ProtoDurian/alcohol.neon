import { View } from 'react-native';
import type { ComponentProps } from 'react';

// The browser's own blur stands in for the phone's.
export function BlurView({
  intensity = 50,
  tint,
  blurTarget,
  blurMethod,
  style,
  ...props
}: ComponentProps<typeof View> & Record<string, unknown>) {
  return <View {...props} style={[style, { backdropFilter: `blur(${Number(intensity) * 0.2}px)` } as object]} />;
}
export const BlurTargetView = View;
