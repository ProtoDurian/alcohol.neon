import { useEffect, useState, useSyncExternalStore } from 'react';
import { ActivityIndicator, PanResponder, Pressable, Text, View } from 'react-native';
import { NoStakeWords } from '../../config/features';
import { useFeatures, useSession } from '../../session/hooks';
import { usePaper } from '../../theme';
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
  PaperButton,
  useNavigation,
  useSheets,
} from '../../ui';
import { tierLabel } from '../subscription/tier';
import { showUpgradeSheet } from '../subscription/upgradeSheet';
import { dateOnly, plusDays } from '../visit/visitStreak';
import { days, longDate, vacationDates } from './dates';
import { VacationController } from './vacationController';

function Upcoming({ c, id, title, subtitle }: { c: VacationController; id: string; title: string; subtitle: string }) {
  const sheets = useSheets();
  const busy = c.busy.has(id);
  async function remove() {
    if (
      !busy &&
      (await sheets.showGlassConfirm({
        title: 'Delete this vacation?',
        message: `${title} is removed.`,
        confirmLabel: 'Delete',
        destructive: true,
      }))
    )
      await c.change(id, false);
  }
  const pan = PanResponder.create({
    onMoveShouldSetPanResponder: (_, g) => !busy && g.dx < -10 && Math.abs(g.dx) > Math.abs(g.dy),
    onPanResponderRelease: (_, g) => {
      if (g.dx < -60 || g.vx < -0.6) void remove();
    },
  });
  return (
    <Pressable
      {...pan.panHandlers}
      onLongPress={remove}
      accessibilityActions={[{ name: 'delete', label: 'Delete' }]}
      onAccessibilityAction={remove}
    >
      <GlassRow title={title} subtitle={subtitle} trailing={busy ? <ActivityIndicator /> : null} />
    </Pressable>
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
            <Glass padding={20} style={{ marginTop: 8, gap: 12 }}>
              <Text style={{ fontSize: 22, color: p.ink, fontWeight: '700' }}>No vacations planned</Text>
              <Text style={{ color: p.muted }}>
                {stakes
                  ? 'Pause every habit for a date range. Nothing is missed or charged while you’re away.'
                  : NoStakeWords.vacationEmpty}
              </Text>
              <PaperButton
                label="Schedule a vacation"
                kind={c.atLimit ? 'secondary' : 'primary'}
                onPressed={schedule}
              />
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
