import Constants from 'expo-constants';
import { Stack } from 'expo-router';
import { StatusBar } from 'expo-status-bar';
import { useEffect } from 'react';
import { Platform, View } from 'react-native';
import { GestureHandlerRootView } from 'react-native-gesture-handler';
import { SafeAreaProvider } from 'react-native-safe-area-context';
import { useAuth } from '../src/auth/SignIn';
import { ErrorLog } from '../src/core/errorLog';
import { rowHint } from '../src/features/dashboard/rowHint';
import { NfcTapListener } from '../src/features/nfc/nfcDeepLinks';
import { startDeviceServices } from '../src/services/deviceServices';
import { SessionProvider, useSession } from '../src/session/hooks';
import { firstScreen, rootMounted } from '../src/startup';
import { loadAppearance, usePaper } from '../src/theme';
import { SheetHandle, SheetHost, sheetPages, useScreenLifetime, useSheets } from '../src/ui';
import { Login, useLogin } from '../src/ui/login';

ErrorLog.init(
  Constants.expoConfig?.version ?? '',
  Platform.OS === 'android' ? `Android ${Platform.Version}` : `iOS ${Platform.Version}`,
);

const paperSheets = ['day', 'visit'];
const sheetOptions = (name: string, paper?: string) => ({
  presentation: 'formSheet' as const,
  sheetAllowedDetents: 'fitToContents' as const,
  sheetGrabberVisible: false,
  ...(!paperSheets.includes(name) && { contentStyle: { backgroundColor: paper } }),
  // These draw their own paper, with room over it; Android's sheet under it must not show.
  ...(paperSheets.includes(name) &&
    Platform.OS === 'android' && {
      contentStyle: { backgroundColor: 'transparent' },
      sheetElevation: 0,
    }),
});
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
          // A sheet takes its height from its contents.
          <View style={sheetPages.includes(route.name) ? undefined : { flex: 1 }} onLayout={firstScreen}>
            {sheetPages.includes(route.name) && !paperSheets.includes(route.name) && <SheetHandle />}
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
          {sheetPages.map(name => (
            <Stack.Screen key={name} name={name} options={sheetOptions(name, p.glass)} />
          ))}
        </Stack.Protected>
        <Stack.Protected guard={!ready}>
          <Stack.Screen name="gate" options={{ animation: 'none' }} />
        </Stack.Protected>
        {/* Signed out, the router opens the free page with the shortest name: that must stay "gate". */}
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
    rootMounted();
    void loadAppearance();
    void rowHint.load();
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
