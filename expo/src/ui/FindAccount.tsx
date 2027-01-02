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
    <View style={{ paddingHorizontal: 24, paddingBottom: 6, gap: step === 'apple' ? 0 : 16 }}>
      <Text
        style={[
          textTheme.headlineSmall,
          { color: p.ink, fontWeight: '600', letterSpacing: -0.4, marginBottom: step === 'apple' ? 8 : 0 },
        ]}
      >
        {title}
      </Text>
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
          <Text style={[textTheme.bodyLarge, { color: p.muted, letterSpacing: -0.2 }]}>
            Apple may have hidden your real email.
          </Text>
          {[
            ['On your iPhone, open ', 'Settings', '.'],
            ['Tap your name. Then tap ', 'Sign in with Apple', '.'],
            ['Tap ', 'LazyTax', '. Copy the email.'],
          ].map(([before, key, after], index) => (
            <View key={key} style={{ flexDirection: 'row', gap: 12, marginTop: index === 0 ? 18 : 14 }}>
              <View
                style={{
                  width: 26,
                  height: 26,
                  borderRadius: 13,
                  backgroundColor: p.dark ? '#21507899' : '#b3e3ff66',
                  alignItems: 'center',
                  justifyContent: 'center',
                }}
              >
                <Text style={{ color: p.ink, fontWeight: '600', fontSize: 15 }}>{index + 1}</Text>
              </View>
              <Text
                style={[
                  textTheme.bodyLarge,
                  { flex: 1, lineHeight: 22, letterSpacing: -0.2, paddingTop: 2, color: p.ink },
                ]}
              >
                {before}
                <Text style={{ fontWeight: '600' }}>{key}</Text>
                {after}
              </Text>
            </View>
          ))}
          <Text style={[textTheme.bodyLarge, { color: p.muted, letterSpacing: -0.2, marginTop: 14, marginBottom: 20 }]}>
            No iPhone? Look on{' '}
            <Text
              style={{ color: p.accent, fontWeight: '600' }}
              onPress={() => void Linking.openURL('https://account.apple.com')}
            >
              account.apple.com
            </Text>
          </Text>
          <PaperButton label="Type that email" onPressed={() => close('appleEmail')} />
          <View style={{ marginTop: 6 }}>
            <GlassTextButton label="Get help" onPressed={help} />
          </View>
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
