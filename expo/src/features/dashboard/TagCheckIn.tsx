import { ImpactFeedbackStyle, impactAsync } from 'expo-haptics';
import { useEffect, useState } from 'react';
import { Platform, ScrollView, Text, View } from 'react-native';
import Animated, { Easing, useAnimatedStyle, useSharedValue, withRepeat, withTiming } from 'react-native-reanimated';
import { SafeAreaView } from 'react-native-safe-area-context';
import Svg, { Circle, Path } from 'react-native-svg';
import { ErrorLog } from '../../core/errorLog';
import { ErrorWords } from '../../core/errorWords';
import { alpha, usePaper } from '../../theme';
import { Pressable, useNavigation, useReducedMotion, useScreenParams } from '../../ui';
import { useMotionEnabled } from '../../ui/motion';
import { cancelScan, nfcState, scanTag } from '../nfc/nfcService';

export function TagGlyph({ size }: { size: number }) {
  const p = usePaper();
  return (
    <Svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke={p.accent}
      strokeWidth={1.9}
      strokeLinecap="round"
      strokeLinejoin="round"
    >
      <Path d="M3 5.5h6.7a2 2 0 0 1 1.4.6l7 7a2 2 0 0 1 0 2.8l-5.2 5.2a2 2 0 0 1-2.8 0l-7-7a2 2 0 0 1-.6-1.4V6a.5.5 0 0 1 .5-.5Z" />
      <Circle cx={7.1} cy={10.1} r={1.4} stroke="none" fill={p.accent} />
      <Path d="M15.1 5.7a5 5 0 0 1 3.2 3.2M16.1 2a9 9 0 0 1 5.9 5.9" />
    </Svg>
  );
}
function Beacon() {
  const active = useMotionEnabled();
  const p = usePaper(),
    still = useReducedMotion(),
    clock = useSharedValue(1);
  useEffect(() => {
    clock.value = still || !active ? 1 : 0;
    if (!still && active) {
      clock.value = withRepeat(withTiming(1, { duration: 1650, easing: Easing.bezier(0, 0, 0.58, 1) }), -1);
    }
  }, [still, clock, active]);
  const pulse = useAnimatedStyle(() => ({ opacity: 1 - clock.value, transform: [{ scale: 1 + 0.5 * clock.value }] }));
  return (
    <View
      style={{
        width: 64,
        height: 64,
        borderRadius: 32,
        alignItems: 'center',
        justifyContent: 'center',
        backgroundColor: alpha(p.accent, 0.12),
      }}
    >
      <Animated.View
        style={[
          { position: 'absolute', width: 64, height: 64, borderRadius: 32, backgroundColor: alpha(p.accent, 0.3) },
          pulse,
        ]}
      />
      <TagGlyph size={32} />
    </View>
  );
}
export function TagCheckIn() {
  const { name = 'This habit' } = useScreenParams<{ name?: string }>();
  const nav = useNavigation(),
    p = usePaper();
  const [title, setTitle] = useState<string>(),
    [error, setError] = useState<string>();
  const [scanning, setScanning] = useState(false);
  useEffect(() => {
    let active = true,
      reading = false;
    async function listen() {
      const state = await nfcState();
      if (!active) return;
      if (state !== 'on') {
        setTitle(state === 'off' ? 'NFC is off. Turn it on in Settings to scan.' : 'This phone has no tag reader.');
        return;
      }
      const system = Platform.OS === 'ios';
      if (!system) {
        setScanning(true);
        setTitle('Hold your phone near the tag');
      }
      while (active) {
        reading = true;
        const result = await scanTag();
        reading = false;
        if (!active) return;
        if (result.ok && result.value.kind === 'lazytax') {
          void impactAsync(ImpactFeedbackStyle.Medium);
          nav.pop({ tagId: result.value.tagId });
          return;
        }
        if (result.ok) {
          if (system) {
            setTitle('That isn’t a LazyTax tag.');
            return;
          }
          setError(`That isn’t a LazyTax tag. Hold your phone near the tag for ${name}.`);
        } else {
          const words = ErrorWords.of(result.problem, { thing: 'tag' });
          const entry = ErrorLog.of(result.problem) ?? ErrorLog.record(result.problem);
          entry.shown ??= 'tag_check_in sheet';
          if (system) {
            setTitle(words.silent ? 'Scan cancelled.' : `${words.headline}.`);
            return;
          }
          setError(words.silent ? undefined : `${words.headline}. ${words.line}`);
        }
      }
    }
    void listen();
    return () => {
      active = false;
      if (reading) cancelScan();
    };
  }, [nav, name]);
  const small = { fontSize: 13, lineHeight: 18, color: p.muted, textAlign: 'center' as const };
  const link = { minHeight: 48, alignSelf: 'stretch' as const, justifyContent: 'center' as const };
  const label = { fontSize: 15, fontWeight: '600' as const, textAlign: 'center' as const };
  return (
    <SafeAreaView edges={['bottom']}>
      <ScrollView contentContainerStyle={{ paddingHorizontal: 22, paddingBottom: 16, alignItems: 'center' }}>
        <Text style={small}>{name}</Text>
        {scanning && (
          <View style={{ marginVertical: 20 }}>
            <Beacon />
          </View>
        )}
        <Text
          accessibilityLiveRegion="polite"
          style={{
            color: p.ink,
            textAlign: 'center',
            fontSize: 22,
            letterSpacing: -0.6,
            lineHeight: 26,
            fontWeight: '700',
            maxWidth: scanning ? 160 : 250,
            marginVertical: 10,
          }}
        >
          {title}
        </Text>
        {error && <Text style={[small, { marginBottom: 6 }]}>{error}</Text>}
        <Pressable style={link} onTap={() => nav.pop({ tagId: null })}>
          <Text style={[label, { color: p.accent, textDecorationLine: 'underline' }]}>Check in without the tag</Text>
        </Pressable>
        <Text style={small}>Once done, you can’t undo this check-in.</Text>
        <Pressable style={link} onTap={() => nav.pop()}>
          <Text style={[label, { color: p.muted }]}>Cancel</Text>
        </Pressable>
      </ScrollView>
    </SafeAreaView>
  );
}
