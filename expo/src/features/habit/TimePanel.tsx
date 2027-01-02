import { useState } from 'react';
import { type ScrollView, Text, View } from 'react-native';
import Animated, {
  cancelAnimation,
  Easing,
  scrollTo,
  useAnimatedReaction,
  useAnimatedRef,
  useAnimatedScrollHandler,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { scheduleOnRN } from 'react-native-worklets';
import { usePaper } from '../../theme';
import {
  GlassButton,
  GlassFooter,
  GlassRow,
  GlassSwitch,
  GlassTextButton,
  Pressable,
  useReducedMotion,
} from '../../ui';
import { clock, type HabitDraft, offsetLabel, offsetsFor } from './habitDraft';
import { usePanelClose } from './PanelHost';

function Wheel({
  label,
  values,
  index,
  change,
}: {
  label: string;
  values: string[];
  index: number;
  change: (i: number) => void;
}) {
  const p = usePaper();
  const still = useReducedMotion();
  const ref = useAnimatedRef<ScrollView>();
  const offset = useSharedValue(index * 48);
  const destination = useSharedValue(index * 48);
  const onScroll = useAnimatedScrollHandler({
    onBeginDrag: () => cancelAnimation(destination),
    onScroll: event => {
      const y = event.contentOffset.y;
      const prev = Math.round(offset.value / 48);
      offset.value = y;
      const next = Math.min(values.length - 1, Math.max(0, Math.round(y / 48)));
      if (prev !== next) scheduleOnRN(change, next);
    },
  });
  useAnimatedReaction(
    () => destination.value,
    (y, previous) => {
      if (previous !== null && y !== previous) scrollTo(ref, 0, y, false);
    },
  );
  function move(i: number) {
    const next = Math.max(0, Math.min(values.length - 1, i));
    destination.value = offset.value;
    destination.value = withTiming(next * 48, { duration: still ? 0 : 200, easing: Easing.bezier(0, 0, 0.58, 1) });
  }
  return (
    <View
      style={{ flex: 1 }}
      accessible
      accessibilityRole="adjustable"
      accessibilityLabel={label}
      accessibilityValue={{ text: values[index] }}
      accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }]}
      onAccessibilityAction={e => move(index + (e.nativeEvent.actionName === 'increment' ? 1 : -1))}
    >
      <Animated.ScrollView
        ref={ref}
        showsVerticalScrollIndicator={false}
        snapToInterval={48}
        decelerationRate="fast"
        nestedScrollEnabled
        contentContainerStyle={{ paddingVertical: 96 }}
        onLayout={() => ref.current?.scrollTo({ y: index * 48, animated: false })}
        onScroll={onScroll}
        scrollEventThrottle={16}
      >
        {values.map((value, i) => (
          <Pressable key={value} style={{ height: 48, justifyContent: 'center' }} onTap={() => move(i)}>
            <Text
              style={{
                fontSize: values.length < 6 ? 20 : 25,
                fontWeight: index === i ? '600' : '400',
                color: index === i ? p.accent : p.muted,
                textAlign: 'center',
              }}
            >
              {value}
            </Text>
          </Pressable>
        ))}
      </Animated.ScrollView>
    </View>
  );
}
function ClockWheels({ time, change }: { time: number; change: (time: number) => void }) {
  const h24 = !new Intl.DateTimeFormat(undefined, { hour: 'numeric' }).resolvedOptions().hour12;
  const hour = Math.floor(time / 60);
  const minute = time % 60;
  const pad = (n: number) => String(n).padStart(2, '0');
  return (
    <>
      <Wheel
        label="Hour"
        values={Array.from({ length: h24 ? 24 : 12 }, (_, i) => (h24 ? pad(i) : String(i + 1)))}
        index={h24 ? hour : (hour + 11) % 12}
        change={i => change((h24 ? i : ((i + 1) % 12) + (hour >= 12 ? 12 : 0)) * 60 + minute)}
      />
      <Wheel
        label="Minute"
        values={Array.from({ length: 60 }, (_, i) => pad(i))}
        index={minute}
        change={i => change(hour * 60 + i)}
      />
      {!h24 && (
        <Wheel
          label="AM or PM"
          values={['AM', 'PM']}
          index={hour >= 12 ? 1 : 0}
          change={i => change(((hour % 12) + i * 12) * 60 + minute)}
        />
      )}
    </>
  );
}
export function TimePanel({
  draft,
  reminder,
  done,
}: {
  draft: HabitDraft;
  reminder: boolean;
  done: (time: number | null, lead: number | null) => void;
}) {
  const close = usePanelClose();
  const p = usePaper();
  const [on, setOn] = useState(!reminder || draft.reminder !== null);
  const [time, setTime] = useState((reminder ? draft.reminder : null) ?? draft.habitTime ?? 420);
  const [lead, setLead] = useState(draft.reminderOffset ?? 0);
  const habit = reminder ? draft.habitTime : null;
  const offsets = habit === null ? [] : offsetsFor(habit);
  const summary = habit === null ? clock(time) : `Reminder at ${clock(habit - lead)}`;
  function finish(value: number | null, offset: number | null) {
    close();
    done(value, offset);
  }
  return (
    <View style={{ padding: 16, paddingTop: 0, gap: 10 }}>
      <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' }}>
        <Text style={{ color: p.ink, fontSize: 20, fontWeight: '700' }}>
          {reminder ? 'Reminder time' : 'Habit time'}
        </Text>
        <GlassTextButton label="Cancel" onPressed={close} scale={0.97} />
      </View>
      {reminder && (
        <GlassRow title="Remind me" value={on ? 'On' : 'Off'} trailing={<GlassSwitch value={on} onChanged={setOn} />} />
      )}
      {on ? (
        <>
          <View style={{ height: 240, flexDirection: 'row' }}>
            <View
              pointerEvents="none"
              style={{
                position: 'absolute',
                top: 96,
                height: 48,
                width: '100%',
                backgroundColor: p.highlight,
                borderRadius: 12,
              }}
            />
            {habit === null ? (
              <ClockWheels time={time} change={setTime} />
            ) : (
              <Wheel
                label="Minutes before"
                values={offsets.map(offsetLabel)}
                index={offsets.indexOf(lead)}
                change={i => setLead(offsets[i])}
              />
            )}
          </View>
          <Text style={{ fontSize: 20, color: p.ink, textAlign: 'center' }}>{summary}</Text>
          {reminder ? (
            <GlassFooter
              text={
                habit === null
                  ? 'Anytime has no start time. Pick a fixed reminder.'
                  : 'Follows your habit time. Only same-day reminders are shown.'
              }
            />
          ) : (
            draft.reminderOffset !== null && <GlassFooter text="Anytime turns off the lead reminder." />
          )}
        </>
      ) : (
        <GlassFooter text="No reminder will be sent." />
      )}
      <View style={{ flexDirection: 'row', justifyContent: 'space-around' }}>
        {!reminder && <GlassTextButton label="Anytime" onPressed={() => finish(null, null)} scale={0.97} />}
        <GlassButton
          label="Done"
          onPressed={() =>
            finish(on ? (habit === null ? time : habit - lead) : null, on && habit !== null ? lead : null)
          }
        />
      </View>
    </View>
  );
}
