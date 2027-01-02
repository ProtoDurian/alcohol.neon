import { Children, createContext, useContext } from 'react';
import { ScrollView, Text, TextInput, useWindowDimensions, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import Svg, { Circle, Path } from 'react-native-svg';
import { alpha, textTheme, usePaper } from '../theme';
import { AmbientBackdrop, Glass, isCupertino, PaperCard, Pressable } from './surfaces';
import type {
  BadgeDotProps,
  GlassBannerProps,
  GlassCardProps,
  GlassFooterProps,
  GlassHeadingProps,
  GlassMessageProps,
  GlassMessageScreenProps,
  GlassRowProps,
  GlassSearchFieldProps,
  GlassSectionProps,
  IconTileProps,
  PaperRowsProps,
} from './types';

const raised = createContext(false);
export function PaperRows({ children }: PaperRowsProps) {
  return <raised.Provider value>{children}</raised.Provider>;
}
export function GlassSection({ title, children, footer, dividerIndent = 54, raised, card }: GlassSectionProps) {
  const p = usePaper();
  const rows = Children.map(children, (row, i) => (
    <View>
      {i > 0 && (
        <View
          style={{
            marginLeft: raised ? 58 : dividerIndent,
            marginRight: raised ? 16 : 0,
            height: raised ? 1 : 0.5,
            backgroundColor: p.separator,
          }}
        />
      )}
      {row}
    </View>
  ));
  const surface = raised ? (
    <PaperCard>
      <PaperRows>{rows}</PaperRows>
    </PaperCard>
  ) : (
    <Glass>{rows}</Glass>
  );
  return (
    <View>
      {title ? <GlassHeading text={title} link={raised} /> : <View style={{ height: 24 }} />}
      {card ? card(surface) : surface}
      {footer && <GlassFooter text={footer} large={raised} />}
    </View>
  );
}
export function GlassHeading({ text, link }: GlassHeadingProps) {
  const p = usePaper();
  return (
    <Text
      style={[
        textTheme.labelLarge,
        {
          fontWeight: '600',
          paddingHorizontal: 20,
          paddingBottom: 8,
          paddingTop: link ? 22 : 24,
          fontSize: link ? 15 : 14,
          color: link ? p.link : p.muted,
        },
      ]}
    >
      {text}
    </Text>
  );
}
export function GlassFooter({ text, large }: GlassFooterProps) {
  const p = usePaper();
  return (
    <Text
      style={[
        textTheme.bodySmall,
        { color: p.muted, paddingHorizontal: 20, paddingTop: 8 },
        large && { fontSize: 14, lineHeight: 20 },
      ]}
    >
      {text}
    </Text>
  );
}
export function GlassRow({
  title,
  leading,
  subtitle,
  value,
  trailing,
  onTap,
  destructive,
  accent,
  valueOwed,
  centered,
  chevron,
  badgeLabel,
}: GlassRowProps) {
  const p = usePaper();
  const large = useContext(raised);
  const { width } = useWindowDimensions();
  const row = (
    <View
      style={{
        flexDirection: 'row',
        alignItems: 'center',
        paddingHorizontal: 16,
        paddingVertical: 10,
        minHeight: 52,
        gap: 12,
      }}
    >
      {leading && <View style={{ minWidth: 24, marginRight: 2, alignItems: 'center' }}>{leading}</View>}
      <View style={{ flex: 1, alignItems: centered ? 'center' : 'flex-start' }}>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 7 }}>
          <Text
            numberOfLines={1}
            style={[
              textTheme.bodyLarge,
              { flexShrink: 1, color: destructive ? p.error : accent ? p.accent : p.ink },
              large && { fontSize: isCupertino() ? 17 : 16, fontWeight: '500', lineHeight: 21 },
            ]}
          >
            {title}
          </Text>
          {badgeLabel && <BadgeDot label={badgeLabel} />}
        </View>
        {subtitle && (
          <Text
            style={[textTheme.bodySmall, { marginTop: 2, color: p.muted }, large && { fontSize: 14, lineHeight: 19 }]}
          >
            {subtitle}
          </Text>
        )}
      </View>
      {value && (
        <Text
          numberOfLines={1}
          style={[
            textTheme.bodyLarge,
            { maxWidth: width * 0.4, color: valueOwed ? p.error : p.muted, fontWeight: valueOwed ? '600' : '400' },
          ]}
        >
          {value}
        </Text>
      )}
      {trailing}
      {isCupertino() && (chevron ?? !!(onTap && !trailing)) && (
        <Svg width={20} height={20}>
          <Path d="M7 4L13 10L7 16" fill="none" stroke={p.muted} strokeWidth={2} />
        </Svg>
      )}
    </View>
  );
  return onTap ? (
    <Pressable scale={0.98} onTap={onTap}>
      {row}
    </Pressable>
  ) : (
    row
  );
}
export function BadgeDot({ label }: BadgeDotProps) {
  const p = usePaper();
  return (
    <View
      accessible={!!label}
      accessibilityLabel={label}
      style={{ width: 8, height: 8, borderRadius: 4, backgroundColor: p.error }}
    />
  );
}
export function GlassCard({ children }: GlassCardProps) {
  return <Glass>{children}</Glass>;
}
export function IconTile({ icon, color }: IconTileProps) {
  return (
    <View
      style={{
        backgroundColor: color,
        width: 30,
        height: 30,
        borderRadius: 8,
        alignItems: 'center',
        justifyContent: 'center',
      }}
    >
      {icon}
    </View>
  );
}
export function GlassMessage({ icon, visual, tint, title, body, actions }: GlassMessageProps) {
  const p = usePaper();
  return (
    <Glass radius={28} padding={20}>
      <View style={{ alignItems: 'center', paddingTop: 12 }}>
        <View
          style={{
            width: 72,
            height: 72,
            backgroundColor: alpha(tint ?? p.muted, 0.14),
            borderRadius: 36,
            alignItems: 'center',
            justifyContent: 'center',
          }}
        >
          {visual ?? icon}
        </View>
        <Text style={[textTheme.titleLarge, { textAlign: 'center', marginTop: 16, color: p.ink, fontWeight: '700' }]}>
          {title}
        </Text>
        {body && (
          <Text style={[textTheme.bodyMedium, { marginTop: 6, color: p.muted, textAlign: 'center' }]}>{body}</Text>
        )}
        {actions && <View style={{ marginTop: 24, alignSelf: 'stretch' }}>{actions}</View>}
      </View>
    </Glass>
  );
}
export function GlassMessageScreen({ message }: GlassMessageScreenProps) {
  return (
    <AmbientBackdrop>
      <SafeAreaView style={{ flex: 1 }}>
        <ScrollView contentContainerStyle={{ flexGrow: 1, justifyContent: 'center', padding: 20 }}>
          {message}
        </ScrollView>
      </SafeAreaView>
    </AmbientBackdrop>
  );
}
export function GlassBanner({ icon, title, body, action, error }: GlassBannerProps) {
  const p = usePaper();
  return (
    <Glass strong style={{ marginTop: 8 }}>
      <View
        style={{
          flexDirection: 'row',
          paddingLeft: 16,
          paddingRight: 8,
          paddingVertical: 12,
          alignItems: 'center',
          gap: 12,
        }}
      >
        {icon}
        <View style={{ flex: 1 }}>
          <Text style={[textTheme.titleSmall, { fontWeight: '600', color: error ? p.error : p.ink }]}>{title}</Text>
          {body && <Text style={[textTheme.bodySmall, { color: p.muted }]}>{body}</Text>}
        </View>
        {action}
      </View>
    </Glass>
  );
}
export function GlassSearchField({ hint, onChanged, autofocus, value }: GlassSearchFieldProps) {
  const p = usePaper();
  return (
    <Glass radius={isCupertino() ? 14 : 28}>
      <View style={{ flexDirection: 'row', alignItems: 'center', paddingHorizontal: 14, gap: 10 }}>
        <Svg width={20} height={20} stroke={p.muted} strokeWidth={2}>
          <Circle cx={8} cy={8} r={6} fill="none" />
          <Path d="M12 12L18 18" />
        </Svg>
        <TextInput
          style={{ paddingVertical: 14, color: p.ink, flex: 1, fontSize: 16 }}
          accessibilityLabel={hint}
          value={value}
          onChangeText={onChanged}
          autoFocus={autofocus}
          placeholder={hint}
          placeholderTextColor={p.muted}
          returnKeyType="search"
        />
      </View>
    </Glass>
  );
}
