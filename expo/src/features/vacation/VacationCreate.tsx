import { useEffect, useState } from 'react';
import { Pressable, Text, View } from 'react-native';
import { NoStakeWords } from '../../config/features';
import type { Problem } from '../../core/problem';
import { useFeatures, useSession } from '../../session/hooks';
import { deviceTimezone } from '../../session/timezone';
import { usePaper } from '../../theme';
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
  return (
    <Glass padding={12}>
      <View style={{ flexDirection: 'row', alignItems: 'center' }}>
        <Text style={{ color: p.ink, fontSize: 18, fontWeight: '600', flex: 1 }}>
          {monthNames[m]} {y}
        </Text>
        {[-1, 1].map(n => (
          <Pressable
            key={n}
            disabled={n < 0 && month <= today}
            accessibilityLabel={n < 0 ? 'Previous month' : 'Next month'}
            onPress={() => shift(n)}
            style={{ width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }}
          >
            <Text style={{ color: n < 0 && month <= today ? p.muted : p.accent, fontSize: 26 }}>
              {n < 0 ? '‹' : '›'}
            </Text>
          </Pressable>
        ))}
      </View>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap' }}>
        {['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].map(label => (
          <Text key={label} style={{ width: '14.285%', textAlign: 'center', color: p.muted }}>
            {label[0]}
          </Text>
        ))}
        {Array.from({ length: count + leading }, (_, i) => {
          const d = new Date(y, m, i - leading + 1);
          if (i < leading) return <View key={d.getTime()} style={{ width: '14.285%' }} />;
          const disabled = d < today || !!(start && !end && maxDays && days(start, d) > maxDays);
          const edge = d.getTime() === start?.getTime() || d.getTime() === end?.getTime();
          const inside = start && end && start <= d && d <= end;
          return (
            <Pressable
              key={d.getTime()}
              disabled={disabled}
              onPress={() => tap(d)}
              accessibilityLabel={`${d.getDate()} ${monthNames[m]}`}
              accessibilityState={{ selected: !!(edge || inside), disabled }}
              style={{
                width: '14.285%',
                height: 44,
                alignItems: 'center',
                justifyContent: 'center',
                backgroundColor: edge ? p.accent : inside ? p.pop : undefined,
                borderRadius: edge ? 20 : 0,
                opacity: disabled ? 0.35 : 1,
              }}
            >
              <Text
                style={{
                  color: edge ? p.onAccent : p.ink,
                  fontWeight: d.getTime() === today.getTime() ? 'bold' : '400',
                }}
              >
                {d.getDate()}
              </Text>
            </Pressable>
          );
        })}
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
  const pause = stakes ? 'Nothing is missed or charged.' : NoStakeWords.vacationPause;
  return (
    <GlassPage
      title="Schedule vacation"
      dock={<PaperButton label="Schedule vacation" busy={busy} onPressed={start && end ? submit : undefined} />}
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
      <Glass padding={18} style={{ gap: 6 }}>
        <Text style={{ color: p.accent }}>
          {start && end ? daysLabel(days(start, end)) : start ? `Starts ${longDate(start)}` : 'New vacation'}
        </Text>
        <Text style={{ color: p.ink, fontSize: 20, fontWeight: '700' }}>
          {start && end ? dateRange(start, end) : start ? 'Choose the last day' : 'Choose your dates'}
        </Text>
        <Text style={{ color: p.muted }}>
          {start && end
            ? `Every habit pauses. ${pause} Habits resume ${longDate(plusDays(end, 1))}.`
            : start
              ? 'Every habit pauses from the first day to the last.'
              : stakes
                ? 'Every habit pauses. Nothing is missed or charged while you’re away.'
                : `Every habit pauses. ${pause}`}
        </Text>
      </Glass>
      <GlassHeading text="Dates" />
      <Calendar start={start} end={end} maxDays={c.maxDays} tap={tap} />
      {datesError && <Text style={{ color: p.error }}>{datesError}</Text>}
      <GlassFooter
        text={`${start && !end ? 'Now tap the last day.' : 'Tap the first day, then the last.'}${c.maxDays ? ` Your plan allows up to ${c.maxDays} days per vacation, so later days are greyed out.` : ''}`}
      />
      <GlassSection title="Timezone">
        <GlassRow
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
