import type { FlashListRef } from '@shopify/flash-list';
import { requireNativeModule } from 'expo';
import { nativeApplicationVersion, nativeBuildVersion } from 'expo-application';
import { useRouter } from 'expo-router';
import { useCallback, useEffect, useRef, useState } from 'react';
import { AppState, Pressable, Share, Switch, Text, View } from 'react-native';
import type { DashboardController } from './features/dashboard/dashboardController';
import type { Summary } from './features/dashboard/summary';
import type { Row } from './features/dashboard/Today';
import { VisitGreeting } from './features/visit/visitController';
import { computeVisitStreak, plusDays } from './features/visit/visitStreak';
import { measuredHabit, measureOverview } from './measureFixture';
import { usePaper } from './theme';
import { useNavigation, type WispClip } from './ui';

const meter = requireNativeModule<{
  ready(): Promise<void>;
  start(pause: boolean): Promise<void>;
  finish(): Promise<string>;
  stop(): Promise<void>;
}>('Measure');
const clips: WispClip[] = [
  'daydream',
  'butterflyFlight',
  'wave',
  'sway',
  'cheer',
  'sleepy',
  'crawl',
  'lookAround',
  'crawlNap',
  'climb',
  'swing',
  'hangNap',
];

export function useMeasure() {
  const router = useRouter();
  const nav = useNavigation();
  const list = useRef<FlashListRef<Row>>(null);
  const [ticked, setTicked] = useState(false);
  const dashboard = useRef<{ controller: DashboardController; summary: Summary } | null>(null);
  const [greeting] = useState(() => {
    const today = new Date(2026, 10, 9);
    const dates = Array.from({ length: 40 }, (_, i) => plusDays(today, -i));
    return new VisitGreeting(computeVisitStreak(dates, today), false, false, true);
  });
  const [step, setStep] = useState(-1);
  const [report, setReport] = useState('');
  const [pause, setPause] = useState(false);
  const [ready, setReady] = useState(false);
  const timer = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const undo = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const frame = useRef<number | undefined>(undefined);
  const active = useRef<symbol | null>(null);
  const sheetOpen = useRef<symbol | null>(null);
  const tick = useCallback((done: boolean) => {
    setTicked(done);
    dashboard.current?.controller.setFixture(measureOverview(done));
  }, []);
  const closeSheet = useCallback(() => {
    if (!sheetOpen.current) return;
    sheetOpen.current = null;
    router.back();
  }, [router]);
  useEffect(() => {
    function stop() {
      if (!active.current) return;
      active.current = null;
      clearTimeout(timer.current);
      clearTimeout(undo.current);
      if (frame.current !== undefined) cancelAnimationFrame(frame.current);
      void meter.stop();
    }
    const subscription = AppState.addEventListener('change', state => {
      if (state === 'active' || !active.current) return;
      stop();
      closeSheet();
      tick(false);
      setStep(-1);
      setReport('Run interrupted');
    });
    return () => {
      subscription.remove();
      stop();
    };
  }, [closeSheet, tick]);

  const start = async () => {
    if (active.current || !dashboard.current) return;
    const runId = Symbol();
    active.current = runId;
    setReport('');
    tick(false);
    setStep(0);
    list.current?.scrollToOffset({ offset: 0, animated: false });
    await meter.start(pause);
    const origin = performance.now();
    function run(i: number) {
      if (active.current !== runId) return;
      if (i === 46) {
        if (frame.current !== undefined) cancelAnimationFrame(frame.current);
        meter.finish().then(text => {
          if (active.current !== runId) return;
          active.current = null;
          setStep(-1);
          setReport(`Expo ${nativeApplicationVersion} · build ${nativeBuildVersion}\n${text}`);
        });
        return;
      }
      setStep(i);
      let deadline: number;
      if (i < 12) deadline = (i + 1) * 2000;
      else if (i < 16) {
        deadline = 24000 + (i - 11) * 2000;
        const start = deadline - 2000;
        if (frame.current !== undefined) cancelAnimationFrame(frame.current);
        const draw = () => {
          const t = Math.min(1, Math.max(0, (performance.now() - origin - start) / 2000));
          const view = list.current;
          if (view) {
            const content = view.getFirstItemOffset() + view.getChildContainerDimensions().height;
            const extent = Math.max(0, content - view.getWindowSize().height);
            view.scrollToOffset({ offset: extent * (i % 2 === 0 ? t : 1 - t), animated: false });
          }
          if (t < 1 && active.current === runId) frame.current = requestAnimationFrame(draw);
        };
        draw();
      } else if (i < 26) {
        tick(true);
        undo.current = setTimeout(() => tick(false), 600);
        deadline = 32000 + (i - 15) * 800;
      } else {
        if (i % 2 === 0) {
          const sheet = Symbol();
          sheetOpen.current = sheet;
          void nav.open('day', { section: 'top', ...dashboard.current }).then(() => {
            if (sheetOpen.current === sheet) sheetOpen.current = null;
          });
        } else closeSheet();
        deadline = 40000 + Math.floor((i - 26) / 2) * 2000 + (i % 2 === 0 ? 1600 : 2000);
      }
      timer.current = setTimeout(() => run(i + 1), Math.max(0, deadline - (performance.now() - origin)));
    }
    run(0);
  };
  const firstScreen = (controller: DashboardController, summary: Summary) => {
    if (dashboard.current) return;
    dashboard.current = { controller, summary };
    setReady(true);
    void meter.ready();
  };
  return {
    step,
    clip: clips[step],
    tickedId: ticked ? measuredHabit : undefined,
    greeting,
    list,
    ready,
    report,
    pause,
    setPause,
    start,
    firstScreen,
  };
}
export type Measurement = ReturnType<typeof useMeasure>;
export function Controls({ run, still }: { run: Measurement; still: boolean }) {
  const p = usePaper();
  return (
    <View style={{ padding: 20, gap: 14 }}>
      <Pressable
        accessibilityRole="button"
        disabled={!run.ready || still}
        onPress={run.start}
        style={{
          backgroundColor: p.accent,
          borderRadius: 14,
          padding: 12,
          alignItems: 'center',
          opacity: run.ready && !still ? 1 : 0.5,
        }}
      >
        <Text style={{ color: p.dark ? '#132f45' : 'white', fontWeight: '600', fontSize: 16 }}>Measure</Text>
      </Pressable>
      {still && <Text style={{ color: p.ink }}>Turn off Reduce Motion to measure animations.</Text>}
      <View style={{ flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' }}>
        <Text style={{ color: p.ink }}>200 ms test pause</Text>
        <Switch accessibilityLabel="200 ms test pause" value={run.pause} onValueChange={run.setPause} />
      </View>
      {run.report && (
        <>
          <Text selectable style={{ color: p.ink, fontSize: 16 }}>
            {run.report}
          </Text>
          <Pressable accessibilityRole="button" onPress={() => Share.share({ message: run.report })}>
            <Text style={{ color: p.accent, fontSize: 16 }}>Share result</Text>
          </Pressable>
        </>
      )}
    </View>
  );
}
