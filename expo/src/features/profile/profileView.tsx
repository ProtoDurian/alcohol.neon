import * as Clipboard from 'expo-clipboard';
import { useFocusEffect } from 'expo-router';
import { useCallback, useEffect, useMemo, useReducer, useRef, useState } from 'react';
import { Platform, Pressable, StyleSheet, Text, View } from 'react-native';
import Animated, {
  Easing,
  interpolateColor,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import Svg, { Path } from 'react-native-svg';
import type { UserPrincipalRes } from '../../api/zinc';
import { AppConfig } from '../../config/appConfig';
import { NoStakeWords } from '../../config/features';
import type { Problem } from '../../core/problem';
import { useFeatures, useSession } from '../../session/hooks';
import { glassMotion, textTheme, useAppearance, usePaper } from '../../theme';
import {
  ErrorPage,
  GlassBanner,
  GlassFooter,
  GlassHeading,
  GlassLoadingScreen,
  GlassPage,
  GlassRow,
  GlassSection,
  GlassTextButton,
  PaperButton,
  PaperCard,
  PaperRows,
  useNavigation,
  usePressScale,
  useReducedMotion,
  useSheets,
} from '../../ui';
import { formatMoney } from '../dashboard/owed';
import { openDevConfig } from '../dev/devConfigView';
import { confirmStorePlanBeforeDelete } from '../subscription/deleteWarning';
import { HintStore } from '../subscription/hintStore';
import { subscriptionControllerFor } from '../subscription/subscriptionController';
import { VisitController } from '../visit/visitController';
import { Icon, Tile } from './icons';
import { PlanStage } from './planStage';
import { firstName } from './planStageRules';
import { VisitRow } from './visitRow';

/**
 * Profile: who you are and what you owe, the visit streak, the places it opens,
 * then Appearance. Seven taps on the name open the developer menu.
 */
export function ProfileView({ tab = false }: { tab?: boolean }) {
  const session = useSession();
  const { stakes } = useFeatures();
  const nav = useNavigation();
  const sheets = useSheets();
  const p = usePaper();
  const [user, setUser] = useState<UserPrincipalRes | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<Problem | null>(null);
  const [deleting, setDeleting] = useState(false);
  const [owed, setOwed] = useState({ amount: 0, currency: null as string | null });
  const [visits, setVisits] = useState<VisitController | null>(null);
  const [, redraw] = useReducer((n: number) => n + 1, 0);
  const plan = useMemo(() => subscriptionControllerFor(session), [session, session.userId]);
  const hints = useMemo(() => new HintStore(session.userId), [session.userId]);
  const taps = useRef({ count: 0, timer: undefined as ReturnType<typeof setTimeout> | undefined });
  useEffect(() => () => plan?.dispose(), [plan]);
  useEffect(() => () => clearTimeout(taps.current.timer), []);
  useEffect(() => visits?.subscribe(redraw), [visits]);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    const status = plan?.loadStatus();
    const me = await session.users.me();
    await status;
    if (me.ok) setUser(me.value.principal);
    else setError(me.problem);
    setLoading(false);
  }, [session, plan]);
  useEffect(() => void load(), [load]);

  // Today keeps these up to date, so read what it saved each time Me shows.
  useFocusEffect(
    useCallback(() => {
      const next = new VisitController(session);
      setVisits(next);
      void next.refresh();
      const uid = session.userId;
      if (uid)
        void session.cache.load(uid).then(saved => {
          setOwed({
            amount: Number(saved?.overview.totalDebt) || 0,
            currency: saved?.overview.habits?.[0]?.stake.currency ?? null,
          });
        });
    }, [session]),
  );

  function onNameTap() {
    const t = taps.current;
    clearTimeout(t.timer);
    t.timer = setTimeout(() => {
      t.count = 0;
    }, 2000);
    if (++t.count >= 7) {
      t.count = 0;
      clearTimeout(t.timer);
      void openDevConfig(nav, sheets);
    }
  }

  // Permanently deletes the account after an irreversible confirmation. A 409
  // means what is owed blocks it; the error sheet says so.
  async function deleteAccount() {
    if (!(await confirmStorePlanBeforeDelete(nav, session))) return;
    const confirmed = await sheets.showGlassConfirm({
      title: 'Delete account?',
      message: `This permanently deletes your account and sign-in: your profile, habits, history, vacations, freeze balances, ${stakes ? 'payment details and ' : ''}settings. It can’t be undone.${stakes ? '\n\nPast charity-donation records are kept for accounting, with your personal details removed.' : ''}`,
      confirmLabel: 'Delete account',
    });
    if (!confirmed) return;
    const auth = session.auth;
    const uid = session.userId;
    // Zinc needs Apple's permission to disconnect Apple. Deletion never waits on
    // Apple: any doubt skips the question.
    let appleCode: string | null = null;
    let askApple = false;
    if (Platform.OS === 'ios' && uid && (await auth.nativeStore.signedInWithApple(uid))) {
      const has = await session.users.hasAppleToken();
      askApple = has.ok && !has.value;
    }
    if (askApple) {
      appleCode = (await auth.confirmApple()) ?? null;
      if (!appleCode) {
        const anyway = await sheets.showGlassConfirm({
          title: 'Apple unavailable',
          message: 'You can still delete your LazyTax account. We can’t disconnect Apple without confirmation.',
          confirmLabel: 'Delete anyway',
        });
        if (!anyway) return;
      }
    }
    setDeleting(true);
    const res = await session.users.deleteMe({ appleCode });
    if (res.ok) {
      // The sign-in screen shows the notice; without it, a toast does.
      if (AppConfig.current.socialSignIn) auth.signedOutNotice = 'Account deleted.';
      else sheets.showGlassToast('Account deleted.');
      void auth.signOut();
      return;
    }
    setDeleting(false);
    void sheets.showErrorSheet({
      problem: res.problem,
      screen: 'profile',
      doing: 'delete your account',
      thing: 'account',
      onRetry: () => void deleteAccount(),
    });
  }

  if (loading) return <GlassLoadingScreen />;
  if (error)
    return (
      <GlassPage title="Profile" tab={tab}>
        <ErrorPage problem={error} screen="profile" doing="open Me" onRetry={() => void load()} />
      </GlassPage>
    );

  const claims = session.auth.claims();
  const username = user?.username?.trim() ?? '';
  const email = claims?.email ?? user?.email ?? '';
  const handle = username || email.trim();
  return (
    <GlassPage title="Profile" tab={tab}>
      {user && !user.active && (
        <GlassBanner icon={<Icon name="block" color={p.error} />} title="Your account is inactive" error />
      )}
      <PlanStage
        controller={plan}
        store={hints}
        name={firstName(claims?.name) ?? (username || null)}
        daysUsed={visits?.daysUsed ?? null}
      >
        <PaperCard>
          <View style={{ padding: 16, flexDirection: 'row', alignItems: 'center', gap: 14 }}>
            <View
              style={{
                width: 56,
                height: 56,
                borderRadius: 28,
                backgroundColor: p.accent,
                alignItems: 'center',
                justifyContent: 'center',
              }}
            >
              <Text style={{ color: p.onAccent, fontSize: 24, fontWeight: '600' }}>
                {handle ? handle[0].toUpperCase() : 'U'}
              </Text>
            </View>
            <View style={{ flex: 1 }}>
              <UsernameLine username={username} fallback={email || 'User'} onNameTap={onNameTap} />
              {!!email && (
                <Text numberOfLines={1} style={{ color: p.muted, fontSize: 14, lineHeight: 20 }}>
                  {email}
                </Text>
              )}
              {user?.emailVerified && (
                <Text style={{ color: p.link, fontSize: 14, lineHeight: 20, fontWeight: '600' }}>✓ Verified</Text>
              )}
            </View>
          </View>
          {stakes && owed.amount > 0 && (
            <>
              <View style={{ marginLeft: 58, marginRight: 16, height: 1, backgroundColor: p.separator }} />
              <PaperRows>
                <GlassRow
                  leading={<Tile name="owed" tint="rose" />}
                  title="Owed"
                  subtitle="Missed days and how they are charged"
                  value={formatMoney(owed.amount, owed.currency)}
                  valueOwed
                  onTap={() => nav.push('owed')}
                />
              </PaperRows>
            </>
          )}
        </PaperCard>
      </PlanStage>
      {visits && (
        <VisitRow
          days={visits.loading ? null : (visits.streak?.current ?? 0)}
          onTap={() => nav.push('visit', { visits })}
        />
      )}
      <GlassSection title="Checking off" raised>
        <GlassRow
          leading={<Tile name="run" tint="strava" />}
          title="Strava"
          subtitle="Habits tick themselves off from your activities"
          onTap={() => nav.push('strava')}
        />
        <GlassRow
          leading={<Tile name="nfc" tint="sky" />}
          title="NFC tags"
          subtitle="See which habit a tag ticks off"
          onTap={() => nav.push('tag-inspector')}
        />
      </GlassSection>
      <GlassSection title={stakes ? 'Stakes' : NoStakeWords.accountability} raised>
        <GlassRow
          leading={<Tile name="friends" tint="sky" />}
          title="Friends"
          subtitle="Who hears when you miss"
          onTap={() => nav.selectTab('friends')}
        />
        {stakes && (
          <GlassRow
            leading={<Tile name="heart" tint="rose" />}
            title="Charities"
            subtitle="Where money stakes go"
            onTap={() => nav.push('charity-picker', { selectionMode: false })}
          />
        )}
      </GlassSection>
      <GlassSection title="Breaks" raised>
        <GlassRow
          leading={<Tile name="beach" tint="amber" />}
          title="Vacations"
          subtitle="Pause every habit for a date range"
          onTap={() => nav.push('vacations')}
        />
      </GlassSection>
      <GlassSection title="Account" raised>
        <GlassRow
          leading={<Tile name="settings" tint="sand" />}
          title="Settings"
          subtitle={stakes ? 'Timezone and card' : 'Timezone'}
          onTap={() => nav.push('settings')}
        />
        <GlassRow
          leading={<Tile name="premium" tint="amber" />}
          title="Plan"
          subtitle="See or change your plan"
          onTap={() => nav.push('subscription')}
        />
      </GlassSection>
      <AppearanceChoice />
      <View style={{ marginTop: 24, gap: 8, alignItems: 'stretch' }}>
        <PaperButton
          label="Sign out"
          kind="danger"
          onPressed={deleting ? undefined : () => void session.auth.signOut()}
        />
        <View style={{ alignItems: 'center' }}>
          <GlassTextButton
            label={deleting ? 'Deleting…' : 'Delete account'}
            destructive
            onPressed={deleting ? undefined : () => void deleteAccount()}
          />
        </View>
      </View>
    </GlassPage>
  );
}

