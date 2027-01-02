import { useEffect, useLayoutEffect, useRef } from 'react';
import { ActivityIndicator, Text, useWindowDimensions, View } from 'react-native';
import { GestureDetector, Pressable, useCompetingGestures, usePanGesture } from 'react-native-gesture-handler';
import Animated, { Easing, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import Svg, { Path } from 'react-native-svg';
import { scheduleOnRN } from 'react-native-worklets';
import { useFeatures } from '../../session/hooks';
import { usePaper } from '../../theme';
import { GlassTextButton, HabitArt, habitArt, PaperButton, PencilTick, useSheets } from '../../ui';
import { shownPicture } from '../habit/habitPicture';
import { formatMoney } from './owed';
import { TagGlyph } from './TagCheckIn';
import { proofLabel, rowStreak, sortTimeOf, type TodayItem } from './todayPlan';

type Action = 'skip' | 'edit' | 'tick' | 'undo';
type Props = {
  item: TodayItem;
  busy: boolean;
  undo: boolean;
  still: boolean;
  revealed: number;
  reveal: (side: number) => void;
  act: (action: Action) => void;
  move?: (steps: number) => void;
  first: boolean;
  last: boolean;
  leaving: boolean;
};
const labels = {
  skipped: 'Skipped',
  frozen: 'Frozen',
  settled: 'Missed',
  vacation: 'Vacation',
  paused: 'Paused',
  unknown: 'Unavailable',
  todo: '',
  done: '',
  rest: '',
};
function Streak({ days }: { days: number }) {
  const p = usePaper();
  return (
    <View
      accessible
      accessibilityLabel={`${days} day streak`}
      style={{ flexDirection: 'row', alignItems: 'center', gap: 3 }}
    >
      <Svg width={14} height={18} viewBox="0 0 14 18">
        <Path d="M7 0C9 6 14 7 14 11A7 7 0 1 1 0 11Q0 8 3 5Q3 9 5 9Q8 5 7 0Z" fill={p.flame} />
      </Svg>
      <Text style={{ fontWeight: '600', color: p.flame }}>{days}</Text>
    </View>
  );
}
export function HabitRow(props: Props) {
  const { habit } = props.item;
  // FlashList recycles cells. Each habit needs its own handlers and animation state.
  return <HabitContent key={habit.id ?? habit.name ?? ''} {...props} />;
}

function HabitContent({ item, busy, undo, still, revealed, reveal, act, move, first, last, leaving }: Props) {
  const p = usePaper(),
    sheets = useSheets(),
    { stakes } = useFeatures(),
    { width, fontScale } = useWindowDimensions();
  const { habit: h, state, open } = item;
  const name = h.name ?? 'Habit',
    nfc = h.proof === 'nfc',
    enabled = open && !!h.id && !busy;
  const art = habitArt(shownPicture(h.pictureKey, h.name));
  const minutes = sortTimeOf(h);
  const time =
    minutes == null
      ? 'Anytime'
      : new Date(2026, 0, 1, 0, minutes).toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' });
  const stake = stakes && h.stake.amount > 0 ? formatMoney(h.stake.amount, h.stake.currency) : null;
  const days = rowStreak(item);
  const below = width < 360 || fontScale >= 1.3;
  const x = useSharedValue(0),
    fold = useSharedValue(1),
    drag = useSharedValue(0);
  const rowHeight = useSharedValue(76);
  const downX = useSharedValue(0);
  const start = useSharedValue(0);
  const latest = useRef<{ reveal: Props['reveal']; move: Props['move']; enabled: boolean } | null>(null);
  useLayoutEffect(() => {
    latest.current = { reveal, move, enabled };
    return () => {
      latest.current = null;
    };
  }, [reveal, move, enabled]);
  useEffect(() => {
    x.value = still ? revealed * 84 : withTiming(revealed * 84, { duration: 160, easing: Easing.out(Easing.cubic) });
  }, [revealed, x, still]);
  useEffect(() => {
    fold.value = still || !leaving ? 1 : withTiming(0, { duration: 260 });
  }, [leaving, still, fold]);
  const shift = useAnimatedStyle(() => ({
    transform: [{ translateX: x.value }, { translateY: drag.value }],
    borderRadius: Math.min(24, Math.abs(x.value)),
  }));
  const fade = useAnimatedStyle(() => ({ opacity: Math.max(0, Math.min(1, (48 - Math.abs(x.value)) / 40)) }));
  const collapse = useAnimatedStyle(() => ({ opacity: fold.value, transform: [{ scaleY: fold.value }] }));
  function showSide(side: number) {
    const current = latest.current;
    if (current?.enabled) current.reveal(side);
  }
  function reorder(steps: number) {
    if (steps) latest.current?.move?.(steps);
  }
  const swipe = usePanGesture({
    enabled,
    maxPointers: 1,
    activeOffsetX: [-8, 8],
    failOffsetY: [-8, 8],
    onBegin: event => {
      'worklet';
      downX.value = event.absoluteX;
    },
    onActivate: event => {
      'worklet';
      // Native pans reset translation at activation. Count the initial travel too.
      start.value = revealed * 84 + event.absoluteX - downX.value - event.translationX;
      if (!revealed) scheduleOnRN(showSide, 0);
    },
    onUpdate: event => {
      'worklet';
      const dx = start.value + event.translationX;
      x.value = Math.sign(dx) * Math.min(90, Math.min(84, Math.abs(dx)) + Math.max(0, Math.abs(dx) - 84) * 0.18);
    },
    onDeactivate: event => {
      'worklet';
      if (event.canceled) {
        x.value = revealed * 84;
        return;
      }
      const dx = start.value + event.translationX;
      const side = Math.abs(dx) > 32 ? Math.sign(dx) : 0;
      x.value = still ? side * 84 : withTiming(side * 84, { duration: 160 });
      scheduleOnRN(showSide, side);
    },
  });
  const hold = usePanGesture({
    enabled: !!move,
    maxPointers: 1,
    activateAfterLongPress: 500,
    onUpdate: event => {
      'worklet';
      drag.value = event.translationY;
    },
    onDeactivate: event => {
      'worklet';
      drag.value = 0;
      if (!event.canceled) scheduleOnRN(reorder, Math.round(event.translationY / rowHeight.value));
    },
  });
  const pan = useCompetingGestures(swipe, hold);
  async function panel() {
    if (revealed) {
      reveal(0);
      return;
    }
    if (!open) {
      act('edit');
      return;
    }
    if (!enabled) return;
    const picked = await sheets.showGlassSheet<Action>(
      <View style={{ padding: 18, gap: 16 }}>
        <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' }}>
          <Text style={{ fontSize: 20, fontWeight: '600', color: p.ink, flex: 1 }}>{name}</Text>
          <GlassTextButton label="Close" onPressed={() => sheets.close()} />
        </View>
        <View
          style={{
            flexDirection: below ? 'column' : 'row',
            justifyContent: 'space-around',
            alignItems: 'center',
            gap: 12,
          }}
        >
          <PaperButton label="Skip" expand={false} kind="secondary" onPressed={() => sheets.close('skip')} />
          <PaperButton label={nfc ? 'Scan tag' : 'Complete'} expand={false} onPressed={() => sheets.close('tick')} />
          <PaperButton label="Edit" expand={false} kind="secondary" onPressed={() => sheets.close('edit')} />
        </View>
      </View>,
    );
    if (picked) act(picked);
  }
  const actions = [
    ...(enabled ? [{ name: 'skip', label: 'Skip today' }] : []),
    ...(move
      ? [
          { name: 'up', label: 'Move up' },
          { name: 'down', label: 'Move down' },
        ]
      : []),
  ];
  const tick = () => {
    if (revealed) reveal(0);
    else if (enabled || undo) act(open ? 'tick' : 'undo');
  };
  return (
    <Animated.View
      style={[
        {
          marginHorizontal: 16,
          backgroundColor: p.glass,
          borderTopLeftRadius: first ? 22 : 0,
          borderTopRightRadius: first ? 22 : 0,
          borderBottomLeftRadius: last ? 22 : 0,
          borderBottomRightRadius: last ? 22 : 0,
          overflow: 'hidden',
        },
        collapse,
      ]}
      onLayout={e => {
        rowHeight.value = e.nativeEvent.layout.height;
      }}
    >
      {revealed !== 0 && (
        <View
          style={{
            position: 'absolute',
            top: 0,
            bottom: 0,
            justifyContent: 'center',
            left: revealed > 0 ? 3 : undefined,
            right: revealed < 0 ? 3 : undefined,
          }}
        >
          <Pressable
            accessibilityRole="button"
            style={{
              width: 72,
              height: fontScale >= 1.3 ? 68 : 60,
              borderRadius: 36,
              backgroundColor: p.dark ? '#2a3c4a' : '#cbd2db',
              alignItems: 'center',
              justifyContent: 'center',
            }}
            onPress={() => {
              reveal(0);
              act(revealed > 0 ? 'skip' : 'edit');
            }}
          >
            <Text style={{ fontSize: 14, color: p.ink, fontWeight: '600' }}>{revealed > 0 ? 'Skip' : 'Edit'}</Text>
          </Pressable>
        </View>
      )}
      <GestureDetector gesture={pan}>
        <Animated.View style={[{ backgroundColor: p.glass }, shift]}>
          <Pressable
            onPress={panel}
            accessibilityActions={actions}
            onAccessibilityAction={e => {
              const a = e.nativeEvent.actionName;
              if (a === 'skip') act('skip');
              else move?.(a === 'up' ? -1 : 1);
            }}
            style={{
              minHeight: fontScale >= 1.3 ? 88 : 76,
              paddingLeft: 12,
              paddingRight: 10,
              paddingVertical: 12,
              flexDirection: 'row',
              alignItems: 'center',
              gap: 12,
              borderBottomWidth: last ? 0 : 1,
              borderBottomColor: p.separator,
            }}
          >
            {art != null && <HabitArt asset={art} />}
            <View style={{ flex: 1, gap: 3 }}>
              <Text
                numberOfLines={2}
                style={{
                  fontSize: 16,
                  lineHeight: 21,
                  letterSpacing: -0.25,
                  fontWeight: '600',
                  color: open ? p.ink : p.muted,
                }}
              >
                {name}
              </Text>
              <View style={{ flexDirection: 'row', alignItems: 'center', gap: 3 }}>
                <Text style={{ color: p.muted, fontSize: 13, lineHeight: 18, flexShrink: 1 }} numberOfLines={1}>
                  {[
                    state === 'skipped' || state === 'frozen' ? labels[state] : null,
                    time,
                    nfc ? null : proofLabel(h),
                    nfc ? null : stake,
                  ]
                    .filter(Boolean)
                    .join(' · ')}
                </Text>
                {nfc && (
                  <>
                    <TagGlyph size={15} />
                    <Text style={{ fontSize: 13, fontWeight: '600', color: p.accent }}>Tag</Text>
                    {stake && <Text style={{ color: p.muted }}>· {stake}</Text>}
                  </>
                )}
              </View>
              {below && days > 0 && <Streak days={days} />}
            </View>
            <Animated.View style={[{ flexDirection: 'row', alignItems: 'center', gap: 4 }, fade]}>
              {!below && days > 0 && <Streak days={days} />}
              {busy ? (
                <ActivityIndicator color={p.link} accessibilityLabel={`Saving ${name}`} />
              ) : open || state === 'done' ? (
                <View
                  pointerEvents={enabled || undo ? 'auto' : 'none'}
                  accessibilityLabel={state === 'done' && !undo ? 'Done' : undefined}
                  accessible={state === 'done' && !undo}
                >
                  <PencilTick name={name} done={!open} dark={p.dark} still={still} onPress={tick} />
                </View>
              ) : state !== 'skipped' && state !== 'frozen' ? (
                <Text style={{ color: state === 'settled' ? p.raisedError : p.muted, fontSize: 13, fontWeight: '600' }}>
                  {labels[state]}
                </Text>
              ) : (
                <Text accessibilityLabel={labels[state]} style={{ color: p.link, fontSize: 22 }}>
                  {state === 'frozen' ? '❄' : '–'}
                </Text>
              )}
            </Animated.View>
          </Pressable>
        </Animated.View>
      </GestureDetector>
    </Animated.View>
  );
}
