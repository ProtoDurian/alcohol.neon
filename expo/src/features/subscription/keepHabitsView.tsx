import { useState } from 'react';
import { Pressable, Text, View } from 'react-native';
import { textTheme, usePaper } from '../../theme';
import { Glass, GlassPage, type Navigation, PaperButton, type Sheets, useNavigation, useSheets } from '../../ui';
import { Picture } from '../habit/HabitPicturePicker';
import { shownPicture } from '../habit/habitPicture';
import { Icon } from '../profile/icons';
import { dayMonth } from './billingPages';
import { BillingMessagePage, BillingSheet, BillingTextButton } from './billingWidgets';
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
    <BillingSheet
      pose="sit"
      title={`Choose ${max} habits to keep`}
      body={`${name} starts${day ? ` on ${dayMonth(day)}` : ' soon'}. You have ${have} habits.`}
      more={[
        { text: `The other ${have - max} will pause. Their streaks will end.` },
        { text: `If you skip this, we keep your ${max} oldest.`, size: 15 },
      ]}
    >
      <PaperButton label="Choose habits" onPressed={() => sheets.close(true)} />
      <BillingTextButton label="Later" onPressed={() => sheets.close()} />
    </BillingSheet>,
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
        <View>
          <Text style={{ textAlign: 'center', color: p.ink, fontSize: 15, lineHeight: 21, marginBottom: 10 }}>
            {off} habit{off === 1 ? '' : 's'} will pause. {lose} streak{lose === 1 ? '' : 's'} will end.
          </Text>
          <PaperButton label="Save choices" busy={saving} onPressed={keep.size ? save : undefined} />
          <BillingTextButton label="Later" onPressed={() => nav.pop()} />
        </View>
      }
    >
      <Text style={[textTheme.bodyMedium, { color: p.muted, paddingHorizontal: 4, paddingVertical: 12 }]}>
        {tierLabel(c.comingTier ?? 'free')} starts{day ? ` on ${dayMonth(day)}` : ' soon'}. Pick the habits you want to
        keep.
      </Text>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8, paddingBottom: 12 }}>
        <Pill label="Oldest" on={same(oldest)} onTap={() => setKeep(oldest)} />
        <Pill label="Longest streaks" on={same(longest)} onTap={() => setKeep(longest)} />
      </View>
      <View style={{ flexDirection: 'row', alignItems: 'baseline', paddingHorizontal: 4, paddingBottom: 10 }}>
        <Text style={{ flex: 1, color: p.ink, fontWeight: '700', fontSize: 19, lineHeight: 27.1 }}>
          {keep.size} of {max} picked
        </Text>
        <Text style={[textTheme.bodyMedium, { color: p.muted }]}>
          {keep.size === max ? 'To swap, untick one' : `Pick ${max - keep.size} more`}
        </Text>
      </View>
      <Glass>
        <View style={{ borderRadius: 22, overflow: 'hidden' }}>
          {habits.map((h, i) => (
            <View key={h.habitId}>
              {i > 0 && <View style={{ height: 0.5, backgroundColor: p.separator }} />}
              <HabitChoice
                name={h.task ?? ''}
                streak={h.currentStreak}
                on={keep.has(h.habitId)}
                onTap={() => toggle(h.habitId)}
              />
            </View>
          ))}
        </View>
      </Glass>
    </GlassPage>
  );
}
function Pill({ label, on, onTap }: { label: string; on: boolean; onTap: () => void }) {
  const p = usePaper();
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ selected: on }}
      onPress={onTap}
      style={{
        paddingHorizontal: 14,
        paddingVertical: 9,
        borderRadius: 99,
        borderWidth: 1,
        borderColor: p.separator,
        backgroundColor: on ? p.accent : p.fill,
      }}
    >
      <Text
        style={{
          fontSize: 15,
          lineHeight: 21.4,
          letterSpacing: -0.1,
          fontWeight: '600',
          color: on ? p.onAccent : p.ink,
        }}
      >
        {label}
      </Text>
    </Pressable>
  );
}
function HabitChoice({ name, streak: s, on, onTap }: { name: string; streak: number; on: boolean; onTap: () => void }) {
  const p = usePaper();
  const flame = on && s > 0;
  const color = flame ? p.flame : p.muted;
  const line = on ? (s > 0 ? `${s} days` : 'No streak yet') : s > 0 ? `Pauses. ${s}-day streak ends` : 'Pauses';
  return (
    <Pressable
      accessibilityRole="checkbox"
      accessibilityState={{ checked: on }}
      accessibilityLabel={`${name}, ${line}`}
      onPress={onTap}
      style={{
        minHeight: 58,
        flexDirection: 'row',
        alignItems: 'center',
        gap: 12,
        paddingHorizontal: 14,
        paddingVertical: 7,
        backgroundColor: on ? undefined : p.track,
      }}
    >
      <Picture keyName={shownPicture(null, name)} size={40} />
      <View style={{ flex: 1 }}>
        <Text style={[textTheme.bodyMedium, { color: p.ink }]}>{name}</Text>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 3 }}>
          {(flame || !on) && <Icon name={flame ? 'fireRound' : 'pauseCircle'} size={15} color={color} />}
          <Text style={[textTheme.bodyMedium, { flexShrink: 1, color }]}>{line}</Text>
        </View>
      </View>
      <Icon name={on ? 'boxTicked' : 'boxEmpty'} size={27} color={on ? p.accent : p.muted} />
    </Pressable>
  );
}
