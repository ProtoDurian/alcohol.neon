import { useState } from 'react';
import { StyleSheet, Switch, Text, View } from 'react-native';
import { Pressable as NativePressable } from 'react-native-gesture-handler';
import Animated, {
  Easing,
  interpolateColor,
  useAnimatedStyle,
  useDerivedValue,
  withTiming,
} from 'react-native-reanimated';
import Svg, { Path } from 'react-native-svg';
import { alpha, textTheme, usePaper } from '../theme';
import { LoadingRing } from './LoadingRing';
import { useReducedMotion } from './motion';
import { Grain } from './paper';
import { Glass, Pressable } from './surfaces';
import type {
  GlassButtonProps,
  GlassIconButtonProps,
  GlassPillProps,
  GlassSwitchProps,
  GlassTextButtonProps,
  PaperButtonKind,
  PaperButtonProps,
} from './types';

// Google's Material icon open_in_new_rounded (Apache 2.0).
const opensOutside =
  'M18 18.98L6 18.98C5.44 18.98 5.02 18.56 5.02 18L5.02 6C5.02 5.44 5.44 5.02 6 5.02L11.02 5.02C11.53 5.02 12 4.55 12 3.98C12 3.47 11.53 3 11.02 3L5.02 3C3.89 3 3 3.89 3 5.02L3 18.98C3 20.11 3.89 21 5.02 21L18.98 21C20.11 21 21 20.11 21 18.98L21 12.98C21 12.47 20.53 12 20.02 12C19.45 12 18.98 12.47 18.98 12.98L18.98 18C18.98 18.56 18.56 18.98 18 18.98ZM14.02 3.98C14.02 4.55 14.44 5.02 15 5.02L17.58 5.02L8.44 14.11C8.06 14.53 8.06 15.14 8.44 15.56C8.86 15.94 9.47 15.94 9.89 15.56L18.98 6.42L18.98 9C18.98 9.56 19.45 9.98 20.02 9.98C20.53 9.98 21 9.56 21 9L21 3.98C21 3.47 20.53 3 20.02 3L15 3C14.44 3 14.02 3.47 14.02 3.98Z';
