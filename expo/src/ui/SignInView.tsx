import { Asset } from 'expo-asset';
import { useRouter } from 'expo-router';
import { type ComponentRef, type Ref, useEffect, useRef, useState } from 'react';
import {
  BackHandler,
  Keyboard,
  KeyboardAvoidingView,
  Platform,
  Pressable,
  ScrollView,
  Text,
  TextInput,
  useWindowDimensions,
  View,
} from 'react-native';
import Animated, { Easing, ReduceMotion, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import Svg, { Path, SvgUri } from 'react-native-svg';
import { device } from '../auth/device';
import { type Method, offlineText } from '../auth/logto';
import { isValidUsername, usernameProblem } from '../auth/usernameRules';
import { AppConfig } from '../config/appConfig';
import { NoStakeWords } from '../config/features';
import { alpha, hand, textTheme, usePaper } from '../theme';
import { GlassButton, GlassIconButton, GlassTextButton, PaperButton } from './controls';
import { OpenEmailApp } from './emailApp';
import { FindAccount } from './FindAccount';
import { LoadingRing } from './LoadingRing';
import { useLogin } from './login';
import { BrandMark, Wisp } from './mascot';
import { useSheets } from './sheets';
import {
  codeAction,
  codeBox,
  codeDead,
  codeHint,
  codeIssue,
  codeLine,
  codeResend,
  codeWord,
  logoTaps,
  resendTime,
  stepCurves,
  stepDuration,
  usernameWisp,
  validEmail,
} from './signInRules';
import { AmbientBackdrop, Pressable as Tap } from './surfaces';
import type { AmbientBackdropProps } from './types';
import { WispHill } from './WispHill';

type Login = ReturnType<typeof useLogin>;
type Question = NonNullable<Login['question']>;
type Switch = Method | 'appleEmail';
const lightSky: AmbientBackdropProps['glows'] = [{ at: [-0.3, 0.6], size: [840, 660], color: '#2bb7e347' }];
// As in Flutter: Android's Remove animations stops these two, iPhone's Reduce Motion does not.
const reduceMotion = Platform.OS === 'android' ? ReduceMotion.System : ReduceMotion.Never;
const darkSky: AmbientBackdropProps['glows'] = [
  { at: [0, 0.72], size: [1240, 880], color: '#203451' },
  { at: [-0.1, 0.64], size: [760, 600], color: '#5bd3f51f' },
];

function StepBack({ back }: { back: () => void }) {
  const p = usePaper();
  if (Platform.OS === 'ios') {
    return (
      <GlassIconButton
        label="Back"
        dimension={44}
        onTap={back}
        icon={
          <Svg width={26} height={26} viewBox="0 0 24 24">
            <Path d="M15 6L9 12L15 18" stroke={p.ink} strokeWidth={2.5} strokeLinecap="round" fill="none" />
          </Svg>
        }
      />
    );
  }
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel="Back"
      onPress={back}
      style={{ width: 48, height: 48, alignItems: 'center', justifyContent: 'center' }}
    >
      <Svg width={24} height={24}>
        <Path
          d="M20 12H4M11 5L4 12L11 19"
          stroke={p.ink}
          strokeWidth={2}
          strokeLinecap="round"
          strokeLinejoin="round"
          fill="none"
        />
      </Svg>
    </Pressable>
  );
}

function SignedOutNotice({ notice }: { notice: string | null }) {
  const p = usePaper();
  const [text, setText] = useState(notice);
  const [height, setHeight] = useState(0);
  const size = useAnimatedStyle(() => ({
    height: withTiming(notice ? height : 0, {
      duration: 250,
      easing: Easing.bezier(0, 0, 0.58, 1),
      reduceMotion,
    }),
  }));
  useEffect(() => {
    if (notice) {
      setText(notice);
      return;
    }
    const timer = setTimeout(() => setText(null), 250);
    return () => clearTimeout(timer);
  }, [notice]);
  return (
    <Animated.View style={[{ overflow: 'hidden' }, size]}>
      {text && (
        <Text
          accessibilityLiveRegion="polite"
          onLayout={e => setHeight(e.nativeEvent.layout.height)}
          style={{ position: 'absolute', left: 0, right: 0, color: p.ink, textAlign: 'center', paddingTop: 12 }}
        >
          {text}
        </Text>
      )}
    </Animated.View>
  );
}

