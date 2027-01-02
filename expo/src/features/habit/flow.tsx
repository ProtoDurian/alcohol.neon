import { Text, useWindowDimensions, View } from 'react-native';
import Svg, { Defs, LinearGradient, Rect, Stop } from 'react-native-svg';
import { alpha, usePaper } from '../../theme';
import { PaperButton, PaperCard, Pressable, type Tap } from '../../ui';
import { Icon, type IconName } from '../profile/icons';

/** The tilted stamp above a page title. */
export function Stamp({ icon }: { icon: IconName }) {
  const p = usePaper();
  const { height } = useWindowDimensions();
  return (
    <View
      accessible={false}
      style={{
        alignSelf: 'center',
        alignItems: 'center',
        justifyContent: 'center',
        width: 88,
        height: 88,
        marginVertical: height < 740 ? 7 : 28,
        transform: [{ rotate: '-6deg' }],
      }}
    >
      <Svg width={88} height={88} style={{ position: 'absolute' }}>
        <Defs>
          <LinearGradient id="stamp" x1="25%" y1="0%" x2="75%" y2="100%">
            <Stop offset="0" stopColor="#34d399" stopOpacity={0.27} />
            <Stop offset="1" stopColor={alpha(p.flow.glass, 1)} stopOpacity={p.dark ? 0.5 : 0.55} />
          </LinearGradient>
        </Defs>
        <Rect x={0.5} y={0.5} width={87} height={87} rx={27.5} fill="url(#stamp)" stroke={p.flow.line} />
      </Svg>
      <View>
        <Icon name={icon} size={46} color={p.accent} />
      </View>
    </View>
  );
}

export function GuidedTitle({ text, center }: { text: string; center?: boolean }) {
  const p = usePaper();
  return (
    <Text
      accessibilityRole="header"
      style={{
        fontSize: 24,
        lineHeight: 28.8,
        letterSpacing: -0.4,
        fontWeight: '600',
        paddingTop: 22,
        paddingBottom: 12,
        color: p.ink,
        textAlign: center ? 'center' : 'left',
      }}
    >
      {text}
    </Text>
  );
}

/** Plain muted text: nothing to tap. */
export function GuidedText({ text, center }: { text: string; center?: boolean }) {
  const p = usePaper();
  return (
    <Text
      style={{
        fontSize: 15,
        lineHeight: 21.3,
        letterSpacing: -0.2,
        paddingTop: 8,
        paddingBottom: 12,
        color: p.flowMuted,
        textAlign: center ? 'center' : 'left',
      }}
    >
      {text}
    </Text>
  );
}

/** A small line under a row. */
export function Footnote({ text, top = 14 }: { text: string; top?: number }) {
  const p = usePaper();
  return (
    <Text
      style={{
        fontSize: 13,
        lineHeight: 18,
        letterSpacing: -0.2,
        paddingTop: top,
        paddingHorizontal: 2,
        color: p.flowMuted,
      }}
    >
      {text}
    </Text>
  );
}

/** A plain text button in the link colour with a 48 tap area: Weekdays, Daily. */
export function PanelTextButton({ label, onTap }: { label: string; onTap: Tap }) {
  const p = usePaper();
  return (
    <Pressable label={label} onTap={onTap}>
      <View
        style={{ minHeight: 48, minWidth: 48, paddingHorizontal: 4, alignItems: 'center', justifyContent: 'center' }}
      >
        <Text style={{ fontSize: 15, lineHeight: 21.5, letterSpacing: -0.2, fontWeight: '700', color: p.link }}>
          {label}
        </Text>
      </View>
    </Pressable>
  );
}

/** A wide paper button for an action in the page: Check in, Try linking again. */
export function HeroButton({ label, icon, onTap }: { label: string; icon?: React.ReactNode; onTap: Tap }) {
  return (
    <View style={{ paddingVertical: 10 }}>
      <PaperButton label={label} icon={icon} kind="secondary" onPressed={onTap} />
    </View>
  );
}

/** An underlined text link in the page's own ink. */
export function LinkButton({ label, onTap }: { label: string; onTap: Tap }) {
  const p = usePaper();
  return (
    <Pressable label={label} onTap={onTap} style={{ alignSelf: 'stretch' }}>
      <View style={{ minHeight: 44, paddingHorizontal: 4, justifyContent: 'center' }}>
        <Text
          style={{
            fontSize: 16,
            letterSpacing: -0.2,
            fontWeight: '600',
            color: p.ink,
            textDecorationLine: 'underline',
          }}
        >
          {label}
        </Text>
      </View>
    </Pressable>
  );
}

/** A raised card that sums up one choice and opens its editor: the title, the state below it, a chevron. */
export function SummaryRow({
  title,
  value,
  leading,
  onTap,
}: {
  title: string;
  value: string;
  /** The Schedule rows: an icon, and the title in the accent. */
  leading?: IconName;
  onTap: Tap;
}) {
  const p = usePaper();
  const ink = leading ? p.accent : p.ink;
  return (
    <Pressable label={`${title}, ${value}`} onTap={onTap} style={{ paddingVertical: 5 }}>
      <PaperCard radius={19} style={{ paddingTop: 11, paddingBottom: 12, paddingLeft: 14, paddingRight: 12 }}>
        <View style={{ flexDirection: 'row', alignItems: 'center', minHeight: 40 }}>
          {leading && (
            <View style={{ marginRight: 12 }}>
              <Icon name={leading} size={22} color={ink} />
            </View>
          )}
          <View style={{ flex: 1, gap: 4, marginRight: 8 }}>
            <Text style={{ fontSize: 16, lineHeight: 23, letterSpacing: -0.2, fontWeight: '700', color: ink }}>
              {title}
            </Text>
            <Text numberOfLines={2} style={{ fontSize: 14, lineHeight: 20, letterSpacing: -0.2, color: p.flowMuted }}>
              {value}
            </Text>
          </View>
          <Icon name="chevronRound" size={24} color={ink} />
        </View>
      </PaperCard>
    </Pressable>
  );
}
