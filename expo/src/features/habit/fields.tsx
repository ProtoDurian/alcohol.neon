import { useEffect } from 'react';
import { Text, TextInput, View } from 'react-native';
import Animated, {
  Easing,
  interpolateColor,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import type { CharityPrincipalRes, FriendWatcherRes } from '../../api/zinc';
import { useSession } from '../../session/hooks';
import { glassMotion, usePaper } from '../../theme';
import { Glass, GlassRow, Pressable, useNavigation, useReducedMotion, useSheets } from '../../ui';
import { pickFriendWatchers } from '../friends/friendWatcherSheet';
import { PictureButton } from './HabitPicturePicker';
import { type HabitDraft, weekDays } from './habitDraft';

export function NameField({
  draft,
  change,
  editing,
  summary,
  error,
  suggested,
  onPictureChange,
}: {
  draft: HabitDraft;
  change: () => void;
  editing?: boolean;
  summary?: string;
  error?: string;
  suggested?: boolean;
  onPictureChange?: () => void;
}) {
  const p = usePaper();
  return (
    <Glass padding={14}>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12 }}>
        <PictureButton
          name={draft.name}
          picture={draft.picture}
          suggested={suggested}
          change={key => {
            draft.picture = key;
            onPictureChange?.();
            change();
          }}
        />
        <TextInput
          style={{ flex: 1, fontSize: 20, fontWeight: '700', color: p.ink }}
          accessibilityLabel="Habit name"
          autoFocus={!editing}
          maxLength={256}
          value={draft.name}
          placeholder={editing ? 'Name your habit' : 'Walk for 10 minutes'}
          placeholderTextColor={p.muted}
          onChangeText={text => {
            draft.name = text;
            change();
          }}
        />
      </View>
      {error && (
        <Text style={{ color: '#b91c1c' }} accessibilityLiveRegion="polite">
          {error}
        </Text>
      )}
      {summary && <Text style={{ color: p.muted, fontSize: 13 }}>{summary}</Text>}
    </Glass>
  );
}
// One weekday button. The fill tweens between glass and accent on tap; the
// first build shows the saved state at once.
function Day({ day, on, onTap }: { day: string; on: boolean; onTap: () => void }) {
  const p = usePaper();
  const still = useReducedMotion();
  const fill = useSharedValue(on ? 1 : 0);
  useEffect(() => {
    fill.value = withTiming(on ? 1 : 0, {
      duration: still ? 0 : glassMotion.fast,
      easing: Easing.bezier(...glassMotion.curve),
    });
  }, [fill, on, still]);
  const tint = useAnimatedStyle(() => ({
    backgroundColor: interpolateColor(fill.value, [0, 1], [p.glass, p.accent]),
  }));
  return (
    <Pressable
      label={day}
      onTap={onTap}
      style={{ flex: 1, minHeight: 48, alignItems: 'center', justifyContent: 'center', borderRadius: 10 }}
    >
      <Animated.View
        style={[{ minHeight: 48, alignItems: 'center', justifyContent: 'center', borderRadius: 10 }, tint]}
      >
        <Text style={{ color: on ? p.onAccent : p.ink, fontSize: 15, fontWeight: '600' }}>{day.slice(0, 3)}</Text>
      </Animated.View>
    </Pressable>
  );
}
export function Days({ draft, change }: { draft: HabitDraft; change: () => void }) {
  return (
    <View style={{ gap: 10 }}>
      {[0, 4].map(start => (
        <View key={start} style={{ flexDirection: 'row', gap: 8 }}>
          {weekDays.slice(start, start + 4).map(day => (
            <Day
              key={day}
              day={day}
              on={draft.days.has(day)}
              onTap={() => {
                if (draft.days.has(day)) draft.days.delete(day);
                else draft.days.add(day);
                change();
              }}
            />
          ))}
          {start === 4 && <View style={{ flex: 1 }} />}
        </View>
      ))}
    </View>
  );
}
export function usePickers() {
  const nav = useNavigation();
  const session = useSession();
  const sheets = useSheets();
  async function pickFriends(friends: FriendWatcherRes[]) {
    const uid = session.userId;
    if (!uid) return;
    return pickFriendWatchers({
      initial: new Set(friends.flatMap(f => (f.userId ? [f.userId] : []))),
      load: () => session.friends.friends(uid),
    });
  }
  async function pickCharity(selectedId: string | null) {
    return nav.open<CharityPrincipalRes>('charity-picker', {
      repository: session.charities,
      causeRepository: session.causes,
      selectedId,
    });
  }
  async function chooseStake(money: boolean, friends: boolean) {
    return sheets.showGlassSheet<string>(
      <View style={{ padding: 16 }}>
        <GlassRow title="Add a stake" subtitle="What happens when you miss a day. Add as many as you like." />
        {money && (
          <GlassRow
            title="Money"
            subtitle="Pay a charity you choose for each missed day"
            onTap={() => sheets.close('money')}
          />
        )}
        {friends && (
          <GlassRow
            title="Tell my friends"
            subtitle="Friends you pick get a note in their inbox"
            onTap={() => sheets.close('friends')}
          />
        )}
      </View>,
    );
  }
  return { pickFriends, pickCharity, chooseStake };
}
