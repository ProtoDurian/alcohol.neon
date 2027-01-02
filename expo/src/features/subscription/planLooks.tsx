import type { ReactNode } from 'react';
import { Text, View } from 'react-native';
import type { PlanRes } from '../../api/zinc';
import { hand, usePaper } from '../../theme';
import { PaperCard, Pressable, Wisp, type WispClip } from '../../ui';
import { compareRows } from './planPerks';
import { tierLabel } from './tier';
export function planClip(tier?: string | null): WispClip {
  return tier === 'pro' ? 'lookAround' : tier === 'ultimate' ? 'crawl' : 'crawlNap';
}
export function PlanNote({
  tier,
  title,
  line,
  perks = [],
  ps,
}: {
  tier: string;
  title: string;
  line?: string | null;
  perks?: string[];
  ps?: string | null;
}) {
  const p = usePaper();
  return (
    <View style={{ paddingTop: 84 }}>
      <PaperCard padding={20} radius={5}>
        <Text style={{ ...hand, fontSize: 34, color: p.ink }}>{title}</Text>
        {line && <Text style={{ color: p.muted, fontSize: 15 }}>{line}</Text>}
        <View style={{ marginTop: 12 }}>
          {perks.map(perk => (
            <View
              key={perk}
              style={{
                flexDirection: 'row',
                gap: 12,
                paddingVertical: 7,
                borderTopWidth: 1,
                borderStyle: 'dashed',
                borderColor: p.separator,
              }}
            >
              <Text style={{ color: p.accent, fontSize: 22 }}>✓</Text>
              <Text style={{ ...hand, fontSize: 25, color: p.ink, flex: 1 }}>{perk}</Text>
            </View>
          ))}
        </View>
        {ps && <Text style={{ ...hand, fontSize: 22, color: p.link, marginTop: 14 }}>{ps}</Text>}
      </PaperCard>
      <View pointerEvents="none" style={{ position: 'absolute', left: 44, top: 0 }}>
        <Wisp clip={planClip(tier)} width={220} />
      </View>
    </View>
  );
}
type PlanCardsProps = {
  plans: PlanRes[];
  lit?: string | null;
  mine?: string | null;
  lead?: string;
  price?: (p: PlanRes) => string | null;
  onSelect?: (key: string) => void;
};
export function PlanCards({ plans, lit, mine, lead, price, onSelect }: PlanCardsProps) {
  const p = usePaper();
  return (
    <View style={{ flexDirection: 'row', gap: 10, marginBottom: 12 }}>
      {plans.map(plan => {
        const key = plan.key ?? '',
          on = key === lit;
        return (
          <View key={key} style={{ flex: 1 }}>
            <View style={{ height: 84, justifyContent: 'flex-end', padding: 6 }}>
              {!on && lead && <Text style={{ color: p.muted, fontSize: 16 }}>{lead}</Text>}
            </View>
            <Pressable label={tierLabel(key)} onTap={onSelect ? () => onSelect(key) : undefined} style={{ flex: 1 }}>
              <View
                style={{
                  borderWidth: on ? 2.5 : 1,
                  borderRadius: 20,
                  borderColor: on ? p.accent : p.separator,
                  backgroundColor: on ? p.highlight : p.glass,
                  padding: 12,
                  flex: 1,
                }}
              >
                <Text style={{ ...hand, fontSize: 27, color: p.ink }}>{tierLabel(key)}</Text>
                {price && (
                  <>
                    <Text style={{ fontSize: 22, fontWeight: '700', color: p.ink }}>{price(plan) ?? '…'}</Text>
                    <Text style={{ fontSize: 14, color: p.muted }}>a month</Text>
                  </>
                )}
                {key === mine && <Text style={{ color: p.accent, fontWeight: '700' }}>Your plan</Text>}
                {price && key !== mine && (
                  <Text
                    style={{ position: 'absolute', top: 10, right: 10, color: on ? p.accent : p.muted, fontSize: 21 }}
                  >
                    {on ? '◉' : '○'}
                  </Text>
                )}
              </View>
            </Pressable>
            {on && (
              <View
                pointerEvents="none"
                style={{ position: 'absolute', top: 0, left: -40, right: -40, alignItems: 'center' }}
              >
                <Wisp clip={planClip(key)} width={184} />
              </View>
            )}
          </View>
        );
      })}
    </View>
  );
}
export function CompareCard({ plans, lit, why }: { plans: PlanRes[]; lit?: string | null; why?: string | null }) {
  const p = usePaper();
  const rows = [
    { key: 'header', label: '', values: plans.map(item => tierLabel(item.key ?? '')) },
    ...compareRows(plans),
  ];
  return (
    <PaperCard padding={8}>
      {rows.map(row => (
        <View
          key={row.key}
          style={{ flexDirection: 'row', borderTopWidth: row.key === 'header' ? 0 : 1, borderColor: p.separator }}
        >
          <Text
            style={{
              flex: 1.5,
              color: p.ink,
              fontWeight: why === row.key ? '700' : '400',
              paddingVertical: 10,
              fontSize: 14,
            }}
          >
            {row.label}
          </Text>
          {row.values.map((value, i) => (
            <View
              key={plans[i].key ?? i}
              style={{
                flex: 1,
                justifyContent: 'center',
                backgroundColor: plans[i].key === lit ? p.highlight : undefined,
              }}
            >
              <Text
                style={{
                  textAlign: 'center',
                  color: value === true ? p.accent : p.ink,
                  fontWeight: row.key === 'header' || why === row.key ? '700' : '400',
                  fontSize: 14,
                }}
              >
                {value === true ? '✓' : value === false ? '–' : value}
              </Text>
            </View>
          ))}
        </View>
      ))}
    </PaperCard>
  );
}
export function PlanPanel({ children }: { children: ReactNode }) {
  return <PaperCard padding={14}>{children}</PaperCard>;
}
export function PlanFact({ title, subtitle }: { title: string; subtitle?: string }) {
  const p = usePaper();
  return (
    <View style={{ paddingVertical: 10 }}>
      <Text style={{ fontSize: 17, color: p.ink, fontWeight: '500' }}>{title}</Text>
      {subtitle && <Text style={{ color: p.muted }}>{subtitle}</Text>}
    </View>
  );
}
