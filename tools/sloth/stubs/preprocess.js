// react-native-web 0.22 keeps these two to itself; without them Reanimated
// writes every animated transform as "[object Object]" and nothing moves.
import preprocess from 'react-native-web/dist/exports/StyleSheet/preprocess';

export const createTransformValue = transform => preprocess({ transform }).transform;
export const createTextShadowValue = style => preprocess(style).textShadow;
export default preprocess;