// The @username on one line, shrinking before it is cut, with a copy icon that
// copies it without the @ (friend search doesn't take one).
function UsernameLine({
  username,
  fallback,
  onNameTap,
}: {
  username: string;
  fallback: string;
  onNameTap: () => void;
}) {
  const p = usePaper();
  const [copied, setCopied] = useState(false);
  const hide = useRef<ReturnType<typeof setTimeout>>(undefined);
  useEffect(() => () => clearTimeout(hide.current), []);
  async function copy() {
    await Clipboard.setStringAsync(username);
    clearTimeout(hide.current);
    setCopied(true);
    hide.current = setTimeout(() => setCopied(false), 2200);
  }
  return (
    <View style={{ minHeight: 28, flexDirection: 'row', alignItems: 'center' }}>
      <Pressable onPress={onNameTap} style={{ flexShrink: 1 }}>
        <Text
          numberOfLines={1}
          adjustsFontSizeToFit
          minimumFontScale={0.7}
          style={{ fontSize: 20, lineHeight: 26, fontWeight: '600', letterSpacing: -0.3, color: p.ink }}
        >
          {username ? `@${username}` : fallback}
        </Text>
      </Pressable>
      {!!username && (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Copy username"
          onPress={() => void copy()}
          style={{ height: 28, justifyContent: 'center', paddingLeft: 7 }}
        >
          <Svg width={16} height={16} viewBox="0 0 24 24" fill="none" stroke={p.muted} strokeWidth={2}>
            <Path d="M11 8h7a3 3 0 0 1 3 3v7a3 3 0 0 1-3 3h-7a3 3 0 0 1-3-3v-7a3 3 0 0 1 3-3zM4 16q-1 0-1-2V5q0-2 2-2h9q2 0 2 2" />
          </Svg>
          {copied && (
            <View
              accessibilityLiveRegion="polite"
              style={{
                position: 'absolute',
                right: -8,
                bottom: 27,
                height: 25,
                minWidth: 66,
                paddingHorizontal: 10,
                borderRadius: 13,
                backgroundColor: p.accent,
                alignItems: 'center',
                justifyContent: 'center',
              }}
            >
              <Text style={{ color: p.onAccent, fontSize: 12, fontWeight: '600' }}>Copied</Text>
            </View>
          )}
        </Pressable>
      )}
    </View>
  );
}

