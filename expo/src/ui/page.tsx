import { BlurTargetView, BlurView } from 'expo-blur';
import { useRouter } from 'expo-router';
import { type ComponentRef, createContext, useCallback, useEffect, useRef, useState } from 'react';
import {
  Pressable as NativePressable,
  RefreshControl,
  type ScrollView,
  StyleSheet,
  Text,
  useWindowDimensions,
  View,
} from 'react-native';
import Animated, {
  cancelAnimation,
  Easing,
  Extrapolation,
  interpolate,
  scrollTo,
  useAnimatedReaction,
  useAnimatedRef,
  useAnimatedScrollHandler,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import Svg, { Path } from 'react-native-svg';
import { scheduleOnRN } from 'react-native-worklets';
import { glassMotion, usePaper } from '../theme';
import { GlassIconButton, GlassTextButton } from './controls';
import { BadgeDot } from './list';
import { useReducedMotion } from './motion';
import { useNavigation } from './navigation';
import { revealOffset } from './reveal';
import { useModalClose } from './sheets';
import { AmbientBackdrop, isCupertino, Pressable, usePressScale, useTabTarget } from './surfaces';
import type { FlowPageProps, GlassPageProps, GlassTabBarProps } from './types';

// Google's Material icons (Apache 2.0), the rounded ones Flutter uses.
const marks = {
  back: 'M18.98 11.02L7.83 11.02L12.70 6.14C13.08 5.72 13.08 5.11 12.70 4.69C12.33 4.31 11.67 4.31 11.30 4.69L4.69 11.30C4.31 11.67 4.31 12.33 4.69 12.70L11.30 19.31C11.67 19.69 12.33 19.69 12.70 19.31C13.08 18.89 13.08 18.28 12.70 17.86L7.83 12.98L18.98 12.98C19.55 12.98 20.02 12.56 20.02 12C20.02 11.44 19.55 11.02 18.98 11.02Z',
  close:
    'M18.28 5.72C17.91 5.30 17.30 5.30 16.88 5.72L12 10.59L7.13 5.72C6.70 5.30 6.09 5.30 5.72 5.72C5.30 6.09 5.30 6.70 5.72 7.13L10.59 12L5.72 16.88C5.30 17.30 5.30 17.91 5.72 18.28C6.09 18.70 6.70 18.70 7.13 18.28L12 13.41L16.88 18.28C17.30 18.70 17.91 18.70 18.28 18.28C18.70 17.91 18.70 17.30 18.28 16.88L13.41 12L18.28 7.13C18.70 6.75 18.70 6.09 18.28 5.72Z',
  chevron:
    'M14.72 6.70C14.30 6.33 13.69 6.33 13.31 6.70L8.72 11.30C8.30 11.67 8.30 12.33 8.72 12.70L13.31 17.30C13.69 17.67 14.30 17.67 14.72 17.30C15.09 16.92 15.09 16.27 14.72 15.89L10.83 12L14.72 8.11C15.09 7.73 15.09 7.08 14.72 6.70Z',
};
/** The way back: a plain arrow on Android, a round glass button on iPhone. */
export function PageBack({ modal, onTap, scale }: { modal?: boolean; onTap: () => void; scale?: number }) {
  const p = usePaper();
  const ios = isCupertino();
  const size = ios ? 26 : 24;
  const label = modal ? 'Close' : 'Back';
  const icon = (
    <Svg width={size} height={size} viewBox="0 0 24 24">
      <Path fill={p.ink} d={marks[modal ? 'close' : ios ? 'chevron' : 'back']} />
    </Svg>
  );
  if (ios) return <GlassIconButton label={label} onTap={onTap} scale={scale} icon={icon} />;
  return (
    <Pressable label={label} onTap={onTap} scale={scale}>
      <View style={{ width: 48, height: 48, alignItems: 'center', justifyContent: 'center' }}>{icon}</View>
    </Pressable>
  );
}

type Part = ComponentRef<typeof View>;
/** Scrolls the page until a part of it shows. */
export const Reveal = createContext<(part: Part | null, edge: 'start' | 'end') => void>(() => {});

/** A page's scrolling, and the way to bring a part of it into view below `inset`. */
function useReveal(inset: number) {
  const y = useSharedValue(0);
  const onScroll = useAnimatedScrollHandler(e => {
    y.value = e.contentOffset.y;
  });
  const still = useReducedMotion();
  const scroll = useAnimatedRef<ScrollView>();
  const frame = useRef<Part>(null);
  const content = useRef(0);
  const goal = useSharedValue(-1);
  useAnimatedReaction(
    () => goal.value,
    (to, previous) => {
      if (to >= 0 && previous !== null && to !== previous) scrollTo(scroll, 0, to, false);
    },
  );
  const reveal = useCallback(
    (part: Part | null, edge: 'start' | 'end') => {
      frame.current?.measureInWindow((_x, top0, _w, height) => {
        part?.measureInWindow((_px, top1, _pw, tall) => {
          const view = { top: top0 + inset, bottom: top0 + height };
          const from = y.value;
          const to = revealOffset(from, view, { top: top1, bottom: top1 + tall }, edge, content.current - height);
          if (to === from) return;
          goal.value = from;
          goal.value = withTiming(to, {
            duration: still ? 0 : glassMotion.fast,
            easing: Easing.bezier(...glassMotion.curve),
          });
        });
      });
    },
    [goal, inset, still, y],
  );
  const scrolling = {
    ref: scroll,
    onScroll,
    onScrollBeginDrag: () => cancelAnimation(goal),
    onContentSizeChange: (_width: number, height: number) => {
      content.current = height;
    },
    scrollEventThrottle: 16,
  };
  return { y, scroll, frame, reveal, scrolling };
}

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
  const bar = tab ? 0 : ios ? 52 : 56;
  const { y, frame, reveal, scrolling } = useReveal(top + bar);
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
        <View ref={frame} collapsable={false} style={{ flex: 1 }}>
          <Animated.ScrollView
            {...scrolling}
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
                  onLongPress={
                    onTitleLongPress ?? (tab && title === 'Today' ? () => router.push('/measure') : undefined)
                  }
                  numberOfLines={1}
                  style={{
                    fontSize: ios ? 34 : 32,
                    letterSpacing: -0.5,
                    color: p.ink,
                    fontWeight: ios ? '700' : '400',
                  }}
                >
                  {title}
                </Text>
              </Animated.View>
            )}
            <View style={{ paddingTop: 4 }}>
              <Reveal.Provider value={reveal}>{children}</Reveal.Provider>
            </View>
            {footer && <View style={{ marginTop: 'auto', paddingTop: 12, alignItems: 'center' }}>{footer}</View>}
          </Animated.ScrollView>
        </View>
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
              <GlassTextButton label="Cancel" onPressed={close} />
            ) : (
              <PageBack modal={modal} onTap={close} />
            )}
            <Animated.View style={[{ flex: 1, marginLeft: ios ? 16 : 20, marginRight: 16 }, folded]}>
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
/**
 * New habit's page: the head and the step bar stand above the list, straight on the sky, with no band
 * behind them. A new `step` starts at its top. Without `onBack` the head has only its title.
 */