// Flutter's word spacing (-4) on a no-break space: letterSpacing alone does not narrow a space.
const narrow = { letterSpacing: 0.2 - 4 };

/** A gap as narrow as Flutter's: a no-break space, then a zero-width one so the line can still wrap after it. */
function Gap({ wrap }: { wrap?: boolean }) {
  return (
    <>
      <Text style={narrow}>{'\u00a0'}</Text>
      {wrap && '\u200b'}
    </>
  );
}

function phrase(words: string, color: string) {
  return (
    <Text style={{ color }}>
      {words.split(' ').map((word, index) => (
        <Text key={word}>
          {index > 0 && <Gap />}
          {word}
        </Text>
      ))}
    </Text>
  );
}

function SignInLanding({
  start,
  method,
  stakes,
}: {
  start: (method: Method) => void;
  method?: Method;
  stakes: boolean;
}) {
  const { state, auth } = useLogin();
  const p = usePaper();
  const router = useRouter();
  const taps = useRef({ last: 0, taps: 0 });
  const insets = useSafeAreaInsets();
  const config = AppConfig.current;
  const [notice, setNotice] = useState<string | null>(null);
  useEffect(() => {
    if (state.status === 'signedOut') setNotice(auth.takeSignedOutNotice());
  }, [auth, state.status]);
  useEffect(() => {
    if (!notice) return;
    const timer = setTimeout(() => setNotice(null), 4000);
    return () => clearTimeout(timer);
  }, [notice]);
  const busy = state.status === 'busy';
  const issue =
    'offline' in state && state.offline ? offlineText : state.status === 'failed' ? 'Sign-in failed. Try again.' : null;
  const tap = () => {
    taps.current = logoTaps(taps.current, Date.now());
    if (!taps.current.taps) router.push('/dev-config');
  };
  const button = (kind: Method, icon: React.ReactNode) => (
    <PaperButton
      kind={kind}
      label={`Continue with ${kind === 'apple' ? 'Apple' : kind === 'google' ? 'Google' : 'email'}`}
      busy={busy && method === kind}
      onPressed={busy ? undefined : () => start(kind)}
      leading={icon}
    />
  );
  return (
    <ScrollView
      contentContainerStyle={{
        flexGrow: 1,
        paddingHorizontal: 24,
        paddingTop: insets.top,
        paddingBottom: insets.bottom + 10,
      }}
    >
      <View style={{ flex: 9, minHeight: 16 }} />
      <Pressable onPress={tap}>
        <BrandMark wisp={175} wordmark={46} />
      </Pressable>
      <Text style={[hand, { fontSize: 25, lineHeight: 30, letterSpacing: -0.25, marginTop: 16, textAlign: 'center' }]}>
        {phrase('Prove it.', p.ink)}
        <Gap wrap />
        {phrase(stakes ? 'Stake it.' : NoStakeWords.tagline, p.ink)}
        <Gap wrap />
        {phrase('Stick to it.', p.link)}
      </Text>
      <View style={{ flex: 14, minHeight: 50 }} />
      <View style={{ gap: 16 }}>
        {issue && (
          <Text accessibilityLiveRegion="polite" style={[textTheme.titleSmall, { color: p.raisedError }]}>
            {issue}
          </Text>
        )}
        {state.status === 'retry' ? (
          <>
            <GlassButton label="Retry session" onPressed={() => void auth.restore()} />
            <GlassTextButton label="Sign in again" onPressed={() => void auth.signOut()} />
          </>
        ) : !config.socialSignIn ? (
          <GlassButton label="Sign in" busy={busy} onPressed={() => start('email')} />
        ) : (
          <>
            {device.apple &&
              button(
                'apple',
                <Svg width={13} height={16} viewBox="0 0 13 16">
                  <Path
                    fill="#000"
                    d="M9.7 0C9.9 1.7 8.4 3.7 6.5 3.6C6.3 1.9 7.8 0.2 9.7 0ZM12.3 5.4C9.2 7.3 10.4 10.5 13 11.4C12.6 12.8 10.9 16 9.4 16C8.4 16 7.9 15.4 6.7 15.4C5.6 15.4 5 16 4.1 16C2.4 16 0 11.9 0 8.6C0 5.7 1.7 4 3.8 4C4.8 4 5.8 4.7 6.5 4.7C7.2 4.7 8.1 4 9.3 4C10.6 4 11.7 4.6 12.3 5.4Z"
                  />
                </Svg>,
              )}
            {device.google &&
              button(
                'google',
                <SvgUri uri={Asset.fromModule(require('../../assets/google_g.svg')).uri} width={20} height={20} />,
              )}
            {button(
              'email',
              // Flutter's mail_outline, 20 high, in the button's own ink: its paper is light in the dark too.
              <Svg width={20} height={20} viewBox="0 0 24 24">
                <Path
                  fill={p.dark ? '#1d4668' : '#235b82'}
                  d="M22 6c0-1.1-.9-2-2-2H4c-1.1 0-2 .9-2 2v12c0 1.1.9 2 2 2h16c1.1 0 2-.9 2-2V6zm-2 0l-8 5-8-5h16zm0 12H4V8l8 5 8-5v10z"
                />
              </Svg>,
            )}
          </>
        )}
      </View>
      <SignedOutNotice notice={notice} />
      {config.landscape !== 'raichu' && (
        <Text style={{ fontSize: 12, marginTop: 24, color: p.environment, textAlign: 'center' }}>
          Environment: {config.landscape}
        </Text>
      )}
    </ScrollView>
  );
}

