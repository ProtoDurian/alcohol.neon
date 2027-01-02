import { createContext, type ReactNode, useContext, useEffect, useRef, useState } from 'react';
import { Keyboard, Platform, StyleSheet, View } from 'react-native';
import Animated, { Easing, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { scheduleOnRN } from 'react-native-worklets';
import { alpha, glassMotion, usePaper } from '../../theme';
import { type Tap, useReducedMotion, useSheets } from '../../ui';

export type Panel = { key: string; floating?: boolean; children: ReactNode };

const Close = createContext<Tap | null>(null);

/** Closes the panel this content sits in, or the sheet it sits in. */
export function usePanelClose(): Tap {
  const inline = useContext(Close);
  const sheets = useSheets();
  return inline ?? (() => sheets.close());
}

function useKeyboardHeight() {
  const [height, setHeight] = useState(0);
  useEffect(() => {
    const show = Keyboard.addListener(Platform.OS === 'ios' ? 'keyboardWillShow' : 'keyboardDidShow', event =>
      setHeight(event.endCoordinates.height),
    );
    const hide = Keyboard.addListener(Platform.OS === 'ios' ? 'keyboardWillHide' : 'keyboardDidHide', () =>
      setHeight(0),
    );
    return () => {
      show.remove();
      hide.remove();
    };
  }, []);
  return height;
}

const glass = Easing.bezier(...glassMotion.curve);

/**
 * New habit's panels: a dim layer over the page and one paper panel at the
 * bottom, inside the same route. Nothing behind it takes a tap, focus or a
 * screen reader. `panel` null shows the page alone.
 *
 * The layer fades in over 220 ms on the Glass curve; the panel starts at 30%
 * opacity, 12 px low, and rises with it. Leaving is a 220 ms linear fade.
 * Reduce Motion makes both instant.
 */
export function PanelHost({ page, panel, onClose }: { page: ReactNode; panel: Panel | null; onClose: Tap }) {
  const p = usePaper();
  const still = useReducedMotion();
  const { bottom } = useSafeAreaInsets();
  const keyboard = useKeyboardHeight();
  const open = panel !== null;
  const last = useRef<Panel | null>(null);
  if (panel) last.current = panel;
  const shown = panel ?? last.current;
  const [mounted, setMounted] = useState(open);
  const [root, setRoot] = useState(0);
  const full = useRef(0);
  if (root > full.current) full.current = root;
  // Android may resize the window for the keyboard; lift by what it left over.
  const lift = Math.max(0, keyboard - Math.max(0, full.current - root));
  const show = useSharedValue(0);
  const rise = useSharedValue(1);
  useEffect(() => {
    if (open) {
      setMounted(true);
      show.value = withTiming(1, { duration: still ? 0 : glassMotion.fast, easing: glass });
      rise.value = 1;
      rise.value = withTiming(0, { duration: still ? 0 : glassMotion.fast, easing: glass });
    } else {
      show.value = withTiming(0, { duration: still ? 0 : glassMotion.fast, easing: Easing.linear }, finished => {
        if (finished) scheduleOnRN(setMounted, false);
      });
    }
  }, [open, show, rise, still]);
  const scrim = useAnimatedStyle(() => ({ opacity: show.value }));
  const panelMotion = useAnimatedStyle(() => ({
    opacity: show.value * (1 - 0.7 * rise.value),
    transform: [{ translateY: 12 * rise.value }],
  }));
  const floating = shown?.floating ?? false;
  return (
    <View style={{ flex: 1 }} onLayout={event => setRoot(event.nativeEvent.layout.height)}>
      <View
        style={{ flex: 1 }}
        pointerEvents={open ? 'none' : 'auto'}
        accessibilityElementsHidden={open}
        importantForAccessibility={open ? 'no-hide-descendants' : 'auto'}
      >
        {page}
      </View>
      {mounted && shown && (
        <View style={StyleSheet.absoluteFill} pointerEvents={open ? 'auto' : 'none'}>
          <Animated.View
            pointerEvents="none"
            style={[StyleSheet.absoluteFill, { backgroundColor: '#55101018' }, scrim]}
          />
          <View pointerEvents="box-none" style={{ flex: 1, justifyContent: 'flex-end', paddingBottom: lift }}>
            <Animated.View
              style={[
                {
                  maxHeight: Math.max(0, root - lift) * 0.92,
                  margin: floating ? 10 : 0,
                  borderTopLeftRadius: floating ? 26 : 28,
                  borderTopRightRadius: floating ? 26 : 28,
                  borderBottomLeftRadius: floating ? 26 : 0,
                  borderBottomRightRadius: floating ? 26 : 0,
                  backgroundColor: alpha(p.background, 0.97),
                  // The panel content brings its own 16 px padding.
                  paddingHorizontal: 2,
                  paddingBottom: floating ? 2 : bottom,
                  boxShadow: '0px 8px 32px #11000000',
                },
                panelMotion,
              ]}
            >
              <Close.Provider value={onClose}>{shown.children}</Close.Provider>
            </Animated.View>
          </View>
        </View>
      )}
    </View>
  );
}
