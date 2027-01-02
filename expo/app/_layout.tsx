import { Stack } from 'expo-router';
import { StatusBar } from 'expo-status-bar';
import { SignIn, useAuth } from '../src/auth/SignIn';
import { SheetHost, useScreenLifetime } from '../src/ui';
import { Login } from '../src/ui/login';

export default function Layout() {
  const login = useAuth();
  useScreenLifetime();
  return (
    <Login.Provider value={login}>
      <SheetHost>
        <StatusBar style="auto" />
        {login.state.status !== 'signedIn' ? (
          <SignIn login={login} />
        ) : (
          <Stack screenOptions={{ headerShown: false }}>
            <Stack.Screen name="(home)" />
            <Stack.Screen name="new-habit" options={{ presentation: 'fullScreenModal' }} />
            <Stack.Screen name="keep-habits" options={{ presentation: 'fullScreenModal' }} />
            {[
              'day',
              'visit',
              'tag-check-in',
              'stake',
              'activity-chooser',
              'friend-watchers',
              'invite',
              'invite-code',
              'upgrade',
            ].map(name => (
              <Stack.Screen
                key={name}
                name={name}
                options={{ presentation: 'formSheet', sheetAllowedDetents: [0.5, 1], sheetGrabberVisible: true }}
              />
            ))}
          </Stack>
        )}
      </SheetHost>
    </Login.Provider>
  );
}
