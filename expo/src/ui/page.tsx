import { BlurTargetView, BlurView } from 'expo-blur';
import { useRouter } from 'expo-router';
import { type ComponentRef, useState } from 'react';
import { Pressable as NativePressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import Animated, {
  Extrapolation,
  interpolate,
  useAnimatedReaction,
  useAnimatedScrollHandler,
  useAnimatedStyle,
  useSharedValue,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import Svg, { Path } from 'react-native-svg';
import { scheduleOnRN } from 'react-native-worklets';
import { usePaper } from '../theme';
import { GlassIconButton, GlassTextButton } from './controls';
import { BadgeDot } from './list';
import { useNavigation } from './navigation';
import { useModalClose } from './sheets';
import { AmbientBackdrop, isCupertino, usePressScale, useTabTarget } from './surfaces';
import type { GlassPageProps, GlassTabBarProps } from './types';

export function GlassPage({
  title,
  children,
  modal,
  tab,
  dock,
  floatingActionButton,
  actions,
  footer,
  onRefresh,
  onBack,
  backScale,
  onTitleLongPress,
}: GlassPageProps) {
  const p = usePaper();
  const { top, bottom } = useSafeAreaInsets();
  const ios = isCupertino();
  const nav = useNavigation();
  const router = useRouter();
  const target = useTabTarget();
  const [refreshing, setRefreshing] = useState(false);
  const [folding, setFolding] = useState(false);
  const y = useSharedValue(0);
  const onScroll = useAnimatedScrollHandler(e => {
    y.value = e.contentOffset.y;
  });
  useAnimatedReaction(
    () => y.value > 28,
    (visible, previous) => {
      if (visible !== previous) scheduleOnRN(setFolding, visible);
    },
  );
  const folded = useAnimatedStyle(() => ({
    opacity: modal ? 1 : interpolate(y.value, [28, 56], [0, 1], Extrapolation.CLAMP),
  }));
  const expanded = useAnimatedStyle(() => ({
    opacity: interpolate(y.value, [0, 56 / 1.8], [1, 0], Extrapolation.CLAMP),
  }));
  const bar = tab ? 0 : ios ? 52 : 56;
  const modalClose = useModalClose();
  const close = onBack ?? modalClose ?? (() => nav.pop());
  const blur = (
    <BlurView
      blurTarget={target}
      blurMethod="dimezisBlurViewSdk31Plus"
      tint={p.dark ? 'dark' : 'light'}
      intensity={96}
      style={[StyleSheet.absoluteFill, { backgroundColor: p.strongFill }]}
    />
  );
  const refresh = async () => {
    setRefreshing(true);
    try {
      await onRefresh?.();
    } finally {
      setRefreshing(false);
    }
  };
  return (
    <AmbientBackdrop>
      <BlurTargetView ref={target} style={{ flex: 1 }}>
        <Animated.ScrollView
          onScroll={onScroll}
          scrollEventThrottle={16}
          contentContainerStyle={{
            flexGrow: 1,
            paddingTop: top + bar,
            paddingHorizontal: 16,
            paddingBottom: (dock ? 0 : bottom) + (tab ? 56 : 0) + (footer ? 8 : 32),
          }}
          refreshControl={
            onRefresh ? (
              <RefreshControl refreshing={refreshing} onRefresh={refresh} progressViewOffset={top + bar} />
            ) : undefined
          }
        >
          {!modal && (
            <Animated.View
              style={[{ height: 56, justifyContent: 'flex-end', paddingHorizontal: 4, paddingBottom: 6 }, expanded]}
            >
              <Text
                accessibilityRole="header"
                onLongPress={onTitleLongPress ?? (tab && title === 'Today' ? () => router.push('/measure') : undefined)}
                numberOfLines={1}
                style={{ fontSize: ios ? 34 : 32, letterSpacing: -0.5, color: p.ink, fontWeight: ios ? '700' : '400' }}
              >
                {title}
              </Text>
            </Animated.View>
          )}
          <View style={{ paddingTop: 4 }}>{children}</View>
          {footer && <View style={{ marginTop: 'auto', paddingTop: 12, alignItems: 'center' }}>{footer}</View>}
        </Animated.ScrollView>
      </BlurTargetView>
      <View pointerEvents="box-none" style={{ position: 'absolute', top: 0, left: 0, right: 0, height: top + bar }}>
        <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, folded]}>
          {(modal || folding) && blur}
        </Animated.View>
        {!tab && (
          <View
            style={{
              marginTop: top,
              height: bar,
              flexDirection: 'row',
              alignItems: 'center',
              paddingHorizontal: ios ? 16 : 4,
            }}
          >
            {ios && modal ? (
              <GlassTextButton label="Cancel" onPressed={close} scale={backScale} />
            ) : (
              <GlassIconButton
                label={modal ? 'Close' : 'Back'}
                onTap={close}
                scale={backScale}
                icon={
                  <Svg width={24} height={24}>
                    <Path
                      stroke={p.ink}
                      strokeWidth={2}
                      strokeLinecap="round"
                      strokeLinejoin="round"
                      fill="none"
                      d={modal ? 'M6 6L18 18M18 6L6 18' : ios ? 'M15 4L7 12L15 20' : 'M20 12H4M12 4L4 12L12 20'}
                    />
                  </Svg>
                }
              />
            )}
            <Animated.View style={[{ flex: 1, marginHorizontal: 16 }, folded]}>
              <Text
                numberOfLines={1}
                style={{
                  fontSize: ios ? 17 : 22,
                  textAlign: ios ? 'center' : 'left',
                  fontWeight: ios ? '600' : '400',
                  color: p.ink,
                }}
              >
                {title}
              </Text>
            </Animated.View>
            {actions}
          </View>
        )}
      </View>
      {floatingActionButton && (
        <View style={{ position: 'absolute', right: 16, bottom: bottom + 16 }}>{floatingActionButton}</View>
      )}
      {dock && (
        <View
          style={{
            paddingHorizontal: 16,
            paddingTop: 12,
            paddingBottom: Math.max(12, bottom),
            borderTopWidth: 0.5,
            borderColor: p.separator,
          }}
        >
          {blur}
          {dock}
        </View>
      )}
    </AmbientBackdrop>
  );
}
function TabButton({
  tab,
  selected,
  onPress,
}: {
  tab: GlassTabBarProps['tabs'][number];
  selected: boolean;
  onPress: () => void;
}) {
  const p = usePaper();
  const { motion, ...handlers } = usePressScale(0.94);
  return (
    <NativePressable
      accessibilityRole="tab"
      accessibilityLabel={tab.badge && tab.badgeLabel ? `${tab.label}. ${tab.badgeLabel}` : tab.label}
      accessibilityState={{ selected }}
      onPress={onPress}
      {...handlers}
      style={{ flex: 1, minHeight: 56, alignItems: 'center', justifyContent: 'center' }}
    >
      <Animated.View style={[{ alignItems: 'center', gap: 2 }, motion]}>
        <View>
          {tab.icon}
          {tab.badge && (
            <View style={{ position: 'absolute', right: -4, top: -1 }}>
              <BadgeDot />
            </View>
          )}
        </View>
        <Text style={{ fontSize: 11, fontWeight: selected ? '700' : '500', color: selected ? p.accent : p.muted }}>
          {tab.label}
        </Text>
      </Animated.View>
    </NativePressable>
  );
}

export function GlassTabBar({
  tabs,
  index,
  onTap,
  target,
}: GlassTabBarProps & { target?: React.RefObject<ComponentRef<typeof View> | null> }) {
  const p = usePaper();
  const { bottom } = useSafeAreaInsets();
  return (
    <View
      style={{
        flexDirection: 'row',
        borderTopWidth: 0.5,
        borderColor: p.separator,
        paddingBottom: bottom,
        backgroundColor: p.strongFill,
      }}
    >
      {target && (
        <BlurView
          blurTarget={target}
          blurMethod="dimezisBlurViewSdk31Plus"
          tint={p.dark ? 'dark' : 'light'}
          intensity={96}
          style={StyleSheet.absoluteFill}
        />
      )}
      {tabs.map((tab, i) => (
        <TabButton key={tab.label} tab={tab} selected={i === index} onPress={() => onTap(i)} />
      ))}
    </View>
  );
}
