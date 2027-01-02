import { requireNativeModule } from 'expo';
import { type ComponentRef, type RefObject, useEffect, useRef, useState } from 'react';
import { AppState, Pressable, type ScrollView, Share, Switch, Text, View } from 'react-native';
import { Paper, usePaper } from './ui/paper';
import { Puppet } from './ui/Wisp';

const meter = requireNativeModule<{
  ready(): Promise<void>;
  start(pause: boolean): Promise<void>;
  finish(): Promise<string>;
  stop(): Promise<void>;
}>('Measure');
const clips = [
  { pose: 'sitting', clip: 'dream' },
  { pose: 'sitting', clip: 'flight' },
  { pose: 'sitting', clip: 'wave' },
  { pose: 'sitting', clip: 'sway' },
  { pose: 'sitting', clip: 'cheer' },
  { pose: 'sitting', clip: 'sleepy' },
  { pose: 'crawling', clip: 'crawl' },
  { pose: 'crawling', clip: 'rest' },
  { pose: 'crawling', clip: 'nap' },
  { pose: 'hanging', clip: 'climb' },
  { pose: 'hanging', clip: 'swing' },
  { pose: 'hanging', clip: 'nap' },
] as const;

type Actions = {
  scroll: RefObject<ComponentRef<typeof ScrollView> | null>;
  extent: RefObject<number>;
  reset: () => void;
  tick: (done: boolean) => void;
  sheet: (open: boolean) => void;
};
export function useMeasure(actions: Actions) {
  const [step, setStep] = useState(-1);
  const [report, setReport] = useState('');
  const [pause, setPause] = useState(false);
  const timer = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const frame = useRef<number | undefined>(undefined);
  const active = useRef(false);
  const ready = useRef(false);
  const close = useRef(actions.sheet);
  useEffect(() => {
    const subscription = AppState.addEventListener('change', state => {
      if (state === 'active' || !active.current) return;
      active.current = false;
      clearTimeout(timer.current);
      if (frame.current !== undefined) cancelAnimationFrame(frame.current);
      meter.stop();
      close.current(false);
      setStep(-1);
      setReport('Run interrupted');
    });
    return () => {
      subscription.remove();
      clearTimeout(timer.current);
      if (frame.current !== undefined) cancelAnimationFrame(frame.current);
      if (active.current) meter.stop();
      active.current = false;
    };
  }, []);
  const start = async () => {
    if (active.current) return;
    active.current = true;
    setReport('');
    actions.reset();
    actions.scroll.current?.scrollTo({ y: 0, animated: false });
    await meter.start(pause);
    const origin = performance.now();
    function run(i: number) {
      if (!active.current) return;
      if (i === 46) {
        if (frame.current !== undefined) cancelAnimationFrame(frame.current);
        meter.finish().then(text => {
          active.current = false;
          setStep(-1);
          setReport(text);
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
          actions.scroll.current?.scrollTo({
            y: actions.extent.current * (i % 2 === 0 ? t : 1 - t),
            animated: false,
          });
          if (t < 1 && active.current) frame.current = requestAnimationFrame(draw);
        };
        draw();
      } else if (i < 26) {
        actions.tick(true);
        setTimeout(() => {
          if (active.current) actions.tick(false);
        }, 600);
        deadline = 32000 + (i - 15) * 800;
      } else {
        actions.sheet(i % 2 === 0);
        deadline = 40000 + Math.floor((i - 26) / 2) * 2000 + (i % 2 === 0 ? 1600 : 2000);
      }
      timer.current = setTimeout(() => run(i + 1), Math.max(0, deadline - (performance.now() - origin)));
    }
    run(0);
  };
  const firstScreen = () => {
    if (!ready.current) {
      ready.current = true;
      meter.ready();
    }
  };
  return { step, report, pause, setPause, start, firstScreen };
}
type Run = ReturnType<typeof useMeasure>;
export function Controls({ run, timings }: { run: Run; timings: string[] }) {
  const p = usePaper();
  return (
    <View style={{ padding: 20, gap: 14 }}>
      <Pressable
        accessibilityRole="button"
        onPress={run.start}
        style={{ backgroundColor: p.accent, borderRadius: 14, padding: 12, alignItems: 'center' }}
      >
        <Text style={{ color: p.dark ? '#132f45' : 'white', fontWeight: '600', fontSize: 16 }}>Measure</Text>
      </Pressable>
      <View style={{ flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' }}>
        <Text style={{ color: p.ink }}>200 ms test pause</Text>
        <Switch accessibilityLabel="200 ms test pause" value={run.pause} onValueChange={run.setPause} />
      </View>
      {timings.length > 0 && (
        <Text selectable style={{ color: p.ink }}>
          Sign-in times{'\n'}
          {timings.join('\n')}
        </Text>
      )}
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
export function Gallery({ step, still }: { step: number; still: boolean }) {
  return (
    <View style={{ position: 'absolute', inset: 0, alignItems: 'center', justifyContent: 'center' }}>
      <Paper />
      <Puppet {...clips[step]} width={284} still={still} />
    </View>
  );
}
