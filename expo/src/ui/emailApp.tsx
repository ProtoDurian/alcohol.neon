import { requireNativeModule } from 'expo';
import { Linking, Platform } from 'react-native';
import { GlassTextButton } from './controls';

type Mail = { hasMailApp(): boolean; openMailApp(): boolean };
const mail = Platform.OS === 'android' ? requireNativeModule<Mail>('PichuAuth') : null;

export function OpenEmailApp() {
  if (mail && !mail.hasMailApp()) return null;
  return (
    <GlassTextButton
      label="Open email app"
      onPressed={() => {
        if (mail) mail.openMailApp();
        else void Linking.openURL('message://').catch(() => {});
      }}
    />
  );
}