function paperInk(kind: PaperButtonKind, p: ReturnType<typeof usePaper>) {
  const edge = p.dark ? '#aebccb' : '#d5dee6';
  switch (kind) {
    case 'apple':
      return { fill: '#ffffff', ink: '#000000', edge, rim: '#ffffff' };
    case 'google':
      return { fill: '#f2f2f2', ink: '#1f1f1f', edge, rim: '#ffffff' };
    case 'email':
      return {
        fill: p.dark ? '#f7f1e6' : '#fffcf4',
        ink: p.dark ? '#1d4668' : '#235b82',
        edge: p.dark ? '#c8bba2' : '#e3dccb',
        rim: '#ffffff',
      };
    case 'primary':
      return { fill: p.accent, ink: p.onAccent, edge: p.dark ? '#5885a8' : '#2b3f4f', rim: '#ffffff47' };
    default:
      return {
        fill: p.dark ? '#48485c' : '#fffcf4',
        ink: kind === 'danger' ? (p.dark ? '#ffb9b2' : '#b3261e') : p.ink,
        edge: p.dark ? '#1f1f2d' : '#e3dccb',
        rim: p.rim,
      };
  }
}
export function PaperButton({
  label,
  onPressed,
  busy,
  small,
  kind = 'primary',
  external,
  leading,
  icon,
  semanticLabel,
  expand = true,
  offInk,
}: PaperButtonProps) {
  const p = usePaper();
  const [down, setDown] = useState(false);
  const still = useReducedMotion();
  const { ink, fill, edge, rim } = paperInk(kind, p);
  const pressed = down || busy;
  const disabled = !onPressed && !busy;
  const provider = kind === 'apple' || kind === 'google' || kind === 'email';
  const off = disabled && !provider;
  const color = off ? (offInk ?? p.muted) : ink;
  const radius = small ? 10 : 13;
  const lift = p.dark
    ? '0px 2px 4px #00000099, 0px 12px 24px -8px #000000cc'
    : '0px 2px 4px #14304a26, 0px 10px 24px -10px #14304a80, 0px 6px 12px -4px #14304a2e';
  const rest = off ? alpha(fill, 0.22) : fill;
  const amount = useDerivedValue(() =>
    withTiming(pressed ? 1 : 0, { duration: still ? 0 : 120, easing: Easing.linear }),
  );
  const motion = useAnimatedStyle(() => ({
    transform: [{ translateY: 1.5 * amount.value }],
    backgroundColor: provider
      ? fill
      : interpolateColor(amount.value * 0.05, [0, 1], [rest, '#000000'], 'RGB', { gamma: 1 }),
  }));
  const raised = useAnimatedStyle(() => ({ opacity: 1 - amount.value }));
  const lowered = useAnimatedStyle(() => ({ opacity: amount.value }));
  return (
    <Animated.View style={[{ alignSelf: small || !expand ? 'center' : 'stretch', borderRadius: radius }, motion]}>
      {!off && (
        <>
          <Animated.View
            pointerEvents="none"
            style={[
              StyleSheet.absoluteFill,
              { borderRadius: radius, boxShadow: `0px 1.5px 0px ${edge}, ${lift}` },
              raised,
            ]}
          />
          <Animated.View
            pointerEvents="none"
            style={[StyleSheet.absoluteFill, { borderRadius: radius, boxShadow: '0px 1px 3px #00000054' }, lowered]}
          />
        </>
      )}
      <NativePressable
        accessibilityRole="button"
        accessibilityLabel={semanticLabel ?? label}
        accessibilityState={{ busy, disabled: !onPressed || !!busy }}
        disabled={!onPressed || busy}
        onPress={onPressed}
        onPressIn={() => setDown(true)}
        onPressOut={() => setDown(false)}
        style={{
          minHeight: small ? 36 : 50,
          borderRadius: radius,
          borderColor: off ? p.separator : edge,
          borderWidth: off ? 1 : 0,
          alignItems: 'center',
          justifyContent: 'center',
        }}
      >
        {kind !== 'apple' && kind !== 'google' && !off && <Grain opacity={0.45} style={{ borderRadius: radius }} />}
        {!disabled && !pressed && (
          <View
            pointerEvents="none"
            style={[StyleSheet.absoluteFill, { borderRadius: radius, borderTopWidth: 1, borderTopColor: rim }]}
          />
        )}
        <View
          style={{
            flexDirection: 'row',
            gap: small ? 6 : 10,
            paddingHorizontal: small ? 14 : expand ? 40 : 22,
            paddingVertical: small ? 5 : 8,
            alignItems: 'center',
            justifyContent: 'center',
          }}
        >
          {leading ?? icon}
          <Text
            style={{
              color,
              fontFamily: kind === 'google' ? 'GoogleSans-Medium' : undefined,
              fontSize: small ? 14 : 16,
              lineHeight: small ? 18 : 21,
              fontWeight: provider ? '500' : '600',
              textAlign: 'center',
              flexShrink: 1,
              letterSpacing: kind === 'apple' ? -0.3 : -0.1,
            }}
          >
            {label}
          </Text>
          {external && (
            <Svg width={18} height={18} viewBox="0 0 24 24">
              <Path fill={color} d={opensOutside} />
            </Svg>
          )}
        </View>
        {busy && <LoadingRing color={ink} size={18} stroke={2} style={{ position: 'absolute', right: 14 }} />}
      </NativePressable>
    </Animated.View>
  );
}
export function GlassButton({ label, onPressed, busy, compact, secondary }: GlassButtonProps) {
  return (
    <PaperButton
      label={label}
      onPressed={onPressed}
      busy={busy}
      small={compact}
      kind={secondary ? 'secondary' : 'primary'}
    />
  );
}
export function ChooserLink({ label, onTap }: { label: string; onTap: () => void }) {
  const p = usePaper();
  return (
    <Pressable onTap={onTap} style={{ minHeight: 48, minWidth: 48, justifyContent: 'center' }}>
      <Text style={{ fontSize: 14, fontWeight: '700', color: p.accent, textDecorationLine: 'underline' }}>{label}</Text>
    </Pressable>
  );
}
export function GlassTextButton({ label, onPressed, muted, destructive, scale = 0.94 }: GlassTextButtonProps) {
  const p = usePaper();
  return (
    <Pressable onTap={onPressed} scale={scale} label={label}>
      <View
        style={{
          minHeight: 44,
          minWidth: 44,
          justifyContent: 'center',
          paddingHorizontal: 12,
          opacity: onPressed ? 1 : 0.45,
        }}
      >
        <Text
          style={[
            textTheme.labelLarge,
            { textAlign: 'center', color: destructive ? p.error : muted ? p.muted : p.accent, fontWeight: '600' },
          ]}
        >
          {label}
        </Text>
      </View>
    </Pressable>
  );
}
export function GlassIconButton({ icon, label, onTap, dimension = 36, scale = 0.92 }: GlassIconButtonProps) {
  return (
    <Pressable label={label} onTap={onTap} scale={scale}>
      <Glass radius={dimension / 2} blur>
        <View style={{ height: dimension, width: dimension, justifyContent: 'center', alignItems: 'center' }}>
          {icon}
        </View>
      </Glass>
    </Pressable>
  );
}
export function GlassSwitch({ value, onChanged }: GlassSwitchProps) {
  const p = usePaper();
  return (
    <Switch
      disabled={!onChanged}
      value={value}
      onValueChange={onChanged}
      trackColor={{ true: p.accent, false: p.track }}
      thumbColor="#ffffff"
    />
  );
}
export function GlassPill({ label, on, icon, onTap }: GlassPillProps) {
  const p = usePaper();
  return (
    <Pressable scale={0.94} onTap={onTap} label={label}>
      <View
        style={{
          flexDirection: 'row',
          alignItems: 'center',
          gap: 4,
          paddingVertical: 8,
          paddingLeft: 16,
          paddingRight: icon ? 10 : 16,
          borderRadius: 40,
          borderWidth: 1,
          borderColor: p.separator,
          backgroundColor: on ? p.accent : p.fill,
        }}
      >
        <Text numberOfLines={1} style={{ fontWeight: '600', lineHeight: 20, color: on ? p.onAccent : p.ink }}>
          {label}
        </Text>
        {icon}
      </View>
    </Pressable>
  );
}
