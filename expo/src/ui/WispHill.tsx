import { useEffect, useState } from 'react';
import { Text, useWindowDimensions, View } from 'react-native';
import Animated, { Easing, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import Svg, { Circle, Defs, G, LinearGradient, Path, Stop } from 'react-native-svg';
import { hand, usePaper } from '../theme';
import { useReducedMotion } from './motion';
import { Puppet } from './Wisp';

const tufts = ['tuft0', 'tuft1', 'tuft2', 'tuft3', 'tuft4', 'tuft5', 'shadow'];
const hill = 'M-10 46C40 14 90 0 160 0C230 0 330 12 412 52';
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
    <Svg width="100%" height="100%" viewBox="0 -22 402 600" preserveAspectRatio="xMidYMin slice">
      <Defs>
        <LinearGradient id="hill" x1="0" y1="0" x2="0" y2="430" gradientUnits="userSpaceOnUse">
          <Stop offset="0" stopColor={a} />
          <Stop offset="1" stopColor={b} />
        </LinearGradient>
      </Defs>
      <Path d="M180 40C250 2 320 -20 412 -22V600H180Z" fill={far} />
      <Path d={`${hill}V600H-10Z`} fill="url(#hill)" />
      <Path d={hill} stroke={rim} strokeWidth={2.5} fill="none" opacity={0.8} />
      <Path d="M-10 150C80 96 210 120 412 190V600H-10Z" fill={rim} opacity={dark ? 0.1 : 0.28} />
      {[...grass, ...lower].map(([x, y, h]) => (
        <Path
          key={x}
          transform={`translate(${x} ${y}) scale(1 ${h / 16})`}
          fill={x < 70 ? blade : blade2}
          d="M-4 0Q-5 -8 -9 -11Q-4 -8 -3 0ZM-1 0Q-2 -10 0 -16Q3 -10 2 0ZM2 0Q3 -8 8 -12Q5 -7 5 0Z"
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

export function WispHill({
  code,
  cheer,
  word,
  error,
  hidden,
}: {
  code: boolean;
  cheer: boolean;
  word?: string;
  error: boolean;
  hidden: boolean;
}) {
  const { width } = useWindowDimensions();
  const p = usePaper();
  const size = width * (code ? 0.411 : 0.4756);
  const still = useReducedMotion();
  const [say, setSay] = useState<string>();
  const progress = useSharedValue(0);
  const reveal = useSharedValue(0);
  const awake = !!word;
  useEffect(() => {
    progress.value = still ? Number(cheer) : withTiming(Number(cheer), { duration: 300, easing: Easing.linear });
  }, [cheer, still, progress]);
  useEffect(() => {
    if (!word || cheer) {
      reveal.value = still ? 0 : withTiming(0, { duration: 140 });
      const timer = setTimeout(() => setSay(undefined), still ? 0 : 140);
      return () => clearTimeout(timer);
    }
    if (say || still) {
      setSay(word);
      if (still) reveal.value = 1;
      return;
    }
    const timer = setTimeout(() => {
      setSay(word);
      reveal.value = withTiming(1, { duration: 200, easing: Easing.linear });
    }, 260);
    return () => clearTimeout(timer);
  }, [cheer, word, still, say, reveal]);
  const crawl = useAnimatedStyle(() => ({ opacity: 0.94 * (1 - progress.value) }));
  const sitting = useAnimatedStyle(() => ({ opacity: 0.94 * progress.value }));
  const bubble = useAnimatedStyle(() => ({
    opacity: reveal.value,
    transform: [{ scale: 1 - 0.14 * (1 - reveal.value) ** 3 }],
  }));
  const crest = (size * 298) / 860 + (width * 22) / 402 + 4;
  const left = (width * 70) / 402 - (size * 85) / 860;
  const sitSize = size * 1.05;
  return (
    <View pointerEvents="none" style={{ height: (size * 298) / 860 + 32 }}>
      <View style={{ position: 'absolute', left: 0, right: 0, top: (size * 298) / 860, height: width * 1.4 }}>
        <Meadow />
      </View>
      {!hidden && (
        <>
          <Animated.View style={[{ position: 'absolute', left, top: crest - (size * 448) / 860 }, crawl]}>
            <Puppet
              pose="crawling"
              clip="rest"
              width={size}
              hide={tufts}
              decorative
              still={still}
              hill={{ awake, error }}
            />
          </Animated.View>
          {cheer && (
            <Animated.View
              style={[
                {
                  position: 'absolute',
                  left: left + (size * 300) / 860 - 0.22 * sitSize,
                  top: crest - 0.925 * sitSize,
                },
                sitting,
              ]}
            >
              <Puppet pose="sitting" clip="cheer" width={sitSize} decorative still={still} />
            </Animated.View>
          )}
          {say && (
            <Animated.View
              style={[
                {
                  position: 'absolute',
                  left: Math.min(left + (size * 726) / 860 + 12, width - 156),
                  top: crest - (size * 198) / 860 - 20,
                  backgroundColor: p.dark ? '#48485c' : '#fffcf4',
                  paddingHorizontal: 11,
                  paddingVertical: 7,
                  borderRadius: 15,
                  boxShadow: p.dark ? '0px 4px 7px #00000099' : '0px 4px 6px #14304a33',
                  transformOrigin: 'left center',
                },
                bubble,
              ]}
            >
              <Svg width={14} height={11} style={{ position: 'absolute', left: -10, top: 12 }}>
                <Path d="M14 0C12 6 7 9 0 10C5 13 10 13 14 11Z" fill={p.dark ? '#48485c' : '#fffcf4'} />
              </Svg>
              <Text
                numberOfLines={1}
                style={[
                  hand,
                  {
                    color: p.dark ? '#fff3e2' : '#513523',
                    fontSize: error ? 18 : 20,
                    lineHeight: error ? 20 : 22,
                    textAlign: 'center',
                  },
                ]}
              >
                {say}
              </Text>
            </Animated.View>
          )}
        </>
      )}
    </View>
  );
}
