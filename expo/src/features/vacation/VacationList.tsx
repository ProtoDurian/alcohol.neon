import { useEffect, useState, useSyncExternalStore } from 'react';
import { Text, View } from 'react-native';
import { GestureDetector, Pressable as GesturePressable, usePanGesture } from 'react-native-gesture-handler';
import Animated, { Easing, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import { scheduleOnRN } from 'react-native-worklets';
import { NoStakeWords } from '../../config/features';
import { useFeatures, useSession } from '../../session/hooks';
import { appColors, textTheme, usePaper } from '../../theme';
import {
  AppLoader,
  ErrorCard,
  ErrorPage,
  Glass,
  GlassButton,
  GlassFooter,
  GlassPage,
  GlassRow,
  GlassSection,
  LoadingRing,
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
import { VacationController } from './vacationController';

function Upcoming({ c, id, title, subtitle }: { c: VacationController; id: string; title: string; subtitle: string }) {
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
              backgroundColor: '#b3261e',
            },
            background,
          ]}
        >
          <Text style={{ color: 'white', fontWeight: '600' }}>Delete</Text>
        </Animated.View>
        <Animated.View style={shift}>
          <GesturePressable
            onLongPress={remove}
            accessibilityActions={[{ name: 'delete', label: 'Delete' }]}
            onAccessibilityAction={remove}
          >
            <GlassRow title={title} subtitle={subtitle} trailing={busy ? <LoadingRing size={18} stroke={2} /> : null} />
          </GesturePressable>
        </Animated.View>
      </View>
    </GestureDetector>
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
  return (
    <GlassPage
      title="Vacations"
      onRefresh={ready ? () => c.load() : undefined}
      floatingActionButton={
        ready && c.items.length ? (
          <PaperButton
            label="Schedule vacation"
            expand={false}
            kind={c.atLimit ? 'secondary' : 'primary'}
            onPressed={schedule}
          />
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
            />
          )}
          {allowed != null && (
            <GlassSection>
              <GlassRow
                leading={<Icon name="beachRound" color={appColors.vacation} size={24} />}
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
            <Glass padding={20} style={{ marginTop: 8 }}>
              <View style={{ paddingTop: 4, alignItems: 'center' }}>
                <View
                  style={{
                    width: 56,
                    height: 56,
                    borderRadius: 28,
                    alignItems: 'center',
                    justifyContent: 'center',
                    backgroundColor: `${appColors.vacation}29`,
                  }}
                >
                  <Icon name="beachRound" color={appColors.vacation} size={28} />
                </View>
                <Text style={[textTheme.titleMedium, { marginTop: 14, color: p.ink, fontWeight: '600' }]}>
                  No vacations planned
                </Text>
                <Text style={[textTheme.bodyMedium, { color: p.muted, marginTop: 6, textAlign: 'center' }]}>
                  {stakes
                    ? 'Pause every habit for a date range. Nothing is missed or charged while you’re away.'
                    : NoStakeWords.vacationEmpty}
                </Text>
                <View style={{ alignSelf: 'stretch', marginTop: 18 }}>
                  <GlassButton label="Schedule a vacation" secondary={c.atLimit} onPressed={schedule} />
                </View>
              </View>
            </Glass>
          )}
          {active.map(({ res }) => {
            const { title, subtitle, end } = vacationDates(res);
            const left = end ? days(dateOnly(new Date()), end) : 0;
            return (
              <Glass key={res.id} padding={18} style={{ marginTop: 8, gap: 8 }}>
                <Text style={{ color: p.ink, fontSize: 20, fontWeight: '700' }}>On vacation now</Text>
                <Text style={{ color: p.ink }}>{left <= 1 ? 'Last day' : `${left} days left`}</Text>
                <Text style={{ color: p.ink }}>{title}</Text>
                <Text style={{ color: p.muted }}>{subtitle}</Text>
                <Text style={{ color: p.muted }}>
                  Every habit is paused.{end ? ` They resume on ${longDate(plusDays(end, 1))}.` : ''}
                </Text>
                <GlassButton
                  label="End today"
                  busy={c.busy.has(res.id)}
                  onPressed={async () => {
                    if (
                      await sheets.showGlassConfirm({
                        title: 'End vacation today?',
                        message: 'Your habits resume tomorrow.',
                        confirmLabel: 'End today',
                      })
                    )
                      await c.change(res.id, true);
                  }}
                />
              </Glass>
            );
          })}
          {upcoming.length > 0 && (
            <>
              <GlassSection title="Coming up">
                {upcoming.map(({ res }) => (
                  <Upcoming key={res.id} id={res.id} c={c} {...vacationDates(res)} />
                ))}
              </GlassSection>
              <GlassFooter text="Swipe a vacation away, or press and hold it, to delete it. One that has started can only be ended." />
            </>
          )}
          {past.length > 0 && (
            <GlassSection title="Past">
              {pastOpen && past.map(({ res }) => <GlassRow key={res.id} {...vacationDates(res)} />)}
              <GlassRow
                title={pastOpen ? 'Hide' : `${past.length} past vacation${past.length === 1 ? '' : 's'}`}
                value={pastOpen ? undefined : 'Show'}
                onTap={() => setPastOpen(!pastOpen)}
              />
            </GlassSection>
          )}
        </>
      )}
    </GlassPage>
  );
}
