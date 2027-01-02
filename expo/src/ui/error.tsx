import * as Clipboard from 'expo-clipboard';
import { useEffect, useMemo, useState } from 'react';
import { Image, Linking, Platform, Pressable, Text, View } from 'react-native';
import NfcManager from 'react-native-nfc-manager';
import Animated, { Easing, useAnimatedStyle, withTiming } from 'react-native-reanimated';
import Svg, { Path } from 'react-native-svg';
import { AppConfig } from '../config/appConfig';
import { ErrorLog } from '../core/errorLog';
import { type ErrorAction, ErrorWords } from '../core/errorWords';
import { Problem } from '../core/problem';
import { usePaper } from '../theme';
import { wispPicture } from './art';
import { GlassTextButton, PaperButton } from './controls';
import { errorDetails } from './errorDetails';
import { GlassMessageScreen } from './list';
import { useLogin } from './login';
import { useNavigation } from './navigation';
import { useSheets } from './sheets';
import { Glass } from './surfaces';
import type { ErrorCardProps, ErrorPageProps } from './types';

function asProblem(p: ErrorCardProps['problem']) {
  return p instanceof Problem
    ? p
    : Problem.local(p.title, {
        type: p.type ?? p.code ?? undefined,
        status: p.status ?? undefined,
        detail: p.detail,
      });
}
export function errorWords(options: ErrorCardProps) {
  return ErrorWords.of(asProblem(options.problem), options);
}
export function noteProblem(problem: Problem, screen: string, size: string) {
  const entry = ErrorLog.of(problem) ?? ErrorLog.record(problem);
  entry.shown ??= `${screen} ${size}`;
}
function Details({ problem, words }: { problem: Problem; words: ErrorWords }) {
  const p = usePaper();
  const sheets = useSheets();
  const { label, time, text } = errorDetails(problem, words);
  const copy = async () => {
    await Clipboard.setStringAsync(text);
    sheets.showToast('Details copied');
  };
  function row(title: string, value: string) {
    return (
      <View style={{ flexDirection: 'row', gap: 12, paddingVertical: 5 }}>
        <Text style={{ fontSize: 17, color: p.ink }}>{title}</Text>
        <Text style={{ flex: 1, fontSize: 17, fontWeight: '600', color: p.ink, textAlign: 'right' }}>{value}</Text>
      </View>
    );
  }
  return (
    <View style={{ borderRadius: 14, backgroundColor: p.fill, marginTop: 14, paddingTop: 8, paddingHorizontal: 14 }}>
      {row('Code', label)}
      {problem.reference && row('Reference', problem.reference)}
      {row('Time', time)}
      <View style={{ height: 1, backgroundColor: p.separator, marginVertical: 6 }} />
      <Pressable
        accessibilityRole="button"
        onPress={() => void copy()}
        style={{ minHeight: 44, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8 }}
      >
        <Svg width={20} height={20}>
          <Path d="M6 6H17V18H6Z M3 14V2H14" stroke={p.link} strokeWidth={1.6} fill="none" />
        </Svg>
        <Text style={{ color: p.link, fontSize: 17, fontWeight: '700' }}>Copy details</Text>
      </Pressable>
    </View>
  );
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
  const p = usePaper();
  const nav = useNavigation();
  const { auth } = useLogin();
  const [open, setOpen] = useState(false);
  const chevron = useAnimatedStyle(() => ({
    transform: [{ rotate: withTiming(open ? '180deg' : '0deg', { duration: 180, easing: Easing.linear }) }],
  }));
  const sheet = !!beforeAction;
  const big = full || sheet;
  const problem = useMemo(() => asProblem(options.problem), [options.problem]);
  const w = ErrorWords.of(problem, options);
  useEffect(() => {
    if (!w.silent || !full) noteProblem(problem, options.screen, full ? 'full' : sheet ? 'sheet' : 'inline');
  }, [full, sheet, problem, options.screen, w.silent]);
  if (w.silent) return null;
  const action = (name: ErrorAction) => {
    if (options.actions?.[name]) return options.actions[name];
    if (name === 'retry') return options.onRetry;
    if (name === 'ok') return options.onDismiss ?? (() => {});
    if (name === 'goBack')
      return () => {
        options.onDismiss?.();
        if (!sheet) nav.pop();
      };
    if (name === 'signIn') return () => void auth.signOut();
    if (name === 'seePlans' || name === 'changeCard' || name === 'addCard') return () => nav.push('subscription');
    if (name === 'seeOwed') return () => nav.push('owed');
    if (name === 'openSettings' && Platform.OS === 'android') return () => void NfcManager.goToNfcSetting();
    if (name === 'getHelp')
      return () => {
        const subject = encodeURIComponent(`LazyTax: ${w.headline}`);
        const body = encodeURIComponent(errorDetails(problem, w).text);
        void Linking.openURL(`mailto:support@lazytax.club?subject=${subject}&body=${body}`).catch(() => {});
      };
    return undefined;
  };
  function press(handler: () => void) {
    beforeAction?.();
    handler();
  }
  let main = action(w.action);
  let label = options.actionLabel ?? ErrorWords.label(w.action);
  if (!main && w.action === 'openSettings') {
    main = options.onRetry;
    label = ErrorWords.label('retry');
  }
  if (!main && options.onDismiss) {
    main = options.onDismiss;
    label = ErrorWords.label('ok');
  }
  const second = w.second && (main || w.second !== 'getHelp') ? action(w.second) : undefined;
  const details = AppConfig.current.landscape === 'pichu' && (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ expanded: open }}
      onPress={() => setOpen(!open)}
      style={{
        alignSelf: 'center',
        minHeight: 48,
        paddingHorizontal: 12,
        flexDirection: 'row',
        gap: 2,
        alignItems: 'center',
      }}
    >
      <Text style={{ color: p.ink, fontSize: 17, fontWeight: '600' }}>Details</Text>
      <Animated.View style={chevron}>
        <Svg width={22} height={22}>
          <Path d="M5 8L11 14L17 8" stroke={p.ink} strokeWidth={2} fill="none" />
        </Svg>
      </Animated.View>
    </Pressable>
  );
  const height = sheet
    ? 150
    : w.scenario === 'down'
      ? 132
      : w.scenario === 'unknown' || w.scenario === 'fix'
        ? 150
        : 200;
  const pose = (
    <Image
      source={wispPicture(ErrorWords.pose(w.scenario))}
      resizeMode="contain"
      style={{ height, width: '100%', transform: [{ translateY: sheet ? 0 : w.scenario === 'down' ? 20 : 14 }] }}
    />
  );
  const words = (
    <View style={{ flexShrink: 1, gap: big ? 8 : 2, paddingRight: !big && options.onDismiss ? 24 : 0 }}>
      <Text
        style={{
          fontSize: big ? 24 : 19,
          lineHeight: big ? 29 : 24,
          fontWeight: big ? '700' : '600',
          letterSpacing: big ? -0.24 : -0.2,
          color: p.ink,
          textAlign: big ? 'center' : 'left',
        }}
      >
        {w.headline}
      </Text>
      <Text style={{ fontSize: 17, lineHeight: 23, color: p.ink, textAlign: big ? 'center' : 'left' }}>{w.line}</Text>
    </View>
  );
  const content = (
    <View
      accessibilityLiveRegion="polite"
      style={{
        padding: full ? 20 : sheet ? 0 : 16,
        paddingTop: full ? 30 : sheet ? 0 : 16,
        paddingBottom: full ? 10 : sheet ? 0 : 16,
      }}
    >
      {sheet && <View style={{ marginBottom: 12 }}>{pose}</View>}
      {big ? (
        words
      ) : (
        <View style={{ flexDirection: 'row', gap: 14, alignItems: 'center' }}>
          <Image
            source={wispPicture(ErrorWords.face(w.scenario))}
            resizeMode="cover"
            style={{ height: 56, width: 56, borderRadius: 28, backgroundColor: p.dark ? '#203451' : '#d4efff' }}
          />
          {words}
        </View>
      )}
      {open && <Details problem={problem} words={w} />}
      <View
        style={{
          marginTop: big ? 20 : 14,
          flexDirection: big ? 'column' : 'row',
          alignItems: big ? 'stretch' : 'center',
        }}
      >
        {main && (
          <View style={{ flex: big ? undefined : 1 }}>
            <PaperButton label={label} kind={big ? 'primary' : 'secondary'} onPressed={() => press(main)} />
          </View>
        )}
        {big && second && w.second && (
          <View style={{ marginTop: sheet ? 12 : 6 }}>
            {sheet ? (
              <PaperButton
                label={w.second === 'ok' ? 'Not now' : ErrorWords.label(w.second)}
                kind="secondary"
                onPressed={() => press(second)}
              />
            ) : (
              <GlassTextButton label={w.second === 'ok' ? 'Not now' : ErrorWords.label(w.second)} onPressed={second} />
            )}
          </View>
        )}
        {details}
      </View>
      {!big && options.onDismiss && (
        <Pressable
          accessibilityLabel="Close"
          accessibilityRole="button"
          onPress={options.onDismiss}
          style={{
            position: 'absolute',
            right: 2,
            top: 2,
            width: 44,
            height: 44,
            alignItems: 'center',
            justifyContent: 'center',
          }}
        >
          <Svg width={22} height={22}>
            <Path d="M5 5L17 17M5 17L17 5" stroke={p.muted} strokeWidth={2} />
          </Svg>
        </Pressable>
      )}
    </View>
  );
  if (sheet) return content;
  if (!full) return <Glass strong>{content}</Glass>;
  return (
    <GlassMessageScreen
      embedded
      message={
        <>
          {pose}
          {/* Solid: the sloth sits behind its edge. */}
          <View
            style={{
              borderRadius: 28,
              backgroundColor: p.glass,
              boxShadow: p.dark
                ? '0px 1px 3px #00000045, 0px 6px 16px -8px #00000099'
                : '0px 1px 3px #14304a14, 0px 5px 16px -8px #14304a4d',
            }}
          >
            {content}
          </View>
        </>
      }
    />
  );
}

export function ErrorCard({ beforeAction, ...options }: ErrorCardProps & { beforeAction?: () => void }) {
  return <ErrorView options={options} beforeAction={beforeAction} full={false} />;
}
export function ErrorPage(options: ErrorPageProps) {
  return <ErrorView options={options} full />;
}
