import { useState } from 'react';
import { Clipboard, Linking, Platform, Text, View } from 'react-native';
import type { Method } from '../auth/logto';
import { textTheme, usePaper } from '../theme';
import { GlassTextButton, PaperButton } from './controls';
import { useSheets } from './sheets';

const support = 'support@lazytax.club';
export function FindAccount({ apple = false }: { apple?: boolean }) {
  const { close } = useSheets();
  const p = usePaper();
  const [step, setStep] = useState(apple ? 'apple' : 'choose');
  const [copied, setCopied] = useState(false);
  const ios = Platform.OS === 'ios';
  const select = (method: Method) => close(method);
  const title = step === 'choose' ? 'Find your account' : step === 'apple' ? 'Find your Apple email' : 'Email us';
  const help = () => {
    const subject = encodeURIComponent('Can’t find my Apple account');
    void Linking.openURL(`mailto:${support}?subject=${subject}`).catch(() => setStep('help'));
  };
  return (
    <View style={{ padding: 24, paddingTop: 0, gap: 16 }}>
      <Text style={[textTheme.headlineSmall, { color: p.ink }]}>{title}</Text>
      {step === 'choose' ? (
        <>
          <Text style={[textTheme.bodyLarge, { color: p.muted }]}>How did you join LazyTax?</Text>
          {ios && <PaperButton label="Continue with Apple" kind="apple" onPressed={() => select('apple')} />}
          <PaperButton label="Continue with Google" kind="google" onPressed={() => select('google')} />
          {!ios && <PaperButton label="I used Apple" kind="secondary" onPressed={() => setStep('apple')} />}
          <GlassTextButton label="Use another email" onPressed={() => select('email')} />
        </>
      ) : step === 'apple' ? (
        <>
          <Text style={[textTheme.bodyLarge, { color: p.muted }]}>Apple may have hidden your real email.</Text>
          <Text style={[textTheme.bodyLarge, { color: p.ink }]}>
            1. On your iPhone, open Settings.{'\n'}2. Tap your name. Then tap Sign in with Apple.{'\n'}3. Tap LazyTax.
            Copy the email.
          </Text>
          <Text style={[textTheme.bodyLarge, { color: p.muted }]}>
            No iPhone? Look on{' '}
            <Text
              style={{ color: p.link, textDecorationLine: 'underline' }}
              onPress={() => void Linking.openURL('https://account.apple.com')}
            >
              account.apple.com
            </Text>
            .
          </Text>
          <PaperButton label="Type that email" onPressed={() => close('appleEmail')} />
          <GlassTextButton label="Get help" onPressed={help} />
        </>
      ) : (
        <>
          <Text style={[textTheme.bodyLarge, { color: p.muted }]}>We couldn’t find a mail app. Write to us at:</Text>
          <Text selectable style={[textTheme.titleMedium, { color: p.ink }]}>
            {support}
          </Text>
          <PaperButton
            label={copied ? 'Copied' : 'Copy email'}
            onPressed={() => {
              Clipboard.setString(support);
              setCopied(true);
            }}
          />
        </>
      )}
    </View>
  );
}
