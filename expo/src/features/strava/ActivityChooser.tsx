import { useEffect, useState } from 'react';
import { Keyboard, ScrollView, Text, View } from 'react-native';
import Animated, {
  Easing,
  interpolateColor,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import Svg, { Path } from 'react-native-svg';
import { glassMotion, usePaper } from '../../theme';
import {
  GlassButton,
  GlassPage,
  GlassRow,
  GlassSearchField,
  GlassTextButton,
  HabitArt,
  sportArt,
  useNavigation,
  useReducedMotion,
  useScreenParams,
} from '../../ui';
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
  done,
}: {
  types: string[];
  selected: string[];
  change: (types: string[]) => void;
  retry?: () => void;
  done?: () => void;
}) {
  const p = usePaper();
  const [search, setSearch] = useState('');
  const [review, setReview] = useState(false);
  const rows = types.filter(type => (review ? selected.includes(type) : activityMatches(type, search)));
  function toggle(type: string) {
    change(selected.includes(type) ? selected.filter(t => t !== type) : [...selected, type]);
  }
  return (
    <View style={{ gap: 8 }}>
      <GlassSearchField
        hint="Search activities"
        value={search}
        onChanged={text => {
          setSearch(text);
          setReview(false);
        }}
      />
      <View style={{ flexDirection: 'row', justifyContent: 'space-between' }}>
        <GlassTextButton
          label={review ? 'All activities' : `${selected.length} selected`}
          onPressed={() => setReview(!review)}
        />
        <GlassTextButton label={done ? 'Done' : 'Hide keys'} onPressed={done ?? Keyboard.dismiss} />
      </View>
      {!types.length ? (
        <>
          <Text style={{ color: p.ink }}>Couldn’t load activities.</Text>
          {retry && <GlassTextButton label="Retry" onPressed={retry} />}
        </>
      ) : !rows.length ? (
        <>
          <Text style={{ color: p.ink }}>{review ? 'Nothing selected.' : `No activities match “${search}”.`}</Text>
          <GlassTextButton
            label={review ? 'All activities' : 'Clear search'}
            onPressed={() => {
              setSearch('');
              setReview(false);
            }}
          />
        </>
      ) : (
        <ScrollView style={{ maxHeight: 335 }} nestedScrollEnabled keyboardShouldPersistTaps="handled">
          {rows.map(type => {
            const asset = sportArt(activityFamily(type) ?? '');
            return (
              <GlassRow
                key={type}
                title={activityLabel(type)}
                leading={asset ? <HabitArt asset={asset} size={40} /> : undefined}
                trailing={<ActivityCheck on={selected.includes(type)} />}
                onTap={() => toggle(type)}
              />
            );
          })}
        </ScrollView>
      )}
    </View>
  );
}
export default function ActivityChooser() {
  const nav = useNavigation();
  const {
    types = [],
    selected: initial = [],
    retry,
  } = useScreenParams<{ types: string[]; selected: string[]; retry?: () => void }>();
  const [selected, setSelected] = useState(initial);
  return (
    <GlassPage
      title="Activities that count"
      modal
      dock={
        <GlassButton
          label="Use Strava"
          onPressed={selected.length ? () => nav.pop(types.filter(type => selected.includes(type))) : undefined}
        />
      }
    >
      <GlassTextButton label="Cancel" onPressed={() => nav.pop()} />
      <ActivityList types={types} selected={selected} change={setSelected} retry={retry} />
    </GlassPage>
  );
}
