import * as Apple from 'expo-apple-authentication';
import { useEffect, useState } from 'react';
import { AppState, Pressable, ScrollView, Text, TextInput, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { AppConfig } from '../config/appConfig';
import { Paper, usePaper } from '../paper';
import { device, store } from './device';
import type { Ask, Prompt } from './experience';
import { Cancelled, offlineText } from './logto';
import { Auth, type State } from './session';

type Question = Prompt & { keepDraft: (value: string) => void; answer: (value: string) => void; cancel: () => void };
export function useAuth() {
  const [state, setState] = useState<State>({ status: 'loading' });
  const [question, setQuestion] = useState<Question>();
  const [checking, setChecking] = useState<Question>();
  const [cheering, setCheering] = useState(false);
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
  useEffect(() => {
    if (!cheering) return;
    const timer = setTimeout(() => setCheering(false), 300);
    return () => clearTimeout(timer);
  }, [cheering]);
  useEffect(() => {
    if (state.status !== 'busy' && !cheering) setChecking(undefined);
  }, [state.status, cheering]);
  const ask: Ask = (prompt: Prompt) =>
    new Promise<string>((resolve, reject) => {
      setChecking(undefined);
      setCheering(false);
      const next: Question = {
        ...prompt,
        keepDraft: value => {
          if (prompt.account) void auth.nativeStore.saveDraft(prompt.account, value);
        },
        answer: value => {
          if (prompt.kind === 'code' && /^[0-9]{6}$/.test(value)) setChecking(next);
          setQuestion(undefined);
          resolve(value);
        },
        cancel: () => {
          if (prompt.kind === 'email' || prompt.kind === 'code') void auth.nativeStore.saveEmailDraft(null);
          setQuestion(undefined);
          reject(new Cancelled());
        },
      };
      setQuestion(next);
    });
  ask.onCodeVerified = () => setCheering(true);
  return { state, question, checking, cheering, timings, auth, ask };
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
  const [value, setValue] = useState(question.draft ?? '');
  const [now, setNow] = useState(Date.now);
  const wait = Math.max(0, Math.ceil(((question.resendAt ?? 0) - now) / 1000));
  useEffect(() => {
    if (!wait) return;
    const timer = setTimeout(() => setNow(Date.now()), 1000);
    return () => clearTimeout(timer);
  }, [wait]);
  if (question.kind === 'retry') {
    return (
      <>
        <Text accessibilityRole="alert" style={{ color: p.text }}>
          {question.message}
        </Text>
        <Action label="Check code again" press={() => question.answer('retry')} />
        <Action label="Cancel" press={question.cancel} />
      </>
    );
  }
  const code = question.kind === 'code';
  const email = question.kind === 'email';
  const valid = code ? !question.unsent && /^[0-9]{6}$/.test(value) : value.trim().length > 0;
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
      {question.email && !question.unsent && <Text style={{ color: p.text }}>We sent a code to {question.email}</Text>}
      <TextInput
        autoFocus
        accessibilityLabel={title}
        value={value}
        onChangeText={text => {
          setValue(text);
          question.keepDraft(text);
        }}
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
      {code &&
        (wait > 0 ? (
          <Text style={{ color: p.muted }}>Send a new code in {wait}s</Text>
        ) : (
          <Action label={question.unsent ? 'Send code' : 'Send a new code'} press={() => question.answer('')} />
        ))}
      {code && !question.linking && <Action label="Change email" press={() => question.answer('change')} />}
      <Action label="Cancel" press={question.cancel} />
    </>
  );
}
export function SignIn({ login }: { login: ReturnType<typeof useAuth> }) {
  const { state, question, auth, ask } = login;
  const [notice, setNotice] = useState<string | null>(null);
  useEffect(() => {
    if (state.status === 'signedOut') setNotice(auth.takeSignedOutNotice());
    else setNotice(null);
  }, [auth, state.status]);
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
            {notice && <Text style={{ color: p.text }}>{notice}</Text>}
            {'offline' in state && state.offline && (
              <Text accessibilityRole="alert" style={{ color: p.text }}>
                {offlineText}
              </Text>
            )}
            {state.status === 'retry' ? (
              <>
                <Action label="Retry session" press={() => void auth.restore()} />
                <Action label="Sign in again" press={() => void auth.signOut()} />
              </>
            ) : state.status === 'busy' || state.status === 'loading' ? (
              <Text style={{ color: p.text }}>{state.status === 'loading' ? 'Checking session…' : 'Signing in…'}</Text>
            ) : (
              <>
                {state.status === 'failed' && !state.offline && (
                  <Text accessibilityRole="alert" style={{ color: p.text }}>
                    Sign-in failed. Try again.
                  </Text>
                )}
                {AppConfig.current.socialSignIn && device.apple && (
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
                {AppConfig.current.socialSignIn && (
                  <Action label="Continue with Google" press={() => void auth.signIn('google', ask)} />
                )}
                <Action
                  label={AppConfig.current.socialSignIn ? 'Continue with email' : 'Sign in'}
                  press={() => void auth.signIn('email', ask)}
                />
              </>
            )}
          </>
        )}
      </ScrollView>
    </View>
  );
}
