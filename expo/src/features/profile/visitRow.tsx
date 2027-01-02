import { Image, Pressable, Text } from 'react-native';
import { hand, usePaper } from '../../theme';
import { PaperCard } from '../../ui';
import { visitNumber, visitNumberSize } from '../visit/visitStreak';

const mix = (a: string, b: string, t: number) =>
  `#${[1, 3, 5]
    .map(i => {
      const from = Number.parseInt(a.slice(i, i + 2), 16);
      const to = Number.parseInt(b.slice(i, i + 2), 16);
      return Math.round(from + (to - from) * t)
        .toString(16)
        .padStart(2, '0');
    })
    .join('')}`;

/** The visit streak on Me: the number only; it opens the visit sheet. */
export function VisitRow({ days, onTap }: { days: number | null; onTap: () => void }) {
  const p = usePaper();
  const text = days === null ? '…' : days === 1 ? '1 day' : `${visitNumber(days)} days`;
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={`Visit streak, ${days === null ? 'loading' : text}`}
      onPress={onTap}
      style={({ pressed }) => ({ marginTop: 12, transform: [{ scale: pressed ? 0.98 : 1 }] })}
    >
      <PaperCard
        gradient={[p.glass, mix(p.glass, p.pop, 0.6)]}
        style={{ minHeight: 64, flexDirection: 'row', alignItems: 'center', paddingHorizontal: 16, gap: 12 }}
      >
        <Image source={require('../../../assets/visit_butterfly.webp')} style={{ width: 34, height: 29 }} />
        <Text numberOfLines={1} style={{ flex: 1, fontSize: 16, color: p.ink }}>
          Visit streak
        </Text>
        <Text
          numberOfLines={1}
          adjustsFontSizeToFit
          style={{ ...hand, maxWidth: '45%', fontSize: visitNumberSize(days ?? 0, 'row'), color: p.ink }}
        >
          {text}
        </Text>
        <Text style={{ fontSize: 22, lineHeight: 24, color: p.muted }}>›</Text>
      </PaperCard>
    </Pressable>
  );
}
