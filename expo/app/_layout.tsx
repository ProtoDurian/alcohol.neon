import Constants from 'expo-constants';
import { Stack } from 'expo-router';
import { StatusBar } from 'expo-status-bar';
import { useEffect } from 'react';
import { Platform, View } from 'react-native';
import { GestureHandlerRootView } from 'react-native-gesture-handler';
import { SafeAreaProvider } from 'react-native-safe-area-context';
import { useAuth } from '../src/auth/SignIn';
import { ErrorLog } from '../src/core/errorLog';
import { NfcTapListener } from '../src/features/nfc/nfcDeepLinks';
import { startDeviceServices } from '../src/services/deviceServices';
import { SessionProvider, useSession } from '../src/session/hooks';
import { firstScreen } from '../src/startup';
import { loadAppearance, usePaper } from '../src/theme';
import { SheetHost, useScreenLifetime, useSheets } from '../src/ui';
import { Login, useLogin } from '../src/ui/login';

ErrorLog.init(
  Constants.expoConfig?.version ?? '',
  Platform.OS === 'android' ? `Android ${Platform.Version}` : `iOS ${Platform.Version}`,
);

const sheets = [
  'day',
  'visit',
  'tag-check-in',
  'stake',
  'activity-chooser',
  'friend-watchers',
  'invite',
  'invite-code',
  'upgrade',
];
const paperSheets = ['day', 'visit'];
const modals = ['new-habit', 'keep-habits'];
const pages = [
  'owed',
  'vacations',
  'new-vacation',
  'edit-habit',
  'tap-complete',
  'tag-inspector',
  'strava',
  'strava-consent',
  'charity',
  'charity-picker',
  'charity-finder',
  'subscription',
  'change-plan',
  'plan-picker',
  'web-plans',
  'delete-warning',
  'billing-success',
  'checking-purchase',
  'status-check',
  'other-account',
  'restore',
  'settings',
  'timezone',
  'inbox',
];

// On iPhone these start below the status bar, so their safe area is their own, not the window's.
const ownArea = [...modals, 'stake', 'activity-chooser', 'friend-watchers'];

function Routes() {
  const login = useLogin();
  const session = useSession();
  const p = usePaper();
  const { showGlassToast } = useSheets();
  const ready = login.state.status === 'signedIn' && !login.cheering && session.phase === 'ready';
  useScreenLifetime();
  useEffect(() => startDeviceServices(session), [session]);
  useEffect(() => {
    if (!ready) return;
    const notice = login.auth.takeLinkNotice();
    if (notice) showGlassToast(notice);
  }, [login.auth, ready, showGlassToast]);
  return (
    <>
      <StatusBar style={p.dark ? 'light' : 'dark'} />
      <NfcTapListener ready={ready && session.todayShown} />
      <Stack
        screenOptions={{ headerShown: false, contentStyle: { backgroundColor: p.background } }}
        screenLayout={({ route, children }) => (
          <View style={{ flex: 1 }} onLayout={firstScreen}>
            {Platform.OS === 'ios' && ownArea.includes(route.name) ? (
              <SafeAreaProvider>{children}</SafeAreaProvider>
            ) : (
              children
            )}
          </View>
        )}
      >
        <Stack.Protected guard={ready}>
          <Stack.Screen name="(home)" />
          <Stack.Screen name="measure" />
          {pages.map(name => (
            <Stack.Screen key={name} name={name} />
          ))}
          {modals.map(name => (
            <Stack.Screen
              key={name}
              name={name}
              // A page sheet over the page below on iPhone, as in Flutter; a full page on Android.
              options={{ presentation: Platform.OS === 'ios' ? 'modal' : 'fullScreenModal' }}
            />
          ))}
          {sheets.map(name => (
            <Stack.Screen
              key={name}
              name={name}
              options={{
                presentation: 'formSheet',
                sheetAllowedDetents:
                  paperSheets.includes(name) || name === 'stake' || name === 'activity-chooser'
                    ? 'fitToContents'
                    : [0.5, 1],
                sheetGrabberVisible: !paperSheets.includes(name),
                // These draw their own paper, with room over it; Android's sheet under it must not show.
                ...(paperSheets.includes(name) &&
                  Platform.OS === 'android' && {
                    contentStyle: { backgroundColor: 'transparent' },
                    sheetElevation: 0,
                  }),
              }}
            />
          ))}
        </Stack.Protected>
        <Stack.Protected guard={!ready}>
          <Stack.Screen name="gate" options={{ animation: 'none' }} />
        </Stack.Protected>
        <Stack.Screen name="dev-config" />
        <Stack.Screen name="flight-demo" />
        <Stack.Screen name="wisp-gallery" />
      </Stack>
    </>
  );
}

export default function Layout() {
  const login = useAuth();
  useEffect(() => {
    void loadAppearance();
  }, []);
  return (
    <GestureHandlerRootView style={{ flex: 1 }}>
      <Login.Provider value={login}>
        <SessionProvider login={login}>
          <SheetHost key={login.state.status === 'signedIn' && !login.cheering ? 'signedIn' : 'signedOut'}>
            <Routes />
          </SheetHost>
        </SessionProvider>
      </Login.Provider>
    </GestureHandlerRootView>
  );
}
