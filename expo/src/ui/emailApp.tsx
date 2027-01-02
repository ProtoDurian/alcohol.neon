import { requireNativeModule } from 'expo';
import { Linking, Platform } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { usePaper } from '../theme';
import { PaperButton } from './controls';

type Mail = { hasMailApp(): boolean; openMailApp(): boolean };
const mail = Platform.OS === 'android' ? requireNativeModule<Mail>('PichuAuth') : null;

export function OpenEmailApp() {
  const p = usePaper();
  if (mail && !mail.hasMailApp()) return null;
  return (
    <PaperButton
      kind="secondary"
      icon={
        <Svg width={20} height={20} viewBox="0 0 24 24">
          <Path
            fill={p.ink}
            d="M22 6c0-1.1-.9-2-2-2H4c-1.1 0-2 .9-2 2v12c0 1.1.9 2 2 2h16c1.1 0 2-.9 2-2V6zm-2 0l-8 5-8-5h16zm0 12H4V8l8 5 8-5v10z"
          />
        </Svg>
      }
      label="Open email app"
      onPressed={() => {
        if (mail) mail.openMailApp();
        else void Linking.openURL('message://').catch(() => {});
      }}
    />
  );
}