// System, Light or Dark, applied at once and saved on this device.
function AppearanceChoice() {
  const p = usePaper();
  const { mode, set } = useAppearance();
  const options = [
    ['system', 'System'],
    ['light', 'Light'],
    ['dark', 'Dark'],
  ] as const;
  const selectedFill = p.dark ? '#5e5e78' : p.glass;
  return (
    <View>
      <GlassHeading text="Appearance" link />
      <View
        style={{ padding: 3, borderRadius: 13, flexDirection: 'row', backgroundColor: p.dark ? '#00000047' : p.track }}
      >
        {options.map(([value, label]) => (
          <AppearanceOption
            key={value}
            label={label}
            on={mode === value}
            fill={selectedFill}
            onTap={() => void set(value)}
          />
        ))}
      </View>
      <GlassFooter
        large
        text={`${mode === 'system' ? 'Follows your phone’s setting. ' : ''}Widgets, Live Activities and the launch screen always follow your phone.`}
      />
    </View>
  );
}

// One option: the raised paper and its shadow fade in when it is selected.
function AppearanceOption({ label, on, fill, onTap }: { label: string; on: boolean; fill: string; onTap: () => void }) {
  const p = usePaper();
  const still = useReducedMotion();
  const level = useSharedValue(on ? 1 : 0);
  useEffect(() => {
    level.value = withTiming(on ? 1 : 0, {
      duration: still ? 0 : glassMotion.fast,
      easing: Easing.bezier(...glassMotion.curve),
    });
  }, [level, on, still]);
  const tint = useAnimatedStyle(() => ({
    backgroundColor: interpolateColor(level.value, [0, 1], ['#00000000', fill]),
  }));
  const shade = useAnimatedStyle(() => ({ opacity: level.value }));
  const { motion, ...handlers } = usePressScale(0.97);
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ selected: on }}
      onPress={onTap}
      {...handlers}
      style={{ flex: 1 }}
    >
      <Animated.View style={[{ height: 38, borderRadius: 10, alignItems: 'center', justifyContent: 'center' }, motion]}>
        <Animated.View
          pointerEvents="none"
          style={[StyleSheet.absoluteFill, { borderRadius: 10, boxShadow: '0px 1px 3px #00000033' }, shade]}
        />
        <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { borderRadius: 10 }, tint]} />
        <Text style={[textTheme.labelLarge, { color: p.ink, fontSize: 15, fontWeight: on ? '600' : '500' }]}>
          {label}
        </Text>
      </Animated.View>
    </Pressable>
  );
}
