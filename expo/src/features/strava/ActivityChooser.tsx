import { type ComponentRef, useEffect, useRef, useState } from 'react';
import { Keyboard, ScrollView, Text, useWindowDimensions, View } from 'react-native';
import Animated, {
  Easing,
  interpolateColor,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import Svg, { Path } from 'react-native-svg';
import { glassMotion, usePaper } from '../../theme';
import {
  ChooserLink,
  GlassButton,
  GlassSearchField,
  HabitArt,
  Pressable,
  sportArt,
  useNavigation,
  useReducedMotion,
  useScreenParams,
} from '../../ui';
import { useKeyboardHeight } from '../../ui/motion';
import { activityFamily, activityLabel, activityMatches } from './activities';

// The 22 px box: fill and border colour move to the accent in 220 ms.
function ActivityCheck({ on }: { on: boolean }) {
  const p = usePaper();
  const still = useReducedMotion();
  const level = useSharedValue(on ? 1 : 0);
  useEffect(() => {
    level.value = withTiming(on ? 1 : 0, { duration: still ? 0 : glassMotion.fast, easing: Easing.linear });
  }, [level, on, still]);
  const style = useAnimatedStyle(() => ({
    backgroundColor: interpolateColor(level.value, [0, 1], ['#00000000', p.accent]),
    borderColor: interpolateColor(level.value, [0, 1], [p.muted, p.accent]),
  }));
  return (
    <Animated.View
      style={[
        { width: 22, height: 22, borderRadius: 7, borderWidth: 1.5, alignItems: 'center', justifyContent: 'center' },
        style,
      ]}
    >
      {on && (
        <Svg width={16} height={16} viewBox="0 0 24 24" fill="none" stroke={p.onAccent} strokeWidth={3}>
          <Path d="M4 12l5 5L20 6" />
        </Svg>
      )}
    </Animated.View>
  );
}

export function ActivityList({
  types,
  selected,
  change,
  retry,
  maxHeight = 335,
  keyboardOpen,
}: {
  types: string[];
  selected: string[];
  change: (types: string[]) => void;
  retry?: () => void;
  maxHeight?: number;
  keyboardOpen?: boolean;
}) {
  const p = usePaper();
  const scroll = useRef<ComponentRef<typeof ScrollView>>(null);
  const [search, setSearch] = useState('');
  const [review, setReview] = useState(false);
  const rows = types.filter(type => (review ? selected.includes(type) : activityMatches(type, search)));
  function toggle(type: string) {
    change(selected.includes(type) ? selected.filter(t => t !== type) : [...selected, type]);
  }
  return (
    <View style={{ flexShrink: 1 }}>
      <GlassSearchField
        hint="Search activities"
        value={search}
        onChanged={text => {
          setSearch(text);
          setReview(false);
          scroll.current?.scrollTo({ y: 0, animated: false });
        }}
      />
      <View style={{ flexDirection: 'row', justifyContent: 'space-between' }}>
        <ChooserLink
          label={review ? 'All activities' : `${selected.length} selected`}
          onTap={() => setReview(!review)}
        />
        {keyboardOpen && <ChooserLink label="Hide keys" onTap={Keyboard.dismiss} />}
      </View>
      {!types.length ? (
        <>
          <Text style={{ color: p.ink }}>Couldn’t load activities.</Text>
          {retry && <ChooserLink label="Retry" onTap={retry} />}
        </>
      ) : !rows.length ? (
        <>
          <Text style={{ color: p.ink }}>{review ? 'Nothing selected.' : `No activities match “${search}”.`}</Text>
          <ChooserLink
            label={review ? 'All activities' : 'Clear search'}
            onTap={() => {
              setSearch('');
              setReview(false);
            }}
          />
        </>
      ) : (
        <ScrollView ref={scroll} style={{ maxHeight }} nestedScrollEnabled keyboardShouldPersistTaps="handled">
          {rows.map((type, index) => {
            const asset = sportArt(activityFamily(type) ?? '');
            return (
              <Pressable
                key={type}
                style={{ borderTopWidth: index ? 1 : 0, borderColor: p.separator }}
                onTap={() => toggle(type)}
              >
                <View
                  style={{ minHeight: 60, paddingVertical: 10, alignItems: 'center', flexDirection: 'row', gap: 12 }}
                >
                  <View style={{ width: 40, height: 40 }}>{asset && <HabitArt asset={asset} size={40} />}</View>
                  <Text style={{ flex: 1, color: p.ink, fontSize: 16, fontWeight: '600' }}>{activityLabel(type)}</Text>
                  <ActivityCheck on={selected.includes(type)} />
                </View>
              </Pressable>
            );
          })}
        </ScrollView>
      )}
    </View>
  );
}
export default function ActivityChooser() {
  const nav = useNavigation();
  const p = usePaper();
  const { top, bottom } = useSafeAreaInsets();
  const { height } = useWindowDimensions();
  const keyboard = useKeyboardHeight();
  const maxHeight = Math.max(160, Math.min(height * 0.8, height - keyboard - top) - 48);
  const {
    types = [],
    selected: initial = [],
    retry,
  } = useScreenParams<{ types: string[]; selected: string[]; retry?: () => void }>();
  const [selected, setSelected] = useState(initial);
  return (
    <View style={{ maxHeight, paddingHorizontal: 14, paddingBottom: 12 + (keyboard ? 0 : bottom) }}>
      <View style={{ flexDirection: 'row', alignItems: 'center', marginBottom: 4 }}>
        <Text style={{ flex: 1, color: p.ink, fontSize: 16, fontWeight: '700' }}>Activities that count</Text>
        <ChooserLink label="Cancel" onTap={() => nav.pop()} />
      </View>
      <ActivityList
        types={types}
        selected={selected}
        change={setSelected}
        maxHeight={maxHeight}
        keyboardOpen={keyboard > 0}
        retry={
          retry &&
          (() => {
            nav.pop();
            retry();
          })
        }
      />
      <View style={{ marginTop: 8 }}>
        <GlassButton
          label="Use Strava"
          onPressed={selected.length ? () => nav.pop(types.filter(type => selected.includes(type))) : undefined}
        />
      </View>
    </View>
  );
}
