import { Fragment, useEffect, useRef, useState } from 'react';
import { Keyboard, Platform, Text, useWindowDimensions, View } from 'react-native';
import Animated, { Easing, useAnimatedStyle, useSharedValue, withDelay, withTiming } from 'react-native-reanimated';
import Svg, { Circle, Defs, G, LinearGradient, Path, Stop } from 'react-native-svg';
import { hand, usePaper } from '../theme';
import { useReducedMotion } from './motion';
import { hillPosition } from './signInRules';
import { Puppet } from './Wisp';

const tufts = ['tuft0', 'tuft1', 'tuft2', 'tuft3', 'tuft4', 'tuft5', 'shadow'];
const hill = 'M-10 46C40 14 90 0 160 0C230 0 330 12 412 52';
const tuft = 'M-4 0Q-5 -8 -9 -11.2Q-4 -8 -3 0ZM-1 0Q-2 -9.6 0 -16Q3 -9.6 2 0ZM2 0Q3 -8 8 -12Q5 -7.2 5 0Z';
const ground = (x: number) => (x < 160 ? 46 * ((160 - x) / 170) ** 1.9 : 52 * ((x - 160) / 252) ** 2);
const grass = [
  [24, 15],
  [58, 11],
  [232, 12],
  [262, 16],
  [300, 13],
  [352, 17],
  [384, 12],
].map(([x, h]) => [x, ground(x) + 4, h]);
const lower = [
  [70, 96, 18],
  [300, 110, 20],
  [180, 150, 18],
  [48, 190, 22],
  [345, 205, 22],
  [232, 250, 22],
  [110, 275, 24],
];
const flowers = [
  [276, ground(276) + 4, 14],
  [44, ground(44) + 4, 12],
  [314, 113, 20],
  [62, 193, 22],
  [246, 253, 22],
];
function Meadow() {
  const { dark } = usePaper();
  const [a, b, far, rim, blade, blade2, flower, eye] = dark
    ? ['#3c5f58', '#203a40', '#2a464c', '#6f9c86', '#6b9a80', '#4b7568', '#d99a86', '#ffe2b0']
    : ['#bfdcae', '#a5cfc0', '#cfe5d3', '#e2f0c9', '#7fae78', '#93bf92', '#f0a68d', '#fff3cf'];
  return (
    <Svg width="100%" height="100%" viewBox="0 -22 402 622" preserveAspectRatio="xMidYMin meet">
      <Defs>
        <LinearGradient id="hill" x1="0" y1="0" x2="0" y2="430" gradientUnits="userSpaceOnUse">
          <Stop offset="0" stopColor={a} />
          <Stop offset="1" stopColor={b} />
        </LinearGradient>
      </Defs>
      <Path d="M180 40C250 2 320 -20 412 -22V600H180Z" fill={far} />
      {grass.map(
        ([x, y, h], i) =>
          i % 3 === 1 && (
            <Path key={x} transform={`translate(${x + 9} ${y - 1}) scale(1 ${h / 20})`} fill={blade2} d={tuft} />
          ),
      )}
      <Path d={`${hill}V600H-10Z`} fill="url(#hill)" />
      <Path d={hill} stroke={rim} strokeWidth={2.5} fill="none" opacity={0.8} />
      <Path d="M-10 150C80 96 210 120 412 190V600H-10Z" fill={rim} opacity={dark ? 0.1 : 0.28} />
      {[...grass, ...lower].map(([x, y, h], i) => (
        <Path
          key={x}
          transform={`translate(${x} ${y}) scale(1 ${h / 16})`}
          fill={i < grass.length && i % 2 === 0 ? blade : blade2}
          d={tuft}
        />
      ))}
      {flowers.map(([x, y, h]) => (
        <G key={x} transform={`translate(${x} ${y})`}>
          <Path d={`M0 0Q1 ${-h / 2} 0 ${-h}`} stroke={blade} strokeWidth={1.6} fill="none" />
          <Circle cy={-h} r={3.6} fill={flower} />
          <Circle cy={-h} r={1.3} fill={eye} />
        </G>
      ))}
    </Svg>
  );
}

type Say = { word: string; error: boolean; delay: number; leaving?: boolean };

const keyboardHeights = { email: 0, code: 0 };

// Ten 60 ms time constants leave less than 0.05 px of a 1000 px move.
function glide(t: number) {
  'worklet';
  return t === 1 ? 1 : 1 - Math.exp(-10 * t);
}

function useKeyboardTop(code: boolean, active: boolean) {
  const { height } = useWindowDimensions();
  const [keyboard, setKeyboard] = useState(() => Keyboard.metrics()?.height ?? 0);
  const [screen, setScreen] = useState(() => (Platform.OS === 'android' ? height + keyboard : height));
  useEffect(() => {
    if (!keyboard && height > screen) setScreen(height);
  }, [height, keyboard, screen]);
  useEffect(() => {
    const show = Keyboard.addListener(
      Platform.OS === 'ios' ? 'keyboardWillChangeFrame' : 'keyboardDidShow',
      ({ endCoordinates }) => {
        if (active) keyboardHeights[code ? 'code' : 'email'] = endCoordinates.height;
        setKeyboard(endCoordinates.height);
      },
    );
    const hide = Keyboard.addListener('keyboardDidHide', () => setKeyboard(0));
    return () => {
      show.remove();
      hide.remove();
    };
  }, [active, code]);
  const expected = keyboardHeights[code ? 'code' : 'email'] || screen * (code ? 0.34 : 0.4);
  const top = screen - Math.max(keyboard, expected);
  return Platform.OS === 'android' ? Math.min(height, top) : top;
}

