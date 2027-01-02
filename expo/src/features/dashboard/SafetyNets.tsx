import { useSyncExternalStore } from 'react';
import { Text, View } from 'react-native';
import { NoStakeWords } from '../../config/features';
import { useFeatures } from '../../session/hooks';
import { appColors, textTheme, usePaper } from '../../theme';
import { Glass, GlassTextButton, Pressable, useNavigation, useSheets } from '../../ui';
import { Icon } from '../profile/icons';
import { freezeRules, isStarterWeekly } from '../subscription/freezePolicy';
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
    : freezeRules(b.freezePolicy, summary.plans);
  return (
    <View style={{ padding: 20, paddingTop: 4, gap: 10 }}>
      <Text style={{ color: p.ink, fontWeight: '700', fontSize: 22 }}>Your safety nets</Text>
      <Text style={{ color: p.ink, fontWeight: '600' }}>Freezes · {state}</Text>
      {summary.error && (
        <>
          <Text style={{ color: p.muted }}>{b ? 'Last updated balance. It couldn’t refresh just now.' : state}</Text>
          <GlassTextButton label="Retry" onPressed={() => summary.load()} />
        </>
      )}
      {isStarterWeekly(b?.freezePolicy) && (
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
    { icon: 'snowRound', label: 'Freezes', value: freezes, color: appColors.freeze, open },
    { icon: 'forwardRound', label: 'Skips', value: `${c.skipsLeft}/${c.totalSkip}`, color: p.muted, open },
    {
      icon: 'beachRound',
      label: 'Vacation',
      value: vacation,
      color: appColors.vacation,
      open: () => nav.push('vacations'),
    },
  ] as const;
  return (
    <View style={{ marginHorizontal: 16, marginTop: 24, gap: 8 }}>
      <Text style={[textTheme.labelLarge, { marginHorizontal: 4, fontWeight: '600', color: p.muted }]}>
        Safety nets
      </Text>
      <View style={{ flexDirection: 'row', gap: 8 }}>
        {cells.map(cell => (
          <Pressable key={cell.label} label={`${cell.label}, ${cell.value}`} onTap={cell.open} style={{ flex: 1 }}>
            <Glass strong soft radius={18} padding={12}>
              <Icon name={cell.icon} size={18} color={cell.color} />
              <Text
                numberOfLines={1}
                style={[
                  textTheme.titleMedium,
                  { marginTop: 6, fontWeight: '700', color: p.ink, fontVariant: ['tabular-nums'] },
                ]}
              >
                {cell.value}
              </Text>
              <Text numberOfLines={1} style={[textTheme.labelMedium, { fontWeight: '600', color: p.muted }]}>
                {cell.label}
              </Text>
            </Glass>
          </Pressable>
        ))}
      </View>
    </View>
  );
}
