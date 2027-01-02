import { useEffect, useState, useSyncExternalStore } from 'react';
import { ActivityIndicator, Text, View } from 'react-native';
import { GestureDetector, Pressable as GesturePressable, usePanGesture } from 'react-native-gesture-handler';
import Animated, { Easing, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import { scheduleOnRN } from 'react-native-worklets';
import type { VacationRes } from '../../api/zinc';
import { NoStakeWords } from '../../config/features';
import { ErrorWords } from '../../core/errorWords';
import { useFeatures, useSession } from '../../session/hooks';
import { alpha, appColors, textTheme, usePaper } from '../../theme';
import {
  AppLoader,
  ErrorCard,
  ErrorPage,
  Glass,
  GlassButton,
  GlassFooter,
  GlassIconButton,
  GlassPage,
  GlassRow,
  GlassSection,
  isCupertino,
  PaperButton,
  useNavigation,
  useReducedMotion,
  useSheets,
} from '../../ui';
import { Icon } from '../profile/icons';
import { tierLabel } from '../subscription/tier';
import { showUpgradeSheet } from '../subscription/upgradeSheet';
import { dateOnly, plusDays } from '../visit/visitStreak';
import { days, longDate, vacationDates } from './dates';
import { VacationIcon, type VacationIconName } from './icons';
import { VacationController } from './vacationController';

function Upcoming({ c, id, title, subtitle }: { c: VacationController; id: string; title: string; subtitle: string }) {
  const p = usePaper();
  const sheets = useSheets();
  const still = useReducedMotion();
  const offset = useSharedValue(0);
  const width = useSharedValue(0);
  const busy = c.busy.has(id);
  const [confirming, setConfirming] = useState(false);
  async function remove() {
    if (busy || confirming) return;
    setConfirming(true);
    try {
      const agreed = await sheets.showGlassConfirm({
        title: 'Delete this vacation?',
        message: `${title} is removed.`,
        confirmLabel: 'Delete',
        destructive: true,
      });
      if (agreed) await c.change(id, false);
    } finally {
      offset.value = still ? 0 : withTiming(0, { duration: 200, easing: Easing.linear });
      setConfirming(false);
    }
  }
  const pan = usePanGesture({
    enabled: !busy && !confirming,
    activeOffsetX: -10,
    failOffsetY: [-10, 10],
    onUpdate: event => {
      'worklet';
      offset.value = Math.max(-width.value, Math.min(0, event.translationX));
    },
    onDeactivate: event => {
      'worklet';
      const dismiss = !event.canceled && (event.translationX < -width.value * 0.4 || event.velocityX < -700);
      if (still) {
        offset.value = 0;
        if (dismiss) scheduleOnRN(remove);
        return;
      }
      const to = dismiss ? -width.value : 0;
      const duration = width.value > 0 ? (200 * Math.abs(to - offset.value)) / width.value : 0;
      offset.value = withTiming(to, { duration, easing: Easing.linear }, finished => {
        if (finished && dismiss) scheduleOnRN(remove);
      });
    },
  });
  const shift = useAnimatedStyle(() => ({ transform: [{ translateX: offset.value }] }));
  const background = useAnimatedStyle(() => ({ opacity: offset.value < 0 ? 1 : 0 }));
  return (
    <GestureDetector gesture={pan}>
      <View
        style={{ overflow: 'hidden' }}
        onLayout={event => {
          width.value = event.nativeEvent.layout.width;
        }}
      >
        <Animated.View
          pointerEvents="none"
          importantForAccessibility="no-hide-descendants"
          style={[
            {
              position: 'absolute',
              inset: 0,
              alignItems: 'flex-end',
              justifyContent: 'center',
              paddingRight: 20,
              backgroundColor: p.error,
            },
            background,
          ]}
        >
          <Text style={{ color: 'white', fontWeight: '600' }}>Delete</Text>
        </Animated.View>
        <Animated.View style={shift}>
          <GesturePressable
            // As in Flutter: pressing and holding deletes on Android only.
            onLongPress={isCupertino() ? undefined : remove}
            accessibilityActions={[{ name: 'delete', label: 'Delete' }]}
            onAccessibilityAction={remove}
          >
            <GlassRow
              leading={<VacationIcon name="event" color={p.muted} size={22} />}
              title={title}
              subtitle={subtitle}
              trailing={busy ? <ActivityIndicator size="small" color={p.primary} /> : null}
            />
          </GesturePressable>
        </Animated.View>
      </View>
    </GestureDetector>
  );
}
/** The active vacation: how long is left, and End today. */
function ActiveCard({ c, res }: { c: VacationController; res: VacationRes }) {
  const p = usePaper();
  const sheets = useSheets();
  const { title, subtitle, end } = vacationDates(res, false);
  const left = end ? days(dateOnly(new Date()), end) : null;
  const line = (icon: VacationIconName, text: string) => (
    <View style={{ flexDirection: 'row', alignItems: 'flex-start', marginTop: 6 }}>
      <VacationIcon name={icon} color={p.muted} size={16} />
      <View style={{ width: 8 }} />
      <Text style={[textTheme.bodyMedium, { flex: 1, color: p.muted }]}>{text}</Text>
    </View>
  );
  return (
    <Glass style={{ marginTop: 8 }}>
      <View style={{ paddingHorizontal: 18, paddingTop: 16, paddingBottom: 18 }}>
        <View style={{ flexDirection: 'row' }}>
          <Text style={[textTheme.labelLarge, { flex: 1, color: appColors.vacation, fontWeight: '600' }]}>
            On vacation now
          </Text>
          {left != null && (
            <Text style={[textTheme.labelLarge, { color: p.muted }]}>
              {left <= 1 ? 'Last day' : `${left} days left`}
            </Text>
          )}
        </View>
        <View style={{ height: 6 }} />
        <Text style={[textTheme.headlineMedium, { color: p.ink, fontWeight: '700' }]}>{title}</Text>
        <View style={{ height: 4 }} />
        {line(
          'pause',
          end ? `Every habit is paused. They resume on ${longDate(plusDays(end, 1))}.` : 'Every habit is paused.',
        )}
        {line('globe', subtitle)}
        <View style={{ height: 16 }} />
        <GlassButton
          label="End today"
          secondary
          busy={c.busy.has(res.id)}
          onPressed={async () => {
            if (
              await sheets.showGlassConfirm({
                title: 'End vacation today?',
                message: 'Your habits resume tomorrow.',
                confirmLabel: 'End today',
                destructive: false,
              })
            )
              await c.change(res.id, true);
          }}
        />
      </View>
    </Glass>
  );
}
export function VacationList() {
  const session = useSession(),
    nav = useNavigation(),
    sheets = useSheets(),
    p = usePaper();
  const { stakes } = useFeatures();
  const [c] = useState(() => new VacationController(session));
  const [pastOpen, setPastOpen] = useState(false);
  const still = useReducedMotion();
  const ios = isCupertino();
  useSyncExternalStore(c.subscribe, c.snapshot);
  useEffect(() => {
    void c.load();
  }, [c]);
  const allowed = c.allowedThisYear;
  const showLimit = () => {
    const key = tierLabel(c.plan?.key ?? '');
    const plan = key ? `Your ${key} plan` : 'Your plan';
    void showUpgradeSheet(
      nav,
      {
        limit: 'vacations',
        title: allowed === 0 ? 'Vacations need a paid plan' : 'No vacations left this year',
        message:
          allowed === 0
            ? 'A vacation pauses every habit while you are away.'
            : `${plan} gives ${allowed} vacation${allowed === 1 ? '' : 's'} a year, and you have used ${c.usedThisYear}. You can add more from 1 January.`,
      },
      sheets,
    );
  };
  const schedule = () => (c.atLimit ? showLimit() : nav.push('new-vacation', { controller: c }));
  const active = c.items.filter(i => i.status === 'active'),
    upcoming = c.items.filter(i => i.status === 'upcoming'),
    past = c.items.filter(i => i.status === 'ended').reverse();
  const ready = c.phase === 'ready';
  // As in Flutter: the button grows in from nothing when it appears, and shrinks away.
  const showFab = ready && !ios && c.items.length > 0;
  const fab = useSharedValue(0);
  useEffect(() => {
    const to = showFab ? 1 : 0;
    fab.value = still ? to : withTiming(to, { duration: 200, easing: Easing.bezier(0, 0, 0.58, 1) });
  }, [fab, showFab, still]);
  const fabMotion = useAnimatedStyle(() => ({ transform: [{ scale: fab.value }] }));
  return (
    <GlassPage
      title="Vacations"
      onRefresh={ready ? () => c.load() : undefined}
      actions={
        ready && ios ? (
          // At the limit it looks off and explains why when tapped.
          <View style={{ opacity: c.atLimit ? 0.4 : 1 }}>
            <GlassIconButton icon={<Icon name="addRound" size={22} />} label="Schedule vacation" onTap={schedule} />
          </View>
        ) : undefined
      }
      floatingActionButton={
        !ios ? (
          <Animated.View
            pointerEvents={showFab ? 'auto' : 'none'}
            accessibilityElementsHidden={!showFab}
            importantForAccessibility={showFab ? 'auto' : 'no-hide-descendants'}
            style={fabMotion}
          >
            <PaperButton
              label="Schedule vacation"
              icon={<Icon name="addRound" color={c.atLimit ? p.ink : p.onAccent} size={22} />}
              expand={false}
              kind={c.atLimit ? 'secondary' : 'primary'}
              onPressed={schedule}
            />
          </Animated.View>
        ) : null
      }
    >
      {c.phase === 'loading' ? (
        <View style={{ height: 320 }}>
          <AppLoader />
        </View>
      ) : c.error ? (
        <ErrorPage
          problem={c.error}
          screen="vacations"
          doing="open Vacations"
          thing="vacation"
          onRetry={() => c.load()}
        />
      ) : (
        <>
          {c.actionError && (
            <ErrorCard
              problem={c.actionError.problem}
              screen="vacations"
              doing={c.actionError.doing}
              thing="vacation"
              onRetry={c.actionError.retry}
              onDismiss={() => c.clearActionError()}
              actions={{ goBack: () => c.clearActionError() }}
              actionLabel={ErrorWords.of(c.actionError.problem).scenario === 'gone' ? 'OK' : undefined}
            />
          )}
          {allowed != null && (
            <GlassSection>
              <GlassRow
                leading={<Icon name="beachRound" color={appColors.vacation} size={22} />}
                title={allowed === 0 ? 'No vacations on your plan' : `${c.usedThisYear} of ${allowed} used this year`}
                subtitle={
                  c.atLimit ? 'Tap to see your options' : c.maxDays ? `Up to ${c.maxDays} days each` : undefined
                }
                onTap={c.atLimit ? showLimit : undefined}
                chevron={c.atLimit}
              />
            </GlassSection>
          )}
          {!c.items.length && (
            <Glass style={{ marginTop: 8 }}>
              <View style={{ paddingHorizontal: 20, paddingTop: 24, paddingBottom: 20, alignItems: 'center' }}>
                <View
                  style={{
                    width: 56,
                    height: 56,
                    borderRadius: 28,
                    alignItems: 'center',
                    justifyContent: 'center',
                    backgroundColor: alpha(appColors.vacation, 0.16),
                  }}
                >
                  <Icon name="beachRound" color={appColors.vacation} size={28} />
                </View>
                <View style={{ height: 14 }} />
                <Text style={[textTheme.titleMedium, { color: p.ink, fontWeight: '600' }]}>No vacations planned</Text>
                <View style={{ height: 6 }} />
                <Text style={[textTheme.bodyMedium, { color: p.muted, textAlign: 'center' }]}>
                  {stakes
                    ? 'Pause every habit for a date range. Nothing is missed or charged while you’re away.'
                    : NoStakeWords.vacationEmpty}
                </Text>
                <View style={{ height: 18 }} />
                <GlassButton label="Schedule a vacation" secondary={c.atLimit} onPressed={schedule} />
              </View>
            </Glass>
          )}
          {active.map(({ res }) => (
            <ActiveCard key={res.id} c={c} res={res} />
          ))}
          {upcoming.length > 0 && (
            <>
              <GlassSection title="Coming up">
                {upcoming.map(({ res }) => (
                  <Upcoming key={res.id} id={res.id} c={c} {...vacationDates(res)} />
                ))}
              </GlassSection>
              <GlassFooter
                text={
                  ios
                    ? 'Swipe a vacation left to delete it. One that has started can only be ended.'
                    : 'Swipe a vacation away, or press and hold it, to delete it. One that has started can only be ended.'
                }
              />
            </>
          )}
          {past.length > 0 && (
            <GlassSection title="Past">
              {pastOpen ? (
                past.map(({ res }) => (
                  <GlassRow
                    key={res.id}
                    leading={<VacationIcon name="event" color={p.muted} size={22} />}
                    {...vacationDates(res, false)}
                  />
                ))
              ) : (
                <GlassRow
                  leading={<VacationIcon name="history" color={p.muted} size={22} />}
                  title={`${past.length} past vacation${past.length === 1 ? '' : 's'}`}
                  value="Show"
                  onTap={() => setPastOpen(true)}
                />
              )}
              {pastOpen && <GlassRow title="Hide" centered chevron={false} onTap={() => setPastOpen(false)} />}
            </GlassSection>
          )}
        </>
      )}
    </GlassPage>
  );
}
