import { useSyncExternalStore } from 'react';
import { Pressable, Text, View } from 'react-native';
import { NoStakeWords } from '../../config/features';
import { useFeatures } from '../../session/hooks';
import { appColors, usePaper } from '../../theme';
import { GlassTextButton, PaperCard, useNavigation, useSheets } from '../../ui';
import type { DashboardController } from './dashboardController';
import type { Summary } from './summary';

function Details({ summary }: { summary: Summary }) {
  useSyncExternalStore(summary.subscribe, summary.snapshot);
  const p = usePaper(),
    { stakes } = useFeatures();
  const b = summary.balance;
  const state = !b
    ? summary.loading
      ? 'Loading freeze balance…'
      : 'Balance unavailable'
    : b.cap <= 0
      ? 'No freezes on your plan'
      : `${b.balance} of ${b.cap} available`;
  const rules = !b?.freezePolicy
    ? stakes
      ? 'Automatic. If you miss a scheduled day, a freeze is spent for you. Your streak survives and you’re not charged. You earn them over time, and the cap grows as your streak grows.'
      : NoStakeWords.freezes
    : b.freezePolicy === 'starter-weekly-v1'
      ? 'One freeze automatically covers all missed habits on the same day. Starter freezes are once per account, not every renewal. Earn 1 for a perfect Sunday–Saturday week, up to your cap. Complete every due habit; vacation days are excused, but skips, frozen days and misses do not qualify. A week with nothing completed earns nothing. Earning starts with your first full week. Downgrading cuts any freezes above your new cap.'
      : 'Automatic protection for missed days. Availability depends on your plan.';
  return (
    <View style={{ padding: 20, gap: 10 }}>
      <Text style={{ color: p.ink, fontWeight: '700', fontSize: 22 }}>Your safety nets</Text>
      <Text style={{ color: p.ink, fontWeight: '600' }}>Freezes · {state}</Text>
      {summary.error && (
        <>
          <Text style={{ color: p.muted }}>{b ? 'Last updated balance. It couldn’t refresh just now.' : state}</Text>
          <GlassTextButton label="Retry" onPressed={() => summary.load()} />
        </>
      )}
      {b?.freezePolicy === 'starter-weekly-v1' && (
        <Text style={{ color: p.ink, fontWeight: '600' }}>Start once, then earn</Text>
      )}
      <Text style={{ color: p.muted }}>{rules}</Text>
      <Text style={{ color: p.ink, fontWeight: '600' }}>Skips</Text>
      <Text style={{ color: p.muted }}>
        {stakes
          ? 'You choose these. Swipe a habit right, or tap its name, when you know you won’t do it today. It won’t break your streak or charge you. Limited to a monthly allowance.'
          : NoStakeWords.skips}
      </Text>
      <Text style={{ color: p.ink, fontWeight: '600' }}>Vacation</Text>
      <Text style={{ color: p.muted }}>
        {stakes
          ? 'Pause all habits for a date range, for longer breaks. No misses and no charges while a vacation is active. Tap Vacation to plan one.'
          : NoStakeWords.vacationInfo}
      </Text>
    </View>
  );
}
export function SafetyNets({ c, summary }: { c: DashboardController; summary: Summary }) {
  const p = usePaper(),
    sheets = useSheets(),
    nav = useNavigation();
  const b = summary.balance,
    missing = summary.loading ? '…' : '·';
  const open = () => sheets.showGlassSheet(<Details summary={summary} />);
  const vacation = summary.vacationOn == null ? missing : summary.vacationOn ? 'On' : 'Off';
  const freezes = !b ? missing : b.cap <= 0 ? 'None' : `${b.balance}/${b.cap}`;
  const cells = [
    { label: 'Freezes', value: freezes, color: appColors.freeze, open },
    { label: 'Skips', value: `${c.skipsLeft}/${c.totalSkip}`, color: p.link, open },
    { label: 'Vacation', value: vacation, color: appColors.vacation, open: () => nav.push('vacations') },
  ];
  return (
    <View style={{ marginHorizontal: 16, marginTop: 24, gap: 10 }}>
      <Text style={{ fontSize: 18, fontWeight: '600', color: p.ink }}>Safety nets</Text>
      <View style={{ flexDirection: 'row', gap: 10 }}>
        {cells.map(cell => (
          <Pressable key={cell.label} onPress={cell.open} accessibilityRole="button" style={{ flex: 1 }}>
            <PaperCard padding={12}>
              <Text style={{ textAlign: 'center', fontSize: 19, fontWeight: '600', color: cell.color }}>
                {cell.value}
              </Text>
              <Text style={{ textAlign: 'center', fontSize: 13, color: p.muted }}>{cell.label}</Text>
            </PaperCard>
          </Pressable>
        ))}
      </View>
    </View>
  );
}