function CodeField({
  input,
  value,
  change,
  disabled,
  focused,
  bad,
  focus,
}: {
  input: Ref<ComponentRef<typeof TextInput>>;
  value: string;
  change: (value: string) => void;
  disabled: boolean;
  focused: boolean;
  bad: boolean;
  focus: (focused: boolean) => void;
}) {
  const p = usePaper();
  const { height } = useWindowDimensions();
  return (
    <View style={{ flexDirection: 'row', justifyContent: 'center', gap: 7 }}>
      {['a', 'b', 'c', 'd', 'e', 'f'].map((key, index) => {
        const { on, ...box } = codeBox(index, value.length, focused && !disabled, bad, height < 700);
        return (
          <View
            key={key}
            style={{
              flex: 1,
              ...box,
              borderRadius: 14,
              backgroundColor: p.dark ? '#1c1c1eb8' : '#ffffffc7',
              borderColor: bad ? p.raisedError : on ? p.accent : alpha(p.ink, p.dark ? 0.4 : 0.7),
              alignItems: 'center',
              justifyContent: 'center',
            }}
          >
            {value[index] ? (
              <Text style={{ color: p.ink, fontSize: 27, fontWeight: '600', fontVariant: ['tabular-nums'] }}>
                {value[index]}
              </Text>
            ) : (
              on && <View style={{ width: 2, height: 26, backgroundColor: p.accent, borderRadius: 1 }} />
            )}
          </View>
        );
      })}
      <TextInput
        ref={input}
        accessibilityLabel="6-digit code"
        value={value}
        editable={!disabled}
        maxLength={6}
        keyboardType="number-pad"
        autoComplete="one-time-code"
        textContentType="oneTimeCode"
        onChangeText={change}
        onFocus={() => focus(true)}
        onBlur={() => focus(false)}
        style={{ position: 'absolute', inset: 0, opacity: 0 }}
      />
    </View>
  );
}

function hillWord(problem: string, code: boolean) {
  if (problem === offlineText) return "You're offline.";
  if (problem === 'Check your email address.') return 'Check that email?';
  if (problem.includes('expired')) return 'Code ran out.';
  if (problem.includes('Too many tries')) return 'Too many tries.';
  if (problem.includes('Too many codes')) return 'Wait 10 minutes.';
  if (problem === 'Wrong code.') return problem;
  return code ? "That didn't work." : "It didn't send.";
}

