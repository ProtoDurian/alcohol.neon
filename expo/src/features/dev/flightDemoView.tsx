import { type ComponentRef, useCallback, useEffect, useRef, useState } from 'react';
import { View } from 'react-native';
import { GlassPage, PaperButton, useReducedMotion, useScreenParams } from '../../ui';
import { Flight } from '../dashboard/Celebration';
import { TodayTop } from '../dashboard/TodayTop';
import type { TodayPlan } from '../dashboard/todayPlan';
import { VisitGreeting } from '../visit/visitController';
import { computeVisitStreak, dateOnly, plusDays } from '../visit/visitStreak';

// Today's sign plays its landing once per date, so each run gets a made-up one.
let runs = 0;
function demoGreeting(landing: boolean) {
  const today = plusDays(dateOnly(new Date()), -365 * ++runs);
  const week = Array.from({ length: 7 }, (_, i) => plusDays(today, i - 6));
  return new VisitGreeting(computeVisitStreak(week, today), false, false, !landing);
}
const plan = { items: [], todo: [], done: [], next: null, scheduled: 5 } as unknown as TodayPlan;
const nothing = () => {};

/**
 * The dev menu's flight demos: the daily landing on Today's "Day N" sign, or
 * the perfect-week flight. A made-up 7-day streak; nothing is saved.
 */
export function FlightDemoView() {
  const { landing = false } = useScreenParams<{ landing?: boolean }>();
  const still = useReducedMotion();
  const [run, setRun] = useState(() => ({ key: 0, greeting: demoGreeting(landing) }));
  const [flight, setFlight] = useState<{ x: number; y: number }>();
  const target = useRef<ComponentRef<typeof View> | null>(null);
  const timers = useRef<ReturnType<typeof setTimeout>[]>([]);
  const frame = useRef<number | undefined>(undefined);
  const flightId = useRef(0);
  const stop = useCallback(() => {
    flightId.current++;
    for (const timer of timers.current) clearTimeout(timer);
    timers.current = [];
    if (frame.current !== undefined) cancelAnimationFrame(frame.current);
    frame.current = undefined;
    setFlight(undefined);
  }, []);
  // The butterfly leaves on the first frame the sign has a size, and is
  // removed when the 1300 ms flight ends.
  const fly = useCallback(() => {
    stop();
    if (landing || still) return;
    const id = flightId.current;
    const measure = (attempt: number) => {
      frame.current = undefined;
      target.current?.measureInWindow((x, y, w, h) => {
        if (flightId.current !== id) return;
        if (!w || !h) {
          if (attempt < 8) frame.current = requestAnimationFrame(() => measure(attempt + 1));
          return;
        }
        setFlight({ x: x + w / 2, y: y + h / 2 });
        timers.current = [setTimeout(() => setFlight(undefined), 1300)];
      });
    };
    frame.current = requestAnimationFrame(() => measure(0));
  }, [landing, still, stop]);
  useEffect(() => {
    fly();
    return stop;
  }, [fly, stop]);
  return (
    <View style={{ flex: 1 }}>
      <GlassPage title={landing ? 'Streak landing' : 'Butterfly flight'}>
        <TodayTop
          key={run.key}
          plan={plan}
          greeting={run.greeting}
          friends={null}
          dim={false}
          still={still}
          empty={false}
          party={false}
          visit={nothing}
          day={nothing}
          add={nothing}
          addLabel="Add habit"
          unread={0}
          measure={nothing}
          takeoff={view => {
            target.current = view;
          }}
        />
        <View style={{ marginTop: 24 }}>
          <PaperButton
            label="Play again"
            onPressed={() => {
              setRun(old => ({ key: old.key + 1, greeting: demoGreeting(landing) }));
              fly();
            }}
          />
        </View>
      </GlassPage>
      {flight && <Flight {...flight} />}
    </View>
  );
}
