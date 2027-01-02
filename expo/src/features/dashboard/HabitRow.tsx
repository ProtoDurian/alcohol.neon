import { ImpactFeedbackStyle, impactAsync, selectionAsync } from 'expo-haptics';
import { memo, useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react';
import { Text, useWindowDimensions, View } from 'react-native';
import { GestureDetector, Pressable, useCompetingGestures, usePanGesture } from 'react-native-gesture-handler';
import Animated, {
  cancelAnimation,
  Easing,
  useAnimatedReaction,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import Svg, { Defs, LinearGradient, Rect, Stop } from 'react-native-svg';
import { scheduleOnRN } from 'react-native-worklets';
import { useFeatures } from '../../session/hooks';
import { usePaper } from '../../theme';
import { GlassTextButton, HabitArt, habitArt, PaperButton, PencilTick, useSheets } from '../../ui';
import { useSheetInk } from '../../ui/DaySheet';
import { shownPicture } from '../habit/habitPicture';
import { Icon } from '../profile/icons';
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
  onDragChange?: (active: boolean) => void;
  minStep?: number;
  maxStep?: number;
};
const easeInOut = Easing.bezierFn(0.42, 0, 0.58, 1);
const easeOut = Easing.bezierFn(0, 0, 0.58, 1);
const swipeCurve = Easing.bezierFn(0.22, 1, 0.36, 1);

function settle(from: number, target: number, speed: number, still: boolean) {
  'worklet';
  const distance = Math.abs(target - from);
  if (still || distance < 0.1) return target;
  const k = Math.min(1, Math.max(0, distance / 84 - Math.abs(speed) / 3000));
  return withTiming(target, { duration: 100 + 70 * k, easing: swipeCurve });
}

function stretch(x: number, dx: number) {
  'worklet';
  const next = x + dx;
  if (Math.abs(next) <= 84 || Math.sign(next) !== Math.sign(dx)) return next;
  const from = Math.max(84, Math.abs(x));
  return Math.sign(next) * Math.min(90, from + 0.18 * (Math.abs(next) - from));
}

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
      <Icon name="fireRound" size={16} color={p.flame} />
      <Text style={{ fontSize: 14, fontWeight: '600', color: p.ink, fontVariant: ['tabular-nums'] }}>{days}</Text>
    </View>
  );
}
export function HabitRow(props: Props) {
  const { habit } = props.item;
  const latest = useRef(props);
  useLayoutEffect(() => {
    latest.current = props;
  }, [props]);
  const reveal = useCallback((side: number) => latest.current.reveal(side), []);
  const act = useCallback((action: Action) => latest.current.act(action), []);
  const move = useCallback((steps: number) => latest.current.move?.(steps), []);
  // FlashList recycles cells. Each habit needs its own handlers and animation state.
  return (
    <HabitContent key={habit.id ?? habit.name ?? ''} {...props} reveal={reveal} act={act} move={props.move && move} />
  );
}

