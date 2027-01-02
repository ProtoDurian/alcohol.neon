import * as Apple from 'expo-apple-authentication';
import { useEffect, useState } from 'react';
import { AppState, Pressable, ScrollView, Text, TextInput, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { Paper, usePaper } from '../paper';
import { device, store } from './device';
import type { Prompt } from './experience';
import { Cancelled } from './logto';
import { Auth, type State } from './session';

type Question = Prompt & { answer: (value: string) => void; cancel: () => void };
export function useAuth() {
  const [state, setState] = useState<State>({ status: 'loading' });
  const [question, setQuestion] = useState<Question>();
  const [timings, setTimings] = useState<string[]>([]);
  const [auth] = useState(
    () =>
      new Auth(device, store, setState, entry =>
        setTimings(previous => [`${entry.method}   ${entry.ms} ms`, ...previous].slice(0, 5)),
      ),
  );
  useEffect(() => {
    void auth.restore();
    const listener = AppState.addEventListener('change', next => {
      if (next === 'active') void auth.restore();
    });
    return () => listener.remove();
  }, [auth]);
  const ask = (prompt: Prompt) =>
    new Promise<string>((resolve, reject) => {
      setQuestion({
        ...prompt,
        answer: value => {
          setQuestion(undefined);
          resolve(value);
        },
        cancel: () => {
          setQuestion(undefined);
          reject(new Cancelled());
        },
      });
    });
  return { state, question, timings, auth, ask };
}
function Action({ label, press }: { label: string; press: () => void }) {
  const p = usePaper();
  return (
    <Pressable
      accessibilityRole="button"
      onPress={press}
      style={{ borderRadius: 12, backgroundColor: p.glass, padding: 14, alignItems: 'center' }}
    >
      <Text style={{ color: p.text, fontSize: 17, fontWeight: '600' }}>{label}</Text>
    </Pressable>
  );
}
function Field({ question }: { question: Question }) {
  const p = usePaper();
  const [value, setValue] = useState('');
  const code = question.kind === 'code';
  const email = question.kind === 'email';
  const valid = code ? /^[0-9]{6}$/.test(value) : value.trim().length > 0;
  const title = email
    ? 'What’s your email?'
    : code
      ? question.linking
        ? 'Confirm your email to link accounts'
        : 'Enter your code'
      : 'Choose a username';
  return (
    <>
      <Text style={{ color: p.text, fontSize: 25, fontWeight: '600' }}>{title}</Text>
      {question.email && <Text style={{ color: p.text }}>We sent a code to {question.email}</Text>}
      <TextInput
        autoFocus
        accessibilityLabel={title}
        value={value}
        onChangeText={setValue}
        autoCapitalize="none"
        autoCorrect={false}
        keyboardType={code ? 'number-pad' : email ? 'email-address' : 'default'}
        textContentType={code ? 'oneTimeCode' : email ? 'emailAddress' : 'username'}
        maxLength={code ? 6 : email ? 254 : 20}
        style={{ color: p.text, backgroundColor: p.glass, borderRadius: 12, fontSize: 20, padding: 14 }}
      />
      {question.message && (
        <Text accessibilityRole="alert" style={{ color: p.text }}>
          {question.message}
        </Text>
      )}
      {valid && <Action label={email ? 'Send code' : 'Continue'} press={() => question.answer(value)} />}
      {code && <Action label="Send a new code" press={() => question.answer('')} />}
      <Action label="Cancel" press={question.cancel} />
    </>
  );
}
export function SignIn({ login }: { login: ReturnType<typeof useAuth> }) {
  const { state, question, auth, ask } = login;
  const p = usePaper();
  const insets = useSafeAreaInsets();
  return (
    <View style={{ flex: 1 }}>
      <Paper />
      <ScrollView
        keyboardShouldPersistTaps="handled"
        contentContainerStyle={{
          flexGrow: 1,
          justifyContent: 'center',
          paddingHorizontal: 28,
          paddingTop: insets.top + 24,
          paddingBottom: insets.bottom + 24,
          gap: 16,
        }}
      >
        {question ? (
          <Field question={question} />
        ) : (
          <>
            <Text style={{ fontSize: 32, fontWeight: '700', color: p.text }}>LazyTax</Text>
            {state.status === 'retry' ? (
              <Action label="Retry session" press={() => void auth.restore()} />
            ) : state.status === 'busy' || state.status === 'loading' ? (
              <Text style={{ color: p.text }}>{state.status === 'loading' ? 'Checking session…' : 'Signing in…'}</Text>
            ) : (
              <>
                {state.status === 'failed' && (
                  <Text accessibilityRole="alert" style={{ color: p.text }}>
                    Sign-in failed. Try again.
                  </Text>
                )}
                {device.apple && (
                  <Apple.AppleAuthenticationButton
                    buttonType={Apple.AppleAuthenticationButtonType.CONTINUE}
                    buttonStyle={
                      p.dark ? Apple.AppleAuthenticationButtonStyle.WHITE : Apple.AppleAuthenticationButtonStyle.BLACK
                    }
                    cornerRadius={12}
                    style={{ height: 50 }}
                    onPress={() => void auth.signIn('apple', ask)}
                  />
                )}
                <Action label="Continue with Google" press={() => void auth.signIn('google', ask)} />
                <Action label="Continue with email" press={() => void auth.signIn('email', ask)} />
              </>
            )}
          </>
        )}
      </ScrollView>
    </View>
  );
}