export function FlowPage({ title, step, steps, onBack, onClose, dock, children }: FlowPageProps) {
  const p = usePaper();
  const { top, bottom } = useSafeAreaInsets();
  const { width } = useWindowDimensions();
  const ios = isCupertino();
  const { scroll, frame, reveal, scrolling } = useReveal(0);
  // biome-ignore lint/correctness/useExhaustiveDependencies: a new step is what starts it.
  useEffect(() => scroll.current?.scrollTo({ y: 0, animated: false }), [scroll, step]);
  const button = (label: string, icon: keyof typeof marks, size: number, onTap: () => void, round?: boolean) => (
    <Pressable label={label} onTap={onTap}>
      <View
        style={[
          { width: 44, height: 44, alignItems: 'center', justifyContent: 'center' },
          round && {
            borderRadius: 22,
            borderWidth: 1,
            borderColor: p.flow.line,
            backgroundColor: p.flow.glass,
          },
        ]}
      >
        <Svg width={size} height={size} viewBox="0 0 24 24">
          <Path fill={p.ink} d={marks[icon]} />
        </Svg>
      </View>
    </Pressable>
  );
  const name = (
    <Text numberOfLines={1} style={{ fontSize: ios ? 17 : 20, fontWeight: ios ? '600' : '500', color: p.ink }}>
      {title}
    </Text>
  );
  const space = <View style={{ width: 44 }} />;
  return (
    <AmbientBackdrop>
      <View
        style={{
          marginTop: top + 8,
          marginBottom: 8,
          marginHorizontal: 12,
          height: 44,
          flexDirection: 'row',
          alignItems: 'center',
        }}
      >
        {onBack ? button('Back', ios ? 'chevron' : 'back', ios ? 26 : 24, onBack, ios) : space}
        <View style={{ flex: 1, marginLeft: ios ? 0 : 10, alignItems: ios ? 'center' : 'flex-start' }}>{name}</View>
        {onClose ? button('Close', 'close', 23, onClose) : space}
      </View>
      {steps && (
        <View
          accessible
          accessibilityLabel={`Step ${step + 1} of ${steps}`}
          style={{ flexDirection: 'row', gap: 6, paddingHorizontal: 20, paddingBottom: 4 }}
        >
          {Array.from({ length: steps }, (_, i) => (
            <View
              // biome-ignore lint/suspicious/noArrayIndexKey: the steps never move.
              key={i}
              style={{ height: 4, flex: 1, borderRadius: 2, backgroundColor: i <= step ? p.accent : p.flow.line }}
            />
          ))}
        </View>
      )}
      <View ref={frame} collapsable={false} style={{ flex: 1 }}>
        <Animated.ScrollView
          {...scrolling}
          contentContainerStyle={{ paddingTop: 12, paddingHorizontal: width <= 360 ? 13 : 18, paddingBottom: 28 }}
        >
          <Reveal.Provider value={reveal}>{children}</Reveal.Provider>
        </Animated.ScrollView>
      </View>
      <View
        style={{
          borderTopWidth: 1,
          borderColor: p.flow.line,
          paddingHorizontal: 16,
          paddingTop: 9,
          paddingBottom: Math.max(15, bottom),
        }}
      >
        {dock}
      </View>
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