// The plan creates fresh items on every pass. The row only reads the habit and
// its state, and the handlers above always use the latest order and actions.
const HabitContent = memo(RowBody, sameRow);
function RowBody({
  item,
  busy,
  undo,
  still,
  revealed,
  reveal,
  act,
  move,
  first,
  last,
  leaving,
  onDragChange,
  minStep = -Infinity,
  maxStep = Infinity,
}: Props) {
  const p = usePaper(),
    sheet = useSheetInk(),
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
  const x = useSharedValue(revealed * 84);
  const target = useSharedValue(revealed * 84);
  const swiping = useSharedValue(false);
  const downX = useSharedValue(0);
  const fold = useSharedValue(1);
  const opacity = useSharedValue(1);
  const rowHeight = useSharedValue(76);
  const drag = useSharedValue(0);
  const lift = useSharedValue(0);
  const slot = useSharedValue(0);
  const dropFrom = useSharedValue(0);
  const dropTo = useSharedValue(0);
  const dropStart = useSharedValue(0);
  const dark = p.dark;
  const latest = useRef<{
    reveal: Props['reveal'];
    move: Props['move'];
    enabled: boolean;
    onDragChange: Props['onDragChange'];
  } | null>(null);
  useLayoutEffect(() => {
    latest.current = { reveal, move, enabled, onDragChange };
    return () => {
      latest.current = null;
    };
  }, [reveal, move, enabled, onDragChange]);
  useAnimatedReaction(
    () => ({ side: enabled ? revealed : 0, enabled, still }),
    (current, previous) => {
      const to = current.side * 84;
      if (!current.enabled) {
        swiping.value = false;
        target.value = 0;
        x.value = 0;
      } else if (!swiping.value && (to !== target.value || (previous && current.still !== previous.still))) {
        target.value = to;
        x.value = settle(x.value, to, 0, current.still);
      }
    },
  );
  useEffect(() => {
    const end = leaving ? 0 : 1;
    fold.value = still ? end : withTiming(end, { duration: 220, easing: easeInOut });
    opacity.value = still ? end : withTiming(end, { duration: 220, easing: Easing.linear });
  }, [leaving, still, fold, opacity]);
  const collapse = useAnimatedStyle(() => ({
    height: fold.value === 1 ? undefined : rowHeight.value * fold.value,
    opacity: opacity.value,
    overflow: fold.value < 1 ? 'hidden' : 'visible',
  }));
  const raised = useAnimatedStyle(() => {
    const progress = easeOut(lift.value);
    const y =
      dropStart.value > 0 ? dropTo.value + ((dropFrom.value - dropTo.value) * progress) / dropStart.value : drag.value;
    return {
      transform: [{ translateY: y }, { scale: still ? 1 : 1 + 0.03 * progress }],
      shadowColor: '#000',
      shadowOffset: { width: 0, height: 2 },
      shadowOpacity: still ? 0 : 0.25 * progress,
      shadowRadius: 6,
      elevation: still ? 0 : 6 * progress,
      zIndex: lift.value > 0 ? 1 : 0,
    };
  });
  const shift = useAnimatedStyle(() => {
    const amount = Math.min(1, Math.abs(x.value) / 22);
    const left = x.value > 0 ? 24 * amount : 0;
    const right = x.value < 0 ? 24 * amount : 0;
    return {
      transform: [{ translateX: x.value }],
      // At rest the card below shows; a moved row is a paper of its own, 6 wider on each side.
      backgroundColor: x.value === 0 ? 'transparent' : dark ? '#27292b' : '#ffffff',
      borderTopLeftRadius: left,
      borderBottomLeftRadius: left,
      borderTopRightRadius: right,
      borderBottomRightRadius: right,
      shadowColor: '#000',
      shadowOffset: { width: 0, height: 1 },
      shadowRadius: 2.6,
      shadowOpacity: still ? 0 : (dark ? 0.68 : 0.19) * amount,
      elevation: still ? 0 : 3 * amount,
    };
  });
  const trail = useAnimatedStyle(() => ({ transform: [{ translateX: Math.max(0, -0.24 * x.value) }] }));
  const mask = useAnimatedStyle(() => ({
    opacity: Number(x.value > 8),
    transform: [{ translateX: 92 - x.value }],
  }));
  const fade = useAnimatedStyle(() => ({ opacity: Math.max(0, Math.min(1, (48 - Math.abs(x.value)) / 40)) }));
  const pill = useAnimatedStyle(() => ({
    transform: [{ scaleX: still ? 1 : 0.55 + 0.45 * Math.min(1, Math.abs(x.value) / 84) }],
  }));
  const skip = useAnimatedStyle(() => ({ opacity: Number(x.value > 0) }));
  const edit = useAnimatedStyle(() => ({ opacity: Number(x.value < 0) }));
  const label = useAnimatedStyle(() => ({
    opacity: still ? 1 : Math.max(0, Math.min(1, (Math.abs(x.value) - 18) / 42)),
  }));
  const [ready, setReady] = useState(0);
  useAnimatedReaction(
    () => (swiping.value || Math.abs(x.value) !== 84 || x.value !== target.value ? 0 : Math.sign(x.value)),
    (side, previous) => {
      if (side !== previous) scheduleOnRN(setReady, side);
    },
  );
  function showSide(side: number) {
    const current = latest.current;
    if (current?.enabled) current.reveal(side);
  }
  function beginDrag() {
    latest.current?.onDragChange?.(true);
    void impactAsync(ImpactFeedbackStyle.Medium);
  }
  function dropHaptic() {
    if (latest.current?.onDragChange) void impactAsync(ImpactFeedbackStyle.Light);
  }
  function finishDrag(steps: number, canceled: boolean) {
    latest.current?.onDragChange?.(false);
    if (canceled) return;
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
      cancelAnimation(x);
      swiping.value = true;
      x.value = stretch(x.value, event.absoluteX - downX.value);
      downX.value = event.absoluteX;
      if (!revealed) scheduleOnRN(showSide, 0);
    },
    onUpdate: event => {
      'worklet';
      if (!swiping.value) return;
      x.value = stretch(x.value, event.absoluteX - downX.value);
      downX.value = event.absoluteX;
    },
    onDeactivate: event => {
      'worklet';
      if (!swiping.value) return;
      const side = Math.abs(x.value) > 32 ? Math.sign(x.value) : 0;
      target.value = side * 84;
      x.value = settle(x.value, target.value, event.canceled ? 0 : event.velocityX, still);
      swiping.value = false;
      scheduleOnRN(showSide, side);
    },
  });
  const hold = usePanGesture({
    enabled: !!move,
    maxPointers: 1,
    activateAfterLongPress: 500,
    onActivate: () => {
      'worklet';
      slot.value = 0;
      dropStart.value = 0;
      lift.value = still ? 1 : withTiming(1, { duration: 250, easing: Easing.linear });
      scheduleOnRN(beginDrag);
    },
    onUpdate: event => {
      'worklet';
      drag.value = event.translationY;
      const next = Math.min(maxStep, Math.max(minStep, Math.round(drag.value / rowHeight.value)));
      if (slot.value !== next) {
        slot.value = next;
        scheduleOnRN(selectionAsync);
      }
    },
    onDeactivate: event => {
      'worklet';
      const steps = event.canceled ? 0 : slot.value;
      if (!event.canceled) scheduleOnRN(dropHaptic);
      if (still || event.canceled || lift.value === 0) {
        lift.value = 0;
        drag.value = 0;
        scheduleOnRN(finishDrag, steps, event.canceled);
        return;
      }
      dropFrom.value = drag.value;
      dropTo.value = steps * rowHeight.value;
      dropStart.value = easeOut(lift.value);
      lift.value = withTiming(0, { duration: 250 * lift.value, easing: Easing.linear }, finished => {
        if (finished) {
          drag.value = 0;
          dropStart.value = 0;
          scheduleOnRN(finishDrag, steps, false);
        }
      });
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
      <View style={{ padding: 18, paddingTop: 4, gap: 16 }}>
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
  const tick = useCallback(() => {
    if (revealed) reveal(0);
    else if (enabled || undo) act(open ? 'tick' : 'undo');
  }, [revealed, reveal, enabled, undo, act, open]);
  return (
    <Animated.View style={[{ marginHorizontal: 10 }, collapse, raised]}>
      <View
        onLayout={e => {
          rowHeight.value = e.nativeEvent.layout.height;
        }}
      >
        <View
          pointerEvents="none"
          style={{
            position: 'absolute',
            top: 0,
            bottom: 0,
            left: 6,
            right: 6,
            backgroundColor: p.glass,
            borderTopLeftRadius: first ? 22 : 0,
            borderTopRightRadius: first ? 22 : 0,
            borderBottomLeftRadius: last ? 22 : 0,
            borderBottomRightRadius: last ? 22 : 0,
            boxShadow: last ? sheet.card : undefined,
          }}
        >
          {!first && <View style={{ height: 1, marginLeft: 12, marginRight: 10, backgroundColor: p.separator }} />}
        </View>
        {([1, -1] as const).map(side => (
          <Animated.View
            key={side}
            pointerEvents={ready === side && revealed === side ? 'auto' : 'none'}
            style={[
              side > 0 ? skip : edit,
              {
                position: 'absolute',
                top: 4,
                bottom: 4,
                width: 84,
                left: side > 0 ? 0 : undefined,
                right: side < 0 ? 0 : undefined,
              },
            ]}
          >
            <Pressable
              importantForAccessibility={ready === side && revealed === side ? 'auto' : 'no-hide-descendants'}
              accessibilityRole="button"
              accessibilityLabel={side > 0 ? 'Skip' : 'Edit'}
              disabled={ready !== side || revealed !== side}
              style={{ flex: 1, justifyContent: 'center', alignItems: 'center' }}
              onPress={() => {
                reveal(0);
                act(side > 0 ? 'skip' : 'edit');
              }}
            >
              <Animated.View
                style={[
                  {
                    position: 'absolute',
                    width: 72,
                    height: fontScale >= 1.3 ? 68 : 60,
                    left: side > 0 ? 3 : undefined,
                    right: side < 0 ? 3 : undefined,
                    transformOrigin: side > 0 ? 'left center' : 'right center',
                    borderRadius: 36,
                    backgroundColor: p.dark ? '#2a3c4a' : '#cbd2db',
                  },
                  pill,
                ]}
              />
              <Animated.Text
                style={[{ fontSize: 15, color: p.accent, fontWeight: '600', marginLeft: -6 * side }, label]}
              >
                {side > 0 ? 'Skip' : 'Edit'}
              </Animated.Text>
            </Pressable>
          </Animated.View>
        ))}
        <GestureDetector gesture={pan}>
          <Animated.View style={shift}>
            <Animated.View style={trail}>
              <Pressable
                onPress={panel}
                accessibilityActions={actions}
                onAccessibilityAction={e => {
                  const a = e.nativeEvent.actionName;
                  if (a === 'skip') act('skip');
                  else {
                    const steps = a === 'up' ? -1 : 1;
                    if (steps >= minStep && steps <= maxStep) {
                      move?.(steps);
                      dropHaptic();
                    }
                  }
                }}
                style={{
                  minHeight: fontScale >= 1.3 ? 88 : 76,
                  paddingLeft: 18,
                  paddingRight: 16,
                  paddingVertical: 12,
                  flexDirection: 'row',
                  alignItems: 'center',
                  gap: 12,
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
                  {below && days > 0 && (
                    <Animated.View style={fade}>
                      <Streak days={days} />
                    </Animated.View>
                  )}
                </View>
                <Animated.View style={[{ flexDirection: 'row', alignItems: 'center', gap: 4 }, fade]}>
                  {!below && days > 0 && <Streak days={days} />}
                  {open || state === 'done' ? (
                    // Kept as a view of its own: when it comes and goes, Android moves the ring and empties its canvas.
                    <View
                      collapsable={false}
                      pointerEvents={enabled || undo || busy ? 'auto' : 'none'}
                      accessibilityLabel={state === 'done' && !undo ? 'Done' : undefined}
                      accessible={state === 'done' && !undo}
                    >
                      <PencilTick
                        id={h.id}
                        busy={busy}
                        name={name}
                        done={!open}
                        dark={p.dark}
                        still={still}
                        onPress={tick}
                      />
                    </View>
                  ) : state !== 'skipped' && state !== 'frozen' ? (
                    <Text
                      style={{
                        color: state === 'settled' ? p.raisedError : p.muted,
                        fontSize: 13,
                        fontWeight: '600',
                      }}
                    >
                      {labels[state]}
                    </Text>
                  ) : (
                    <Text accessibilityLabel={labels[state]} style={{ color: p.link, fontSize: 22 }}>
                      {state === 'frozen' ? '❄' : '–'}
                    </Text>
                  )}
                </Animated.View>
              </Pressable>
              {below && (
                <Animated.View
                  pointerEvents="none"
                  style={[{ position: 'absolute', right: 0, top: 0, bottom: 0, width: 100 }, mask]}
                >
                  <Svg width={100} height="100%">
                    <Defs>
                      <LinearGradient id="skipFade" x1="0" x2="16" y1="0" y2="0" gradientUnits="userSpaceOnUse">
                        <Stop offset="0" stopColor={p.glass} stopOpacity={0} />
                        <Stop offset="1" stopColor={p.glass} />
                      </LinearGradient>
                    </Defs>
                    <Rect width={100} height="100%" fill="url(#skipFade)" />
                  </Svg>
                </Animated.View>
              )}
            </Animated.View>
          </Animated.View>
        </GestureDetector>
      </View>
    </Animated.View>
  );
}

function sameRow(a: Props, b: Props) {
  return (
    a.item.habit === b.item.habit &&
    a.item.state === b.item.state &&
    a.busy === b.busy &&
    a.undo === b.undo &&
    a.still === b.still &&
    a.revealed === b.revealed &&
    a.move === b.move &&
    a.first === b.first &&
    a.last === b.last &&
    a.leaving === b.leaving &&
    a.onDragChange === b.onDragChange &&
    a.minStep === b.minStep &&
    a.maxStep === b.maxStep
  );
}