function PromptView({
  question,
  active,
  entering,
  method,
  switchTo,
  hint,
}: {
  question: Question;
  active: boolean;
  entering: boolean;
  method?: Method;
  switchTo: (method: Switch) => void;
  hint: boolean;
}) {
  const p = usePaper();
  const sheets = useSheets();
  const { top, bottom } = useSafeAreaInsets();
  const { fontScale, height } = useWindowDimensions();
  const { checking, cheering, sending } = useLogin();
  const { kind, linking, unsent, answer, cancel, resendAt } = question;
  const code = kind === 'code';
  const username = kind === 'username';
  const email = kind === 'email';
  const [value, setValue] = useState(question.draft ?? '');
  const [changed, setChanged] = useState(false);
  const [focused, setFocused] = useState(!question.unsent);
  const [keyboard, setKeyboard] = useState(() => Keyboard.isVisible());
  const [now, setNow] = useState(Date.now);
  const [invalid, setInvalid] = useState(false);
  const [formHeight, setFormHeight] = useState(0);
  const [cheered, setCheered] = useState(false);
  const mascot = usernameWisp(Platform.OS === 'ios', top);
  const input = useRef<ComponentRef<typeof TextInput>>(null);
  // Focusing a field outside the viewport can scroll the whole slide container.
  useEffect(() => {
    if (active && !entering && !unsent && !checking) input.current?.focus();
  }, [active, entering, unsent, checking]);
  useEffect(() => {
    setChanged(false);
    setNow(Date.now());
    if (code && question.message !== offlineText && !checking) setValue('');
  }, [question, code, checking]);
  const wait = Math.max(0, Math.ceil(((resendAt ?? 0) - now) / 1000));
  const message = changed ? undefined : question.message;
  const problem = username
    ? (usernameProblem(value) ?? (message === 'That username is taken.' ? 'That name is taken. Try another.' : message))
    : invalid
      ? 'Check your email address.'
      : message;
  const issue = code ? codeIssue(problem, offlineText) : undefined;
  const apple = Platform.OS === 'ios';
  const action = codeAction(issue, !!unsent);
  const wisp = !!formHeight && fontScale <= 1.4;
  const title = username
    ? 'Choose a username'
    : email
      ? 'What’s your email?'
      : linking
        ? `Link ${method === 'apple' ? 'Apple' : 'Google'} to your account`
        : 'Enter your code';
  const back = () => {
    if (!checking) code && !linking ? answer('change') : cancel();
  };
  useEffect(() => {
    if (!active) return;
    const listener = BackHandler.addEventListener('hardwareBackPress', () => {
      back();
      return true;
    });
    return () => listener.remove();
  });
  useEffect(() => {
    if (!active) return;
    const show = Keyboard.addListener('keyboardDidShow', () => setKeyboard(true));
    const hide = Keyboard.addListener('keyboardDidHide', () => {
      setKeyboard(false);
      if (!apple) setFocused(false);
    });
    return () => {
      show.remove();
      hide.remove();
    };
  }, [active, apple]);
  useEffect(() => {
    if (!wait) return;
    const timer = setTimeout(() => setNow(Date.now()), 1000);
    return () => clearTimeout(timer);
  }, [wait]);
  const find = async (apple = false) => {
    Keyboard.dismiss();
    const pick = await sheets.showGlassSheet<Switch>(<FindAccount apple={apple} />);
    if (pick) switchTo(pick);
  };
  const change = (text: string) => {
    if (!active) return;
    if (code && !/^[0-9]*$/.test(text)) return;
    setValue(text);
    setChanged(true);
    setInvalid(false);
    if (username) question.keepDraft(text);
    if (code && !unsent && /^[0-9]{6}$/.test(text)) answer(text);
  };
  const submit = () => {
    if (!active) return;
    if (email && !validEmail(value)) {
      setInvalid(true);
      return;
    }
    if (username && (!isValidUsername(value) || (problem && message !== offlineText))) return;
    if (value.trim()) answer(value);
  };
  const retry = message === offlineText;
  if (kind === 'retry')
    return (
      <View style={{ flex: 1, justifyContent: 'center', padding: 24, gap: 16 }}>
        <Text style={{ color: p.ink }}>{message}</Text>
        <GlassButton label="Check code again" onPressed={() => answer('retry')} />
        <GlassTextButton label="Cancel" onPressed={cancel} />
      </View>
    );
  return (
    <KeyboardAvoidingView behavior={username && Platform.OS === 'ios' ? 'padding' : undefined} style={{ flex: 1 }}>
      {!username && (
        <WispHill
          code={code}
          active={active}
          cheer={cheering && code}
          formBottom={top + 56 + formHeight}
          hidden={!formHeight || fontScale > 1.4}
          word={
            issue
              ? codeWord(issue, !!unsent)
              : problem
                ? hillWord(problem, code)
                : focused || (email && sending)
                  ? code
                    ? 'Code'
                    : 'Email'
                  : undefined
          }
          error={!!problem}
        />
      )}
      {!username && (
        <View
          style={{
            alignSelf: 'flex-start',
            marginLeft: Platform.OS === 'ios' ? 16 : 8,
            marginTop: top + 4,
            height: 52,
          }}
        >
          <StepBack back={back} />
        </View>
      )}
      <ScrollView
        keyboardShouldPersistTaps="handled"
        contentContainerStyle={{
          paddingTop: username ? top + 46 : 0,
          paddingBottom: bottom + (username ? 16 : 12),
          flexGrow: 1,
        }}
      >
        <View onLayout={e => setFormHeight(e.nativeEvent.layout.height)} style={{ paddingHorizontal: 24, gap: 12 }}>
          <Text
            style={[
              { fontSize: 24, lineHeight: 29, letterSpacing: -0.4 },
              { color: p.ink, fontWeight: '600' },
            ]}
          >
            {title}
          </Text>
          {username && (
            <Text style={[textTheme.bodyLarge, { color: p.muted, marginBottom: 8 }]}>
              Friends can find you by this name.
            </Text>
          )}
          {code ? (
            <>
              <Text style={[textTheme.bodyLarge, { color: p.muted, marginTop: -10 }]}>
                {linking ? (unsent ? 'We’ll send a code to ' : 'We sent a code to ') : 'We sent it to '}
                <Text style={{ fontWeight: '600', color: p.ink }}>{question.email}</Text>.{' '}
                {!linking && (
                  <Text
                    accessibilityRole="link"
                    accessibilityLabel="Change email"
                    style={{ color: p.link, textDecorationLine: 'underline', fontWeight: '600' }}
                    onPress={checking ? undefined : back}
                  >
                    Change
                  </Text>
                )}
              </Text>
              <CodeField
                input={input}
                value={value}
                change={change}
                disabled={!!unsent || !!checking || !active || codeDead(issue)}
                focused={focused}
                bad={!!problem && !problem.includes('Too many codes')}
                focus={setFocused}
              />
            </>
          ) : (
            <>
              {email && <Text style={{ fontSize: 16, fontWeight: '700', color: p.ink, marginBottom: -6 }}>Email</Text>}
              <TextInput
                ref={input}
                editable={active}
                autoCapitalize="none"
                autoCorrect={false}
                keyboardType={email ? 'email-address' : 'default'}
                accessibilityLabel={email ? 'Email' : 'Username'}
                placeholder={email ? 'name@email.com' : 'Username'}
                placeholderTextColor={p.muted}
                value={value}
                onChangeText={change}
                onSubmitEditing={submit}
                onFocus={() => setFocused(true)}
                onBlur={() => setFocused(false)}
                style={{
                  backgroundColor: p.dark ? '#1c1c1eb8' : '#ffffffc7',
                  color: p.ink,
                  fontSize: 21,
                  fontWeight: '600',
                  paddingHorizontal: username ? 17 : 16,
                  minHeight: email && height < 700 ? 56 : 60,
                  borderRadius: 18,
                  borderWidth: !sending && (problem || focused) ? 2 : 1,
                  borderColor: problem
                    ? p.raisedError
                    : focused && !sending
                      ? p.accent
                      : email
                        ? alpha(p.ink, p.dark ? 0.4 : 0.7)
                        : p.dark
                          ? '#ffffff20'
                          : '#3c3c4324',
                }}
              />
              {username && (
                <Text
                  style={[
                    textTheme.bodyMedium,
                    { color: p.dark ? '#d2d7df' : '#454954', marginTop: -6, paddingHorizontal: 4 },
                  ]}
                >
                  3–20 letters (A–Z, a–z), numbers or _.{'\n'}Don’t start with a number.
                </Text>
              )}
            </>
          )}
          {code ? (
            <View style={{ minHeight: 44 * fontScale - 2 }}>
              {checking || (!issue && !unsent) ? (
                <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}>
                  {checking ? (
                    <LoadingRing size={16} stroke={2} color={p.ink} />
                  ) : (
                    <Svg width={18} height={18} viewBox="0 0 18 18">
                      <Path fill={p.ink} d="M9 0a9 9 0 1 0 0 18A9 9 0 0 0 9 0" />
                      <Path fill="none" stroke={p.background} strokeWidth={1.8} d="M4 9l3 3 7-7" />
                    </Svg>
                  )}
                  <Text
                    accessibilityLiveRegion="polite"
                    style={{ fontSize: 15, lineHeight: 22, fontWeight: '600', color: p.ink }}
                  >
                    {checking ? 'Checking…' : 'Code sent.'}
                  </Text>
                </View>
              ) : issue && !wisp ? (
                <Text
                  accessibilityLiveRegion="polite"
                  style={{ color: p.raisedError, fontSize: 15, lineHeight: 22, fontWeight: '600' }}
                >
                  {codeLine(issue, !!unsent, apple)}
                </Text>
              ) : issue ? (
                <View accessible accessibilityLiveRegion="polite" accessibilityLabel={codeLine(issue, !!unsent, apple)}>
                  {issue === 'locked' && (
                    <Text style={[textTheme.bodyLarge, { color: p.muted }]}>{codeHint(apple)}</Text>
                  )}
                </View>
              ) : null}
            </View>
          ) : email ? (
            <View style={{ minHeight: 44 * fontScale - 2 }}>
              {sending ? (
                <View style={{ flexDirection: 'row', gap: 8, alignItems: 'center' }}>
                  <LoadingRing size={16} stroke={2} color={p.ink} />
                  <Text style={{ color: p.ink, fontSize: 15, lineHeight: 22, fontWeight: '600' }}>
                    Sending your code
                  </Text>
                </View>
              ) : problem && !wisp ? (
                <Text accessibilityLiveRegion="polite" style={[textTheme.titleSmall, { color: p.raisedError }]}>
                  {problem}
                </Text>
              ) : (
                <Text
                  accessibilityLiveRegion="polite"
                  accessibilityLabel={problem}
                  style={[textTheme.bodyLarge, { color: p.muted }]}
                >
                  {problem?.includes('Too many attempts') ? codeHint(apple) : 'We’ll send you a 6-digit code.'}
                </Text>
              )}
            </View>
          ) : problem ? (
            <Text accessibilityLiveRegion="polite" style={[textTheme.titleSmall, { color: p.raisedError }]}>
              {problem}
            </Text>
          ) : null}
          {email && hint && (
            <Text style={[textTheme.bodyLarge, { color: p.muted }]}>
              Hidden Apple emails end in{'\n'}privaterelay.appleid.com or private.icloud.com
            </Text>
          )}
          {email && Platform.OS !== 'ios' && (
            <Text style={{ fontSize: 16, lineHeight: 44, letterSpacing: -0.1, color: p.muted, marginTop: -8 }}>
              Joined with Apple?{' '}
              <Text onPress={() => void find(true)} style={{ color: p.accent, fontWeight: '600' }}>
                Find your email
              </Text>
            </Text>
          )}
          {code ? (
            <>
              {action && (
                <PaperButton
                  label={action}
                  busy={!!checking}
                  onPressed={() => answer(action === 'Check code again' ? value : '')}
                />
              )}
              <OpenEmailApp />
              {!keyboard && (
                <Text style={{ color: p.muted, fontSize: 16, lineHeight: 24, textAlign: 'center', marginTop: -2 }}>
                  No email? Check your spam folder.
                </Text>
              )}
              {codeResend(issue, !!unsent) && (
                <View
                  style={{
                    minHeight: height < 700 ? 37 : 44,
                    marginTop: -12,
                    alignItems: 'center',
                    justifyContent: 'center',
                  }}
                >
                  {wait > 0 ? (
                    <Text style={{ color: p.muted, fontSize: 16 }}>
                      Send a new code in{' '}
                      <Text style={{ color: p.ink, fontWeight: '600', fontVariant: ['tabular-nums'] }}>
                        {resendTime(wait)}
                      </Text>
                    </Text>
                  ) : (
                    <Tap onTap={() => answer('')} label="Send a new code">
                      <Text style={{ color: p.accent, fontSize: 16, fontWeight: '600', minHeight: 22 }}>
                        Send a new code
                      </Text>
                    </Tap>
                  )}
                </View>
              )}
            </>
          ) : (
            email && (
              <PaperButton
                label={retry ? 'Try again' : 'Send code'}
                busy={!!sending}
                offInk={p.ink}
                onPressed={value.trim() ? submit : undefined}
              />
            )
          )}
        </View>
        {username && (
          <View style={{ marginTop: 'auto', gap: 6, paddingHorizontal: 24 }}>
            <GlassButton
              label={retry ? 'Try again' : 'Continue'}
              onPressed={isValidUsername(value) && (!problem || retry) ? submit : undefined}
            />
            <GlassTextButton
              label={method === 'email' ? 'Already have an account?' : 'Use another account'}
              onPressed={method === 'email' ? () => void find() : cancel}
            />
          </View>
        )}
      </ScrollView>
      {username && (
        <View pointerEvents="none" style={{ position: 'absolute', right: mascot.right, top: mascot.top }}>
          <Wisp
            width={mascot.width}
            clip={cheered ? 'daydream' : 'cheer'}
            onLoop={cheered ? undefined : () => setCheered(true)}
          />
        </View>
      )}
    </KeyboardAvoidingView>
  );
}

