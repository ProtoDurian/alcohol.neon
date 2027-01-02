import { router } from 'expo-router';
import { useEffect, useRef, useState } from 'react';
import { ScrollView, Text, Pressable as Touch, useWindowDimensions, View } from 'react-native';
import Animated, {
  Easing,
  interpolateColor,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import Svg, { Path } from 'react-native-svg';
import type { Result } from '../../core/problem';
import type { Friend } from '../../data/contracts';
import { glassMotion, textTheme, usePaper } from '../../theme';
import {
  ChooserLink,
  ErrorCard,
  Glass,
  GlassButton,
  GlassSearchField,
  GlassTextButton,
  LoadingRing,
  Pressable,
  useReducedMotion,
} from '../../ui';
import { pickedFriends, pickerView, selectRows, stillFriends, togglePick } from './friendPickerRules';
import { FriendAvatar } from './friendsView';

export { friendsSummary } from './friendPickerRules';

// The picker's circle: the fill and the 2 px ring trade places in 220 ms.
function Check({ on }: { on: boolean }) {
  const p = usePaper();
  const still = useReducedMotion();
  const level = useSharedValue(on ? 1 : 0);
  useEffect(() => {
    level.value = withTiming(on ? 1 : 0, { duration: still ? 0 : glassMotion.fast, easing: Easing.linear });
  }, [level, on, still]);
  const style = useAnimatedStyle(() => ({
    backgroundColor: interpolateColor(level.value, [0, 1], ['#00000000', p.accent]),
    borderWidth: 2 * (1 - level.value),
  }));
  return (
    <Animated.View
      style={[
        {
          width: 24,
          height: 24,
          borderRadius: 12,
          alignItems: 'center',
          justifyContent: 'center',
          borderColor: p.muted,
        },
        style,
      ]}
    >
      {on && (
        <Svg width={17} height={17} viewBox="0 0 24 24" fill="none" stroke={p.onAccent} strokeWidth={3}>
          <Path d="M4 12l5 5L20 6" />
        </Svg>
      )}
    </Animated.View>
  );
}

type Options = { load: () => Promise<Result<Friend[]>>; initial: Set<string> };
type Asked = Options & { settle: (picked: Friend[] | null) => void };
let asked: Asked | undefined;

/** The picker in the `friend-watchers` sheet. Null when cancelled or dismissed. */
export function pickFriendWatchers(options: Options) {
  asked?.settle(null);
  return new Promise<Friend[] | null>(resolve => {
    const request: Asked = {
      ...options,
      settle: picked => {
        if (asked === request) asked = undefined;
        resolve(picked);
      },
    };
    asked = request;
    router.push('/friend-watchers');
  });
}

export const askedWatchers = () => asked;

export function FriendPicker({
  load,
  initial,
  onDone,
  onCancel,
  onInvite,
  sheet = false,
}: Options & { onDone: (picked: Friend[]) => void; onCancel: () => void; onInvite?: () => void; sheet?: boolean }) {
  const p = usePaper();
  const { height } = useWindowDimensions();
  const [picked, setPicked] = useState(() => [...initial]);
  const [friends, setFriends] = useState<Result<Friend[]> | null>(null);
  const [query, setQuery] = useState('');
  const [onlyPicked, setOnlyPicked] = useState(false);
  const mounted = useRef(true);
  async function fetch() {
    setFriends(null);
    const res = await load();
    if (!mounted.current) return;
    setFriends(res);
    if (res.ok) setPicked(ids => stillFriends(ids, res.value));
  }
  // biome-ignore lint/correctness/useExhaustiveDependencies: loads once; callers pass a new load on each draw.
  useEffect(() => {
    mounted.current = true;
    void fetch();
    return () => {
      mounted.current = false;
    };
  }, []);

  const all = friends?.ok ? friends.value : [];
  const view = pickerView(all, picked, query, onlyPicked);
  const small = { fontSize: 13, lineHeight: 18, color: p.flowMuted };
  const emptySheet = sheet && friends?.ok && !all.length;
  const panelLink = { color: p.link, fontSize: 15, fontWeight: '700' as const };

  function body() {
    if (!friends) return <LoadingRing size={18} stroke={2} color={p.muted} style={{ padding: 24 }} />;
    if (!friends.ok) {
      return (
        <ErrorCard
          problem={friends.problem}
          screen="friend_watcher_sheet"
          doing="load your friends"
          onRetry={() => void fetch()}
        />
      );
    }
    if (!all.length) {
      return (
        <View
          style={{
            flexDirection: 'row',
            alignItems: 'center',
            padding: 14,
            paddingLeft: 16,
            backgroundColor: p.fill,
            borderRadius: 17,
            flex: emptySheet ? 1 : undefined,
          }}
        >
          <View style={{ flex: 1, gap: 2, alignSelf: 'flex-start' }}>
            <Text style={{ fontSize: 16, fontWeight: '600', color: p.ink }}>Add friends first</Text>
            <Text style={small}>Only friends can be told.</Text>
          </View>
          {onInvite && (
            <Pressable
              onTap={onInvite}
              style={{ minHeight: 48, minWidth: 48, justifyContent: 'center', alignItems: 'center' }}
            >
              <Text style={panelLink}>Invite</Text>
            </Pressable>
          )}
        </View>
      );
    }
    if (!view.rows.length) {
      return <Text style={[small, { textAlign: 'center', paddingVertical: 16 }]}>No matches.</Text>;
    }
    return (
      <Glass radius={17}>
        <ScrollView style={{ maxHeight: height * 0.4 }} nestedScrollEnabled keyboardShouldPersistTaps="handled">
          {view.rows.map((f, i) => {
            const on = picked.includes(f.userId);
            const off = !on && view.full;
            return (
              <View key={f.userId}>
                {i > 0 && <View style={{ height: 1, marginLeft: 62, backgroundColor: p.separator }} />}
                <Touch
                  accessibilityRole="checkbox"
                  accessibilityLabel={f.username}
                  accessibilityState={{ checked: on, disabled: off }}
                  disabled={off}
                  onPress={() => setPicked(ids => togglePick(ids, f.userId))}
                  style={{
                    minHeight: 58,
                    flexDirection: 'row',
                    alignItems: 'center',
                    gap: 12,
                    paddingHorizontal: 12,
                    paddingVertical: 8,
                    opacity: off ? 0.45 : 1,
                  }}
                >
                  <FriendAvatar username={f.username} />
                  <Text numberOfLines={1} style={{ flex: 1, fontSize: 16, fontWeight: '500', color: p.ink }}>
                    {f.username}
                  </Text>
                  <Check on={on} />
                </Touch>
              </View>
            );
          })}
        </ScrollView>
      </Glass>
    );
  }

  return (
    <View style={{ gap: 6, height: emptySheet ? height * 0.85 - 18 : undefined }}>
      <View style={{ flexDirection: 'row', alignItems: 'center' }}>
        <Text
          accessibilityRole="header"
          style={[
            textTheme.titleLarge,
            { flex: 1, color: p.ink, fontSize: 20, letterSpacing: -0.4, fontWeight: '700' },
          ]}
        >
          Friends
        </Text>
        <Pressable
          onTap={onCancel}
          style={{ minHeight: 48, minWidth: 48, paddingHorizontal: 4, justifyContent: 'center' }}
        >
          <Text style={panelLink}>Cancel</Text>
        </Pressable>
      </View>
      <Text style={[small, { marginTop: -6 }]}>Picked friends get a message if you miss this habit.</Text>
      {all.length > 0 && (
        <>
          <Text accessibilityLiveRegion="polite" style={{ fontSize: 14, fontWeight: '600', color: p.accent }}>
            {view.count}
          </Text>
          <GlassSearchField hint="Search friends" value={query} onChanged={setQuery} />
          <View style={{ flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'space-between' }}>
            <ChooserLink
              label={onlyPicked ? 'All friends' : 'Selected'}
              onTap={() => {
                setOnlyPicked(!onlyPicked);
                setQuery('');
              }}
            />
            <View style={{ flexDirection: 'row', flexWrap: 'wrap' }}>
              {view.selectAll && (
                <ChooserLink label={view.selectAll} onTap={() => setPicked(ids => selectRows(ids, view.rows))} />
              )}
              {view.clearAll && (
                <ChooserLink
                  label="Clear all"
                  onTap={() => {
                    setPicked([]);
                    setOnlyPicked(false);
                  }}
                />
              )}
            </View>
          </View>
          {view.note && (
            <Text accessibilityLiveRegion="polite" style={small}>
              {view.note}
            </Text>
          )}
        </>
      )}
      {body()}
      <View style={{ paddingTop: 6 }}>
        <GlassButton
          label="Done"
          onPressed={
            friends?.ok && (picked.length > 0 || initial.size > 0)
              ? () => onDone(pickedFriends(picked, all))
              : undefined
          }
        />
      </View>
      {initial.size > 0 && (
        <GlassTextButton label="Remove friends from habit" destructive onPressed={() => onDone([])} />
      )}
    </View>
  );
}
