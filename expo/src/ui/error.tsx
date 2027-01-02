import { Image, Text, View } from 'react-native';
import { ErrorWords } from '../core/errorWords';
import { Problem as CoreProblem } from '../core/problem';
import { textTheme, usePaper } from '../theme';
import { wispPicture } from './art';
import { GlassButton, GlassTextButton } from './controls';
import { useNavigation } from './navigation';
import { Glass, PaperCard } from './surfaces';
import type { ErrorCardProps, ErrorPageProps } from './types';

export function errorWords(options: ErrorCardProps) {
  const p = options.problem;
  const problem =
    p instanceof CoreProblem
      ? p
      : CoreProblem.local(p.title, {
          type: p.type ?? p.code ?? undefined,
          status: p.status ?? undefined,
          detail: p.detail,
        });
  return ErrorWords.of(problem, options);
}

function ErrorView({
  options,
  full,
  beforeAction,
}: {
  options: ErrorCardProps;
  full: boolean;
  beforeAction?: () => void;
}) {
  function press(handler?: () => void) {
    if (!handler) return;
    return () => {
      beforeAction?.();
      handler();
    };
  }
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
        <Image
          source={wispPicture(full ? ErrorWords.pose(w.scenario) : ErrorWords.face(w.scenario))}
          resizeMode="contain"
          style={{ width: full ? 176 : 56, height: full ? (w.scenario === 'down' ? 132 : 150) : 56 }}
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
          label={main ? (options.actionLabel ?? ErrorWords.label(w.action)) : 'OK'}
          onPressed={press(main ?? options.onDismiss)}
        />
      )}
      {second && w.second && (
        <GlassTextButton label={w.second === 'ok' ? 'Not now' : ErrorWords.label(w.second)} onPressed={press(second)} />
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
export function ErrorCard({ beforeAction, ...options }: ErrorCardProps & { beforeAction?: () => void }) {
  return <ErrorView options={options} beforeAction={beforeAction} full={false} />;
}
export function ErrorPage(options: ErrorPageProps) {
  return <ErrorView options={options} full />;
}
