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
  const stop = useCallback(() => {
    for (const timer of timers.current) clearTimeout(timer);
    setFlight(undefined);
  }, []);
  // The butterfly leaves once the sign is on screen.
  const fly = useCallback(() => {
    stop();
    if (landing || still) return;
    timers.current = [
      setTimeout(() => {
        target.current?.measureInWindow((x, y, w, h) => setFlight({ x: x + w / 2, y: y + h / 2 }));
      }, 100),
      setTimeout(() => setFlight(undefined), 1400),
    ];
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
          addLabel="Add a habit"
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