function PromptStep({ entering, leaving, ...props }: React.ComponentProps<typeof PromptView> & { leaving: boolean }) {
  const { width } = useWindowDimensions();
  const side = props.question.kind === 'code' ? 1 : -1;
  const offset = useSharedValue(entering ? side : 0);
  useEffect(() => {
    offset.value = withTiming(leaving ? side : 0, {
      duration: stepDuration,
      easing: leaving ? Easing.bezier(...stepCurves.leave) : Easing.bezier(...stepCurves.enter),
      reduceMotion,
    });
  }, [leaving, offset, side]);
  const slide = useAnimatedStyle(() => ({ transform: [{ translateX: offset.value * width }] }));
  return (
    <Animated.View
      pointerEvents={props.active ? 'auto' : 'none'}
      accessibilityElementsHidden={leaving}
      importantForAccessibility={leaving ? 'no-hide-descendants' : 'auto'}
      style={[{ position: 'absolute', inset: 0 }, slide]}
    >
      <PromptView {...props} entering={entering} />
    </Animated.View>
  );
}

export function SignInView({ stakes = false }: { stakes?: boolean }) {
  const { question, checking, sending, auth, ask } = useLogin();
  const prompt = question ?? checking;
  const current = prompt ?? sending;
  const [last, setLast] = useState(current);
  const [outgoing, setOutgoing] = useState<Question>();
  if (current !== last) {
    setLast(current);
    if (current?.kind !== last?.kind) {
      const switching =
        (last?.kind === 'email' && current?.kind === 'code') || (last?.kind === 'code' && current?.kind === 'email');
      setOutgoing(switching ? last : undefined);
    }
  }
  useEffect(() => {
    if (!outgoing) return;
    const timer = setTimeout(() => setOutgoing(undefined), stepDuration);
    return () => clearTimeout(timer);
  }, [outgoing]);
  const p = usePaper();
  const [method, setMethod] = useState<Method>();
  const [hint, setHint] = useState(false);
  function start(pick: Switch) {
    const next = pick === 'appleEmail' ? 'email' : pick;
    setMethod(next);
    setHint(pick === 'appleEmail');
    void auth.signIn(next, ask);
  }
  function switchTo(pick: Switch) {
    question?.cancel();
    setTimeout(() => start(pick), 0);
  }
  return (
    <AmbientBackdrop
      accent={current?.kind === 'username' ? undefined : p.accent}
      glows={current?.kind === 'username' ? undefined : p.dark ? darkSky : lightSky}
    >
      {current ? (
        <View style={{ flex: 1, overflow: 'hidden' }}>
          {outgoing && (
            <PromptStep
              key={outgoing.kind}
              question={outgoing}
              method={method}
              switchTo={switchTo}
              hint={hint}
              active={false}
              entering={false}
              leaving
            />
          )}
          <PromptStep
            key={current.kind}
            question={current}
            method={method}
            switchTo={switchTo}
            hint={hint}
            active={!!prompt}
            entering={!!outgoing}
            leaving={false}
          />
        </View>
      ) : (
        <SignInLanding start={start} method={method} stakes={stakes} />
      )}
    </AmbientBackdrop>
  );
}
