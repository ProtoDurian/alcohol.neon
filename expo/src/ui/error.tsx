import { Text, View } from 'react-native';
import { textTheme, usePaper } from '../theme';
import { GlassButton, GlassTextButton } from './controls';
import { Wisp } from './mascot';
import { useNavigation } from './navigation';
import { Glass, PaperCard } from './surfaces';
import type { ErrorCardProps, ErrorPageProps, Problem } from './types';

type Words = {
  headline: string;
  line: string;
  action: string;
  second?: string | null;
  silent?: boolean;
  scenario: string;
};
type Resolve = (problem: Problem, options: ErrorCardProps) => Words;
const fallback: Resolve = (problem, { doing }) => {
  const code = problem.code ?? problem.type;
  const status = problem.status;
  if (code === 'neon:offline')
    return {
      scenario: 'offline',
      headline: doing ? `Couldn’t ${doing}` : 'You’re offline',
      line: doing ? 'You’re offline.' : 'Connect to the internet, then try again.',
      action: 'retry',
    };
  if (status === 401)
    return {
      scenario: 'signedOut',
      headline: 'Please sign in again',
      line: 'You were signed out. Your habits are safe.',
      action: 'signIn',
    };
  if (
    status === 502 ||
    status === 503 ||
    status === 504 ||
    code === 'neon:timeout' ||
    code === 'neon:network' ||
    code === 'neon:decoding'
  )
    return {
      scenario: 'down',
      headline: doing ? `Couldn’t ${doing}` : 'LazyTax isn’t answering',
      line: doing ? 'LazyTax isn’t answering.' : 'It’s us, not you. Try again in a minute.',
      action: 'retry',
    };
  return {
    scenario: 'unknown',
    headline: doing ? `Couldn’t ${doing}` : 'Something broke on our side',
    line: doing ? 'Something broke on our side.' : 'Try again. If it keeps happening, tell us.',
    action: 'retry',
  };
};
let resolve: Resolve = fallback;
let label: (action: string) => string = (action: string) => (action === 'signIn' ? 'Sign in' : 'Try again');
export function configureErrors(words: Resolve, actionLabel: (action: string) => string) {
  resolve = words;
  label = actionLabel;
}
export function errorWords(options: ErrorCardProps) {
  return resolve(options.problem, options);
}

function ErrorView({ options, full }: { options: ErrorCardProps; full: boolean }) {
  const p = usePaper();
  const nav = useNavigation();
  const w = errorWords(options);
  if (w.silent) return null;
  const action = (name: string) => {
    if (options.actions?.[name]) return options.actions[name];
    if (name === 'retry') return options.onRetry;
    if (name === 'ok') return options.onDismiss;
    if (name === 'goBack') return () => nav.pop();
    if (name === 'seePlans' || name === 'changeCard' || name === 'addCard') return () => nav.push('subscription');
    if (name === 'seeOwed') return () => nav.push('owed');
    return undefined;
  };
  const main = action(w.action);
  const second = w.second ? action(w.second) : undefined;
  const content = (
    <View
      accessibilityLiveRegion="polite"
      style={{ padding: full ? 24 : 16, alignItems: full ? 'center' : 'stretch', gap: 12 }}
    >
      <View style={{ flexDirection: full ? 'column' : 'row', alignItems: 'center', gap: 12 }}>
        <Wisp
          clip={w.scenario === 'down' ? 'sleepy' : w.scenario === 'alreadyDone' ? 'cheer' : 'daydream'}
          width={full ? 156 : 56}
          still
        />
        <View style={{ flexShrink: 1, gap: full ? 8 : 2 }}>
          <Text
            style={[
              full ? textTheme.titleLarge : textTheme.titleMedium,
              { fontWeight: '700', color: p.ink, textAlign: full ? 'center' : 'left' },
            ]}
          >
            {w.headline}
          </Text>
          <Text style={{ fontSize: 17, lineHeight: 23, color: p.ink, textAlign: full ? 'center' : 'left' }}>
            {w.line}
          </Text>
        </View>
      </View>
      {(main || options.onDismiss) && (
        <GlassButton
          label={main ? (options.actionLabel ?? label(w.action)) : 'OK'}
          onPressed={main ?? options.onDismiss}
        />
      )}
      {second && w.second && (
        <GlassTextButton label={w.second === 'ok' ? 'Not now' : label(w.second)} onPressed={second} />
      )}
    </View>
  );
  return full ? (
    <View style={{ flex: 1, justifyContent: 'center', padding: 20 }}>
      <PaperCard>{content}</PaperCard>
    </View>
  ) : (
    <Glass strong>{content}</Glass>
  );
}
export function ErrorCard(options: ErrorCardProps) {
  return <ErrorView options={options} full={false} />;
}
export function ErrorPage(options: ErrorPageProps) {
  return <ErrorView options={options} full />;
}
