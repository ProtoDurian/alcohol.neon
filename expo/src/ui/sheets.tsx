import { createContext, type ReactNode, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { Image, Modal, Pressable, StyleSheet, Text, View } from 'react-native';
import { GestureDetector, GestureHandlerRootView, usePanGesture } from 'react-native-gesture-handler';
import Animated, { Easing, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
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
  dismissible?: boolean;
};
type Toast = { face?: number; text: string; action?: Tap; actionLabel?: string };
const ModalClose = createContext<Tap | null>(null);
export const useModalClose = () => useContext(ModalClose);
const Context = createContext<Sheets | null>(null);
export function useSheets() {
  const sheets = useContext(Context);
  if (!sheets) throw new Error('Sheets need a SheetHost');
  return sheets;
}
function Surface({ layer, close, toast }: { layer: Layer; close: Tap; toast: ReactNode }) {
  const p = usePaper();
  const { bottom } = useSafeAreaInsets();
  const { dismissible = true, modal, child, radius = 28 } = layer;
  const still = useReducedMotion();
  const offset = useSharedValue(0);
  const drag = usePanGesture({
    enabled: dismissible && !modal,
    activeOffsetY: 6,
    onUpdate: event => {
      'worklet';
      offset.value = Math.max(0, event.translationY);
    },
    onDeactivate: event => {
      'worklet';
      if (!event.canceled && (event.translationY > 60 || event.velocityY > 800)) {
        scheduleOnRN(close);
      } else {
        offset.value = still ? 0 : withTiming(0, { duration: 200, easing: Easing.out(Easing.cubic) });
      }
    },
  });
  const shift = useAnimatedStyle(() => ({ transform: [{ translateY: offset.value }] }));
  return (
    <Modal
      transparent={!modal}
      visible
      animationType="slide"
      onRequestClose={() => {
        if (dismissible) close();
      }}
    >
      <GestureHandlerRootView style={{ flex: 1 }}>
        {modal ? (
          <ModalClose.Provider value={close}>
            <View style={{ flex: 1, backgroundColor: p.background }}>{child}</View>
          </ModalClose.Provider>
        ) : (
          <View style={{ flex: 1, justifyContent: 'flex-end', backgroundColor: '#00000055' }}>
            <Pressable
              accessibilityLabel="Close"
              disabled={!dismissible}
              onPress={close}
              style={StyleSheet.absoluteFill}
            />
            <Animated.View
              style={[
                {
                  maxHeight: '94%',
                  borderTopLeftRadius: radius,
                  borderTopRightRadius: radius,
                  backgroundColor: p.sheet,
                  paddingBottom: bottom,
                },
                shift,
              ]}
            >
              {dismissible && (
                <GestureDetector gesture={drag}>
                  <View style={{ height: 28, alignItems: 'center', justifyContent: 'center' }}>
                    <View style={{ width: 32, height: 4, borderRadius: 2, backgroundColor: p.muted }} />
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
export function SheetHost({ children }: { children: ReactNode }) {
  const foreground = useForeground();
  const [layers, setLayers] = useState<Layer[]>([]);
  const [toast, setToast] = useState<Toast>();
  const next = useRef(0);
  const pending = useRef<Layer[]>([]);
  const timer = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const p = usePaper();
  const { bottom } = useSafeAreaInsets();
  useEffect(
    () => () => {
      clearTimeout(timer.current);
      for (const layer of pending.current) layer.settle(undefined);
    },
    [],
  );
  const sheets = useMemo<Sheets>(() => {
    function open<T>(child: ReactNode, options: Partial<Layer> = {}) {
      return new Promise<T | undefined>(resolve => {
        pending.current = [
          ...pending.current,
          { ...options, id: ++next.current, child, settle: value => resolve(value as T | undefined) },
        ];
        setLayers(pending.current);
      });
    }
    function close(value?: unknown) {
      const layer = pending.current.pop();
      setLayers([...pending.current]);
      layer?.settle(value);
    }
    function display(next: Toast, duration = 4000) {
      clearTimeout(timer.current);
      setToast(next);
      timer.current = setTimeout(() => setToast(undefined), duration);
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
  }, []);
  const notice = toast && (
    <View
      accessibilityLiveRegion="polite"
      style={{
        position: 'absolute',
        bottom: bottom + 72,
        left: 24,
        right: 24,
        borderRadius: 32,
        borderWidth: 0.5,
        borderColor: p.edge,
        backgroundColor: p.dark ? '#242428f0' : '#fffffff2',
        paddingHorizontal: 18,
        paddingVertical: 12,
        alignItems: 'center',
        justifyContent: 'center',
        flexDirection: 'row',
      }}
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
            setToast(undefined);
            toast.action?.();
          }}
        />
      )}
    </View>
  );
  return (
    <Context.Provider value={sheets}>
      <MotionEnabled.Provider value={foreground && !layers.length}>{children}</MotionEnabled.Provider>
      {layers.map(layer => (
        <MotionEnabled.Provider key={layer.id} value={foreground && layer === layers.at(-1)}>
          <Surface layer={layer} close={() => sheets.close()} toast={layer === layers.at(-1) ? notice : null} />
        </MotionEnabled.Provider>
      ))}
      {!layers.length && notice}
    </Context.Provider>
  );
}
