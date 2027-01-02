import { createContext, type ReactNode, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { Image, Modal, Pressable, StyleSheet, Text, View } from 'react-native';
import { GestureDetector, GestureHandlerRootView, usePanGesture } from 'react-native-gesture-handler';
import Animated, {
  cancelAnimation,
  Easing,
  type SharedValue,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { SafeAreaView, useSafeAreaInsets } from 'react-native-safe-area-context';
import { scheduleOnRN } from 'react-native-worklets';
import { type ErrorScenario, ErrorWords } from '../core/errorWords';
import { Problem } from '../core/problem';
import { textTheme, usePaper } from '../theme';
import { wispPicture } from './art';
import { confirm } from './confirm';
import { GlassTextButton } from './controls';
import { ErrorCard, errorWords, noteProblem } from './error';
import { MotionEnabled, useForeground, useReducedMotion } from './motion';
import type { Sheets, Tap } from './types';

type Layer = {
  id: number;
  child: ReactNode;
  settle: (value: unknown) => void;
  modal?: boolean;
  radius?: number;
  darkHandle?: boolean;
  dismissible?: boolean;
  exiting?: boolean;
};
type Toast = { face?: number; text: string; action?: Tap; actionLabel?: string };
type ActiveToast = Toast & { id: number; duration: number; exiting?: boolean };
const ModalClose = createContext<Tap | null>(null);
export const useModalClose = () => useContext(ModalClose);
const Context = createContext<Sheets | null>(null);
export function useSheets() {
  const sheets = useContext(Context);
  if (!sheets) throw new Error('Sheets need a SheetHost');
  return sheets;
}
const sheetCurve = Easing.bezierFn(0, 0, 0.2, 1);
const scrimCurve = Easing.bezierFn(0.25, 0.1, 0.25, 1);

function Surface({ layer, toast, remove }: { layer: Layer; toast: ReactNode; remove: (id: number) => void }) {
  const p = usePaper();
  const { bottom } = useSafeAreaInsets();
  const { dismissible = true, modal, child, radius = 28, darkHandle, exiting, id } = layer;
  const sheets = useSheets();
  const close = useCallback(() => sheets.close(), [sheets]);
  const still = useReducedMotion();
  const height = useSharedValue(0);
  const progress = useSharedValue(0);
  const split = useSharedValue(0);
  const start = useSharedValue(0);
  useEffect(() => {
    if (modal) return;
    if (exiting) {
      progress.value = withTiming(0, { duration: still ? 0 : 200, easing: Easing.linear }, finished => {
        if (finished) scheduleOnRN(remove, id);
      });
    } else {
      progress.value = withTiming(1, { duration: still ? 0 : 250, easing: Easing.linear });
    }
  }, [exiting, id, modal, progress, remove, still]);
  const drag = usePanGesture({
    enabled: dismissible && !modal && !exiting,
    activeOffsetY: 6,
    onActivate: () => {
      'worklet';
      cancelAnimation(progress);
      start.value = progress.value;
      split.value = 1;
    },
    onUpdate: event => {
      'worklet';
      progress.value = Math.max(0, Math.min(1, start.value - event.translationY / Math.max(1, height.value)));
    },
    onDeactivate: event => {
      'worklet';
      if (exiting) return;
      // Flutter's Split keeps the dragged portion linear and eases the rest.
      split.value = progress.value;
      if (!event.canceled && (progress.value < 0.5 || event.velocityY > 700)) {
        scheduleOnRN(close);
      } else {
        progress.value = withTiming(1, {
          duration: still ? 0 : 250 * (1 - progress.value),
          easing: Easing.linear,
        });
      }
    },
  });
  const shift = useAnimatedStyle(() => {
    const t = progress.value;
    const point = split.value;
    const visible = t <= point ? t : point + (1 - point) * sheetCurve((t - point) / (1 - point));
    return {
      opacity: height.value > 0 ? 1 : 0,
      transform: [{ translateY: height.value * (1 - visible) }],
    };
  });
  const scrim = useAnimatedStyle(() => ({ opacity: scrimCurve(progress.value) }));
  return (
    <Modal
      transparent={!modal}
      visible
      animationType={modal && !still ? 'slide' : 'none'}
      onRequestClose={() => {
        if (dismissible) close();
      }}
    >
      <GestureHandlerRootView pointerEvents={exiting ? 'none' : 'auto'} style={{ flex: 1 }}>
        {modal ? (
          <ModalClose.Provider value={close}>
            <View style={{ flex: 1, backgroundColor: p.background }}>{child}</View>
          </ModalClose.Provider>
        ) : (
          <View style={{ flex: 1, justifyContent: 'flex-end' }}>
            <Animated.View
              pointerEvents="none"
              style={[StyleSheet.absoluteFill, { backgroundColor: '#0000008a' }, scrim]}
            />
            <Pressable
              accessibilityLabel="Close"
              disabled={!dismissible}
              onPress={close}
              style={StyleSheet.absoluteFill}
            />
            <Animated.View
              onLayout={event => {
                height.value = event.nativeEvent.layout.height;
              }}
              style={[
                {
                  maxHeight: '94%',
                  borderTopLeftRadius: radius,
                  borderTopRightRadius: radius,
                  backgroundColor: p.glass,
                  paddingBottom: bottom,
                },
                shift,
              ]}
            >
              {dismissible && (
                <GestureDetector gesture={drag}>
                  <View>
                    <SheetHandle dark={darkHandle} />
                  </View>
                </GestureDetector>
              )}
              {child}
            </Animated.View>
          </View>
        )}
        {toast}
      </GestureHandlerRootView>
    </Modal>
  );
}
/** Flutter's own handle. Android's sheets have none, and the iPhone's takes no room. */
export function SheetHandle({ dark }: { dark?: boolean }) {
  const p = usePaper();
  return (
    <View style={{ height: 48, alignItems: 'center', justifyContent: 'center' }}>
      <View style={{ width: 32, height: 4, borderRadius: 2, backgroundColor: p.muted, opacity: dark ? 1 : 0.4 }} />
    </View>
  );
}
export function SheetHost({ children }: { children: ReactNode }) {
  const foreground = useForeground();
  const [layers, setLayers] = useState<Layer[]>([]);
  const [toast, setToast] = useState<ActiveToast>();
  const still = useReducedMotion();
  const toastProgress = useSharedValue(0);
  const next = useRef(0);
  const pending = useRef<Layer[]>([]);
  const remove = useCallback((id: number) => setLayers(current => current.filter(layer => layer.id !== id)), []);
  const clearToast = useCallback((id: number) => setToast(current => (current?.id === id ? undefined : current)), []);
  const dismissToast = useCallback((id: number) => {
    setToast(current => (current?.id === id ? { ...current, exiting: true } : current));
  }, []);
  useEffect(() => {
    if (!toast) return;
    const { id, duration, exiting } = toast;
    if (exiting) {
      toastProgress.value = withTiming(0, { duration: still ? 0 : 250, easing: Easing.linear }, finished => {
        if (finished) scheduleOnRN(clearToast, id);
      });
      return;
    }
    toastProgress.value = 0;
    toastProgress.value = withTiming(1, { duration: still ? 0 : 250, easing: Easing.linear });
    const timer = setTimeout(() => dismissToast(id), (still ? 0 : 250) + duration);
    return () => clearTimeout(timer);
  }, [clearToast, dismissToast, still, toast, toastProgress]);
  useEffect(
    () => () => {
      for (const layer of pending.current) layer.settle(undefined);
    },
    [],
  );
  const sheets = useMemo<Sheets>(() => {
    function open<T>(child: ReactNode, options: Partial<Layer> = {}) {
      return new Promise<T | undefined>(resolve => {
        const layer: Layer = {
          ...options,
          id: ++next.current,
          child,
          settle: value => resolve(value as T | undefined),
        };
        pending.current.push(layer);
        setLayers(current => [...current, layer]);
      });
    }
    function close(value?: unknown) {
      const layer = pending.current.pop();
      if (!layer) return;
      if (layer.modal) remove(layer.id);
      else setLayers(current => current.map(item => (item === layer ? { ...item, exiting: true } : item)));
      layer.settle(value);
    }
    function display(message: Toast, duration = 4000) {
      setToast({ ...message, id: ++next.current, duration });
    }
    return {
      close,
      showGlassModal: child => open(child, { modal: true }),
      showGlassSheet: (child, options) => open(child, options),
      showGlassConfirm: confirm,
      showGlassToast: (text, duration) => display({ text }, duration),
      showToast: (text, options) =>
        display({
          text,
          face: wispPicture(ErrorWords.face((options?.scenario ?? 'alreadyDone') as ErrorScenario)),
          action: options?.action,
          actionLabel: options?.actionLabel,
        }),
      showErrorSheet: async options => {
        if (!errorWords(options).silent)
          await open(
            <SafeAreaView edges={['left', 'right']} style={{ paddingHorizontal: 18, paddingBottom: 12 }}>
              <ErrorCard {...options} beforeAction={() => close()} onDismiss={() => {}} />
            </SafeAreaView>,
            { darkHandle: true },
          );
      },
      showErrorToast: options => {
        const words = errorWords(options);
        if (options.problem instanceof Problem) noteProblem(options.problem, options.screen, 'toast');
        const why = ['offline', 'down', 'unknown'].includes(words.scenario);
        if (!words.silent)
          display({
            face: wispPicture(ErrorWords.face(words.scenario)),
            text: why && options.doing ? `${words.headline}. ${words.line}` : words.headline,
            action: words.action === 'retry' ? options.onRetry : undefined,
            actionLabel: options.actionLabel,
          });
      },
    };
  }, [remove]);
  const notice = toast && <Notice key={toast.id} toast={toast} progress={toastProgress} dismiss={dismissToast} />;
  return (
    <Context.Provider value={sheets}>
      <MotionEnabled.Provider value={foreground && !layers.length}>{children}</MotionEnabled.Provider>
      {layers.map(layer => (
        <MotionEnabled.Provider key={layer.id} value={foreground && !layer.exiting && layer === layers.at(-1)}>
          <Context.Provider
            value={{
              ...sheets,
              close: value => {
                if (pending.current.at(-1)?.id === layer.id) sheets.close(value);
              },
            }}
          >
            <Surface layer={layer} remove={remove} toast={layer === layers.at(-1) ? notice : null} />
          </Context.Provider>
        </MotionEnabled.Provider>
      ))}
      {!layers.length && notice}
    </Context.Provider>
  );
}

const toastHeight = Easing.bezierFn(0.77, 0, 0.175, 1);
const toastFade = Easing.bezierFn(0.6, 0.04, 0.98, 0.335);

function Notice({
  toast,
  progress,
  dismiss,
}: {
  toast: ActiveToast;
  progress: SharedValue<number>;
  dismiss: (id: number) => void;
}) {
  const p = usePaper();
  const { bottom } = useSafeAreaInsets();
  const height = useSharedValue(0);
  const { exiting } = toast;
  const motion = useAnimatedStyle(() => ({
    opacity: toastFade(Math.max(0, Math.min(1, (progress.value - 0.4) / 0.2))),
    transform: [{ translateY: exiting ? 0 : height.value * (1 - toastHeight(progress.value)) }],
  }));
  return (
    <View
      pointerEvents={exiting ? 'none' : 'box-none'}
      style={{ position: 'absolute', bottom: bottom + 72, left: 24, right: 24, overflow: 'hidden' }}
    >
      <Animated.View
        onLayout={event => {
          height.value = event.nativeEvent.layout.height;
        }}
        accessibilityLiveRegion="polite"
        style={[
          {
            borderRadius: 32,
            borderWidth: 0.5,
            borderColor: p.edge,
            backgroundColor: p.dark ? '#242428f0' : '#fffffff2',
            paddingHorizontal: 18,
            paddingVertical: 12,
            alignItems: 'center',
            justifyContent: 'center',
            flexDirection: 'row',
          },
          motion,
        ]}
      >
        {toast.face && (
          <Image
            source={toast.face}
            style={{ width: 32, height: 32, borderRadius: 16, backgroundColor: p.dark ? '#203451' : '#d4efff' }}
            resizeMode="cover"
          />
        )}
        <Text style={[textTheme.bodyMedium, { color: p.ink, textAlign: 'center', fontWeight: '500', flexShrink: 1 }]}>
          {toast.text}
        </Text>
        {toast.action && (
          <GlassTextButton
            label={toast.actionLabel ?? 'Try again'}
            onPressed={() => {
              dismiss(toast.id);
              toast.action?.();
            }}
          />
        )}
      </Animated.View>
    </View>
  );
}
