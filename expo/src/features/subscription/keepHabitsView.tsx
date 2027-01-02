import { useState } from 'react';
import { Text, View } from 'react-native';
import { usePaper } from '../../theme';
import {
  GlassPage,
  GlassPill,
  GlassRow,
  GlassSection,
  HabitArt,
  habitArt,
  type Navigation,
  PaperButton,
  type Sheets,
  useNavigation,
  useSheets,
} from '../../ui';
import { dayMonth } from './billingPages';
import { BillingMessagePage, BillingTextButton, WispPicture } from './billingWidgets';
import type { SubscriptionController } from './subscriptionController';
import { tierLabel } from './tier';
export async function openKeepHabits(nav: Navigation, controller: SubscriptionController) {
  if (!controller.preview) await controller.loadPreview();
  if (controller.preview) await nav.open('keep-habits', { controller });
}
export async function showKeepHabitsNotice(nav: Navigation, sheets: Sheets, c: SubscriptionController) {
  const max = c.preview?.habitsMax ?? 0,
    have = c.preview?.habits?.length ?? 0;
  const name = tierLabel(c.comingTier ?? 'free'),
    day = c.status?.accessEndsAt ?? c.status?.renewsAt;
  const choose = await sheets.showGlassSheet<boolean>(
    <View style={{ paddingHorizontal: 22, paddingBottom: 8, gap: 8 }}>
      <WispPicture pose="sit" height={172} />
      <Text style={{ textAlign: 'center', fontSize: 22, fontWeight: '700' }}>Choose {max} habits to keep</Text>
      <Text style={{ textAlign: 'center', fontSize: 17 }}>
        {name} starts{day ? ` on ${dayMonth(day)}` : ' soon'}. You have {have} habits.
      </Text>
      <Text style={{ textAlign: 'center' }}>The other {have - max} will pause. Their streaks will end.</Text>
      <Text style={{ textAlign: 'center', fontSize: 15 }}>If you skip this, we keep your {max} oldest.</Text>
      <PaperButton label="Choose habits" onPressed={() => sheets.close(true)} />
      <BillingTextButton label="Later" onPressed={() => sheets.close()} />
    </View>,
  );
  if (choose) await openKeepHabits(nav, c);
}
export function KeepHabitsView({ controller: c }: { controller: SubscriptionController }) {
  const p = usePaper(),
    nav = useNavigation(),
    sheets = useSheets();
  const [habits] = useState(() => c.preview?.habits ?? []);
  const max = c.preview?.habitsMax ?? habits.length;
  const [keep, setKeep] = useState(() => new Set(habits.filter(h => h.keep).map(h => h.habitId)));
  const [saving, setSaving] = useState(false),
    [saved, setSaved] = useState(false);
  const oldest = new Set(habits.slice(0, max).map(h => h.habitId));
  const longest = new Set(
    [...habits]
      .sort((a, b) => b.currentStreak - a.currentStreak)
      .slice(0, max)
      .map(h => h.habitId),
  );
  const same = (ids: Set<string>) => ids.size === keep.size && [...keep].every(id => ids.has(id));
  const day = c.status?.accessEndsAt ?? c.status?.renewsAt;
  const off = habits.length - keep.size,
    lose = habits.filter(h => !keep.has(h.habitId) && h.currentStreak > 0).length;
  function toggle(id: string) {
    const next = new Set(keep);
    if (next.has(id)) next.delete(id);
    else if (next.size < max) next.add(id);
    setKeep(next);
  }
  async function save() {
    if (saving || !keep.size) return;
    setSaving(true);
    const problem = await c.keepHabits([...keep]);
    if (problem) await c.loadPreview();
    setSaving(false);
    if (problem && !same(new Set(c.preview?.habits?.filter(h => h.keep).map(h => h.habitId)))) {
      sheets.showErrorToast({ problem, screen: 'keep_habits', doing: 'save your choices', onRetry: save });
      return;
    }
    setSaved(true);
  }
  if (saved)
    return (
      <BillingMessagePage
        wisp="cheer"
        happy
        title="Choices saved"
        body={`You can change them until ${day ? dayMonth(day) : 'then'}.`}
        actions={<PaperButton label="Done" onPressed={() => nav.pop()} />}
      />
    );
  return (
    <GlassPage
      title={`Keep ${max} habits`}
      modal
      dock={
        <View style={{ gap: 10 }}>
          <Text style={{ textAlign: 'center', color: p.ink, fontSize: 15 }}>
            {off} habit{off === 1 ? '' : 's'} will pause. {lose} streak{lose === 1 ? '' : 's'} will end.
          </Text>
          <PaperButton label="Save choices" busy={saving} onPressed={keep.size ? save : undefined} />
          <BillingTextButton label="Later" onPressed={() => nav.pop()} />
        </View>
      }
    >
      <Text style={{ color: p.muted, padding: 12 }}>
        {tierLabel(c.comingTier ?? 'free')} starts{day ? ` on ${dayMonth(day)}` : ' soon'}. Pick the habits you want to
        keep.
      </Text>
      <View style={{ flexDirection: 'row', gap: 8 }}>
        <GlassPill label="Oldest" on={same(oldest)} onTap={() => setKeep(oldest)} />
        <GlassPill label="Longest streaks" on={same(longest)} onTap={() => setKeep(longest)} />
      </View>
      <View
        style={{ flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', paddingVertical: 12 }}
      >
        <Text style={{ color: p.ink, fontWeight: '700', fontSize: 19 }}>
          {keep.size} of {max} picked
        </Text>
        <Text style={{ color: p.muted }}>
          {keep.size === max ? 'To swap, untick one' : `Pick ${max - keep.size} more`}
        </Text>
      </View>
      <GlassSection>
        {habits.map(h => {
          const on = keep.has(h.habitId),
            s = h.currentStreak,
            asset = habitArt(h.task ?? '');
          return (
            <GlassRow
              key={h.habitId}
              title={h.task ?? ''}
              leading={asset ? <HabitArt asset={asset} size={40} /> : undefined}
              subtitle={
                on ? (s > 0 ? `${s} days` : 'No streak yet') : s > 0 ? `Pauses. ${s}-day streak ends` : 'Pauses'
              }
              value={on ? '☑' : '☐'}
              chevron={false}
              onTap={() => toggle(h.habitId)}
            />
          );
        })}
      </GlassSection>
    </GlassPage>
  );
}
