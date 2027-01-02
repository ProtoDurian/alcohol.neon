import { Stack } from 'expo-router';
import { useEffect, useState } from 'react';
import { View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { FriendsView } from '../src/features/friends/friendsView';
import { askedWatchers, FriendPicker } from '../src/features/friends/friendWatcherSheet';
import { useNavigation, useSheets } from '../src/ui';

export default function FriendWatchers() {
  const nav = useNavigation();
  const sheets = useSheets();
  const { bottom } = useSafeAreaInsets();
  const [asked] = useState(askedWatchers);
  useEffect(() => () => asked?.settle(null), [asked]);
  if (!asked) return null;
  return (
    <View style={{ paddingHorizontal: 18, paddingBottom: 18 + bottom }}>
      <Stack.Screen options={{ sheetAllowedDetents: 'fitToContents' }} />
      <FriendPicker
        sheet
        load={asked.load}
        initial={asked.initial}
        onDone={picked => {
          asked.settle(picked);
          nav.pop();
        }}
        onCancel={() => nav.pop()}
        onInvite={() => {
          nav.pop();
          void sheets.showGlassModal(<FriendsView />);
        }}
      />
    </View>
  );
}
