import { useEffect, useState, useSyncExternalStore } from 'react';
import { Pressable, Text, View } from 'react-native';
import { NoStakeWords } from '../../config/features';
import type { Problem } from '../../core/problem';
import { useFeatures, useSession } from '../../session/hooks';
import { deviceTimezone } from '../../session/timezone';
import { alpha, appColors, textTheme, usePaper } from '../../theme';
import {
  AppLoader,
  ErrorCard,
  Glass,
  GlassFooter,
  GlassHeading,
  GlassPage,
  GlassRow,
  GlassSection,
  PaperButton,
  useNavigation,
  useScreenParams,
  useSheets,
} from '../../ui';
import { bundledTimezones } from '../settings/timezoneList';
import { showUpgradeSheet } from '../subscription/upgradeSheet';
import { dateOnly, plusDays } from '../visit/visitStreak';
import { dateRange, days, daysLabel, longDate, timezoneLabel } from './dates';
import { VacationIcon } from './icons';
import { VacationController } from './vacationController';

const monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
/** What the chosen dates mean, like Today's Next up card. */
function Summary({ start, end, stakes }: { start?: Date; end?: Date; stakes: boolean }) {
  const p = usePaper();
  const pause = stakes ? 'Nothing is missed or charged.' : NoStakeWords.vacationPause;
  const [tag, title, body] =
    start && end
      ? [
          daysLabel(days(start, end)),
          dateRange(start, end),
          `Every habit pauses. ${pause} Habits resume ${longDate(plusDays(end, 1))}.`,
        ]
      : start
        ? [`Starts ${longDate(start)}`, 'Choose the last day', 'Every habit pauses from the first day to the last.']
        : [
            'New vacation',
            'Choose your dates',
            stakes
              ? 'Every habit pauses. Nothing is missed or charged while you’re away.'
              : `Every habit pauses. ${pause}`,
          ];
  return (
    <Glass>
      <View style={{ paddingHorizontal: 18, paddingTop: 16, paddingBottom: 18 }}>
        <Text style={[textTheme.labelLarge, { color: appColors.vacation, fontWeight: '600' }]}>{tag}</Text>
        <View style={{ height: 4 }} />
        <Text style={[textTheme.headlineSmall, { color: p.ink, fontWeight: '700' }]}>{title}</Text>
        <View style={{ height: 8 }} />
        <View style={{ flexDirection: 'row', alignItems: 'flex-start' }}>
          <VacationIcon name="pause" color={p.muted} size={16} />
          <View style={{ width: 8 }} />
          <Text style={[textTheme.bodyMedium, { flex: 1, color: p.muted }]}>{body}</Text>
        </View>
      </View>
    </Glass>
  );
}
/** A month grid for picking a date range from today on, Monday first. */
function Calendar({
  start,
  end,
  maxDays,
  tap,
}: {
  start?: Date;
  end?: Date;
  maxDays: number | null;
  tap: (d: Date) => void;
}) {
  const p = usePaper();
  const [today] = useState(() => dateOnly(new Date()));
  const [month, setMonth] = useState(() => new Date(today.getFullYear(), today.getMonth(), 1));
  const y = month.getFullYear(),
    m = month.getMonth();
  const leading = (month.getDay() + 6) % 7;
  const count = new Date(y, m + 1, 0).getDate();
  const shift = (n: number) => setMonth(new Date(y, m + n, 1));
  const canGoBack = y > today.getFullYear() || (y === today.getFullYear() && m > today.getMonth());
  const cell = { width: '14.2857%', aspectRatio: 1.1 } as const;
  return (
    <Glass>
      <View style={{ paddingTop: 12, paddingBottom: 8, paddingHorizontal: 12 }}>
        <View style={{ flexDirection: 'row', alignItems: 'center' }}>
          <View style={{ width: 8 }} />
          <Text style={[textTheme.titleMedium, { flex: 1, color: p.ink, fontWeight: '600' }]}>
            {monthNames[m]} {y}
          </Text>
          {[-1, 1].map(n => {
            const off = n < 0 && !canGoBack;
            return (
              <Pressable
                key={n}
                disabled={off}
                accessibilityRole="button"
                accessibilityLabel={n < 0 ? 'Previous month' : 'Next month'}
                onPress={() => shift(n)}
                style={{ width: 48, height: 48, alignItems: 'center', justifyContent: 'center' }}
              >
                <VacationIcon
                  name={n < 0 ? 'chevronLeft' : 'chevronRight'}
                  color={off ? alpha(p.ink, 0.38) : p.accent}
                />
              </Pressable>
            );
          })}
        </View>
        <View style={{ height: 4 }} />
        <View style={{ flexDirection: 'row', flexWrap: 'wrap' }}>
          {['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].map(label => (
            <View key={label} style={[cell, { alignItems: 'center', justifyContent: 'center' }]}>
              <Text style={[textTheme.labelMedium, { color: p.muted }]}>{label[0]}</Text>
            </View>
          ))}
          {Array.from({ length: count + leading }, (_, i) => {
            const d = new Date(y, m, i - leading + 1);
            if (i < leading) return <View key={d.getTime()} style={cell} />;
            // While choosing the last day, days past the plan's length are off.
            const tooFar = !!(start && !end && maxDays && days(start, d) > maxDays);
            const past = d < today || tooFar;
            const isStart = d.getTime() === start?.getTime(),
              isEnd = d.getTime() === end?.getTime();
            const edge = isStart || isEnd;
            const inside = !!(start && end && start <= d && d <= end);
            const band = inside && !(isStart && isEnd);
            const round = (atStart: boolean) => (band && atStart ? 20 : 0);
            return (
              <Pressable
                key={d.getTime()}
                disabled={past}
                onPress={() => tap(d)}
                accessibilityRole="button"
                accessibilityLabel={`${d.getDate()} ${monthNames[m]}`}
                accessibilityState={{ selected: edge, disabled: past }}
                style={[
                  cell,
                  {
                    paddingVertical: 3,
                    alignItems: 'center',
                    justifyContent: 'center',
                    backgroundColor: band ? alpha(p.accent, 0.18) : undefined,
                    borderTopLeftRadius: round(isStart || d.getDay() === 1),
                    borderBottomLeftRadius: round(isStart || d.getDay() === 1),
                    borderTopRightRadius: round(isEnd || d.getDay() === 0),
                    borderBottomRightRadius: round(isEnd || d.getDay() === 0),
                  },
                ]}
              >
                <View
                  style={{
                    width: 36,
                    height: 36,
                    borderRadius: 18,
                    alignItems: 'center',
                    justifyContent: 'center',
                    backgroundColor: edge ? p.accent : undefined,
                    borderWidth: d.getTime() === today.getTime() && !edge ? 1.2 : 0,
                    borderColor: p.accent,
                  }}
                >
                  <Text
                    style={[
                      textTheme.bodyLarge,
                      { color: edge ? p.onAccent : past ? alpha(p.muted, 0.45) : p.ink },
                      edge && { fontWeight: '700' },
                    ]}
                  >
                    {d.getDate()}
                  </Text>
                </View>
              </Pressable>
            );
          })}
        </View>
      </View>
    </Glass>
  );
}
export function VacationCreate() {
  const session = useSession(),
    p = usePaper(),
    nav = useNavigation(),
    sheets = useSheets();
  const { stakes } = useFeatures();
  const params = useScreenParams<{ controller?: VacationController }>();
  const [controller] = useState(() => params.controller ?? new VacationController(session));
  const c: VacationController = controller;
  // The plan's limits arrive with the controller: redraw when it changes.
  useSyncExternalStore(c.subscribe, c.snapshot);
  const [start, setStart] = useState<Date>(),
    [end, setEnd] = useState<Date>();
  const [timezone, setTimezone] = useState<string>(),
    [timezones, setTimezones] = useState<string[]>([]);
  const [busy, setBusy] = useState(false),
    [error, setError] = useState<Problem>(),
    [datesError, setDatesError] = useState<string>();
  useEffect(() => {
    if (!params.controller) void c.load();
    void deviceTimezone().then(zone => {
      const local = zone ?? 'UTC';
      setTimezone(local);
      setTimezones([...new Set([local, 'UTC', ...bundledTimezones()])].sort());
    });
  }, [c, params.controller]);
  // Tap the first day, then the last. A tap before the first day moves it;
  // a tap once both are set starts again.
  function tap(d: Date) {
    if (!start || end || d < start) {
      setStart(d);
      setEnd(undefined);
    } else setEnd(d);
    setError(undefined);
    setDatesError(undefined);
  }
  async function submit() {
    if (!start || !end || !timezone || busy) return;
    if (start > end) {
      setDatesError('The last day must be on or after the first.');
      return;
    }
    setBusy(true);
    setError(undefined);
    setDatesError(undefined);
    const res = await c.create(start, end, timezone);
    setBusy(false);
    if (res.ok) nav.pop(true);
    else if (res.problem.code === 'tier_insufficient' && res.problem.data?.limitKey !== 'ent.vacation.days.max')
      void showUpgradeSheet(
        nav,
        {
          limit: 'vacations',
          title: 'No vacations left this year',
          message: 'You have used all the vacations your plan gives this year.',
        },
        sheets,
      );
    else if (Object.keys(res.problem.errors ?? {}).length)
      setDatesError('These dates won’t work. They may overlap another vacation.');
    else setError(res.problem);
  }
  // As in Flutter: no page and no button until the phone has told its timezone.
  if (!timezone)
    return (
      <GlassPage title="Schedule vacation">
        <View style={{ height: 320 }}>
          <AppLoader />
        </View>
      </GlassPage>
    );
  return (
    <GlassPage
      title="Schedule vacation"
      dock={
        <PaperButton label="Schedule vacation" busy={busy} onPressed={start && end && !busy ? submit : undefined} />
      }
    >
      {error && (
        <ErrorCard
          problem={error}
          screen="vacation_create"
          doing="schedule the vacation"
          thing="vacation"
          onRetry={submit}
          onDismiss={() => setError(undefined)}
        />
      )}
      <View style={{ height: 8 }} />
      <Summary start={start} end={end} stakes={stakes} />
      <GlassHeading text="Dates" />
      <Calendar start={start} end={end} maxDays={c.maxDays} tap={tap} />
      <GlassFooter
        text={`${start && !end ? 'Now tap the last day.' : 'Tap the first day, then the last.'}${c.maxDays ? ` Your plan allows up to ${c.maxDays} days per vacation, so later days are greyed out.` : ''}`}
      />
      {datesError && (
        <Text
          accessibilityLiveRegion="polite"
          style={[
            textTheme.bodySmall,
            { color: p.error, fontSize: 14, lineHeight: 18.7, marginTop: 6, marginHorizontal: 20 },
          ]}
        >
          {datesError}
        </Text>
      )}
      <GlassSection title="Timezone">
        <GlassRow
          leading={<VacationIcon name="globe" color={p.muted} size={22} />}
          title={timezoneLabel(timezone)}
          subtitle="Dates start and end at midnight here"
          onTap={async () => {
            const picked = await nav.open<string>('timezone', { timezones, selected: timezone });
            if (picked) setTimezone(picked);
          }}
        />
      </GlassSection>
    </GlassPage>
  );
}