/** Each word has a bubble of its own: it starts unseen, so the last one's strength never shows on it. */
function Bubble({ word, error, delay, leaving, still }: Say & { still: boolean }) {
  const p = usePaper();
  const shown = useSharedValue(still ? 1 : 0);
  const left = useSharedValue(1);
  useEffect(() => {
    if (!still) shown.value = withDelay(delay, withTiming(1, { duration: 200, easing: Easing.linear }));
  }, [shown, delay, still]);
  useEffect(() => {
    if (leaving) left.value = withTiming(0, { duration: 140, easing: Easing.linear });
  }, [left, leaving]);
  const motion = useAnimatedStyle(() => ({
    opacity: shown.value * left.value,
    transform: [{ scale: left.value < 1 ? 1 : 1 - 0.14 * (1 - shown.value) ** 3 }],
  }));
  const paper = p.dark ? '#48485c' : '#fffcf4';
  return (
    <Animated.View
      style={[
        {
          position: 'absolute',
          left: 0,
          top: 0,
          backgroundColor: paper,
          paddingHorizontal: 11,
          minHeight: 36,
          justifyContent: 'center',
          borderRadius: 15,
          boxShadow: p.dark ? '0px 4px 7px #00000099' : '0px 4px 6px #14304a33',
          transformOrigin: '-8px 18px',
        },
        motion,
      ]}
    >
      <Svg width={14} height={11} style={{ position: 'absolute', left: -10, top: 12 }}>
        <Path d="M14 0C12 6 7 9 0 10C5 13 10 13 14 11Z" fill={paper} />
      </Svg>
      <Text
        numberOfLines={1}
        style={[
          hand,
          {
            color: p.dark ? '#fff3e2' : '#513523',
            fontSize: error ? 18 : 20,
            lineHeight: error ? 20 : 22,
            letterSpacing: error ? 0.1 : 0.2,
            textAlign: 'center',
          },
        ]}
      >
        {word.split(' ').map((part, i) => (
          <Fragment key={part}>
            {/* Flutter's word spacing: 3 less. */}
            {i > 0 && <Text style={{ letterSpacing: -2.9 }}> </Text>}
            {part}
          </Fragment>
        ))}
      </Text>
    </Animated.View>
  );
}

export function WispHill({
  code,
  active,
  formBottom,
  cheer,
  word,
  error,
  hidden,
}: {
  code: boolean;
  active: boolean;
  formBottom: number;
  cheer: boolean;
  word?: string;
  error: boolean;
  hidden: boolean;
}) {
  const { width } = useWindowDimensions();
  const still = useReducedMotion();
  const keyboardTop = useKeyboardTop(code, active);
  const { size, crest: target, hidden: crowded } = hillPosition(width, code, keyboardTop, formBottom);
  const hide = hidden || crowded;
  const crest = useSharedValue(target);
  useEffect(() => {
    crest.value = still ? target : withTiming(target, { duration: 600, easing: glide });
  }, [crest, still, target]);
  const hillStyle = useAnimatedStyle(() => ({ transform: [{ translateY: crest.value }] }));
  const [say, setSay] = useState<Say & { id: number }>();
  const id = useRef(0);
  const showing = useRef(false);
  const progress = useSharedValue(0);
  const awake = !!word;
  useEffect(() => {
    progress.value = !cheer || still ? Number(cheer) : withTiming(1, { duration: 300, easing: Easing.linear });
  }, [cheer, still, progress]);
  useEffect(() => {
    if (cheer || hide || (!word && still)) {
      showing.current = false;
      setSay(undefined);
      return;
    }
    if (!word) {
      showing.current = false;
      setSay(said => said && { ...said, leaving: true });
      const timer = setTimeout(() => setSay(undefined), 140);
      return () => clearTimeout(timer);
    }
    // New words in a bubble already there come at once.
    setSay({ id: ++id.current, word, error, delay: showing.current ? 0 : 260 });
    showing.current = true;
  }, [cheer, word, error, still, hide]);
  const crawl = useAnimatedStyle(() => ({ opacity: 0.94 * (1 - progress.value) }));
  const sitting = useAnimatedStyle(() => ({ opacity: 0.94 * progress.value }));
  const left = (width * 70) / 402 - (size * 85) / 860;
  const sitSize = size * 1.05;
  return (
    <Animated.View pointerEvents="none" style={[{ position: 'absolute', left: 0, right: 0, top: 0 }, hillStyle]}>
      <View style={{ position: 'absolute', left: 0, right: 0, top: (-width * 22) / 402, height: (width * 622) / 402 }}>
        <Meadow />
      </View>
      {!hide && (
        <>
          <Animated.View style={[{ position: 'absolute', left, top: 4 - (size * 448) / 860 }, crawl]}>
            <Puppet
              pose="crawling"
              clip="rest"
              width={size}
              hide={tufts}
              decorative
              still={still}
              hill={{ awake, error }}
              headRight={width - left - 12}
              bubble={say && !cheer && <Bubble key={say.id} {...say} still={still} />}
            />
          </Animated.View>
          {cheer && (
            <Animated.View
              style={[
                {
                  position: 'absolute',
                  left: left + (size * 300) / 860 - 0.22 * sitSize,
                  top: 4 - 0.925 * sitSize,
                },
                sitting,
              ]}
            >
              <Puppet pose="sitting" clip="cheer" width={sitSize} decorative still={still} />
            </Animated.View>
          )}
        </>
      )}
    </Animated.View>
  );
}
