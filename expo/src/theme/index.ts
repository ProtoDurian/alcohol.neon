import { useColorScheme } from 'react-native';
import { isDark } from './appearance';
import { useAppearance } from './setting';
import { dark, light } from './tokens';

export * from './setting';
export * from './tokens';

export function usePaper() {
  const { mode } = useAppearance();
  return isDark(mode, useColorScheme()) ? dark : light;
}
