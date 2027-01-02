import { Stack } from 'expo-router';
import { useEffect, useState } from 'react';
import { View } from 'react-native';
import { FriendsView } from '../src/features/friends/friendsView';
import { askedWatchers, FriendPicker } from '../src/features/friends/friendWatcherSheet';
import { useNavigation, useSheets } from '../src/ui';

export default function FriendWatchers() {
  const nav = useNavigation();
  const sheets = useSheets();
  const [asked] = useState(askedWatchers);
  useEffect(() => () => asked?.settle(null), [asked]);
  if (!asked) return null;
  return (
    <View style={{ padding: 18, paddingTop: 24 }}>
      <Stack.Screen options={{ sheetAllowedDetents: 'fitToContents' }} />
      <FriendPicker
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
