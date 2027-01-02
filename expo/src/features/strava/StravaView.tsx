import { useCallback, useEffect, useState } from 'react';
import { AppState, Linking, Text, View } from 'react-native';
import type { StravaConnectionRes, StravaConnectUrlRes } from '../../api/zinc';
import { Problem } from '../../core/problem';
import { useSession } from '../../session/hooks';
import { textTheme, usePaper } from '../../theme';
import {
  AppLoader,
  ErrorCard,
  ErrorPage,
  Glass,
  GlassBanner,
  GlassFooter,
  GlassPage,
  GlassRow,
  GlassSection,
  GlassTextButton,
  LoadingRing,
  useNavigation,
  useSheets,
} from '../../ui';
import { Icon } from '../profile/icons';
import { tierMeets } from '../subscription/tier';
import { ConnectWithStrava, StravaGlyph } from './StravaConsent';
import { messages, onStravaResult } from './stravaLink';

async function authorize(urls: StravaConnectUrlRes) {
  try {
    if (urls.appUrl?.startsWith('strava://') && (await Linking.canOpenURL(urls.appUrl))) {
      await Linking.openURL(urls.appUrl);
      return;
    }
    if (!urls.url?.startsWith('https://'))
      return Problem.local('The server returned an unusable Strava link.', { type: 'neon:handoff' });
    await Linking.openURL(urls.url);
  } catch (error) {
    return Problem.local('Could not open Strava', { type: 'neon:handoff', detail: String(error) });
  }
}
export default function StravaView() {
  const session = useSession();
  const uid = session.userId;
  const p = usePaper();
  const nav = useNavigation();
  const sheets = useSheets();
  const [status, setStatus] = useState<StravaConnectionRes | Problem>();
  const [tier, setTier] = useState<string>();
  const [busy, setBusy] = useState(false);
  const [waiting, setWaiting] = useState(false);
  const [result, setResult] = useState<keyof typeof messages>();
  const [error, setError] = useState<Problem>();
  const [disconnecting, setDisconnecting] = useState(false);
  const load = useCallback(async () => {
    if (!uid) return;
    const [connection, sub] = await Promise.all([session.strava.status(uid), session.subscriptions.current(uid)]);
    if (sub.ok) setTier(sub.value.tier ?? undefined);
    setStatus(connection.ok ? connection.value : connection.problem);
    if (connection.ok && connection.value.connected) setWaiting(false);
  }, [session, uid]);
  useEffect(() => {
    void load();
    const sub = AppState.addEventListener('change', state => {
      if (state === 'active') void load();
    });
    const unsubscribe = onStravaResult(value => {
      setResult(value);
      setError(undefined);
      setWaiting(false);
      void load();
    });
    return () => {
      unsubscribe();
      sub.remove();
    };
  }, [load]);
  async function connect() {
    if (!uid || busy || !(await nav.open<boolean>('strava-consent'))) return;
    setBusy(true);
    setError(undefined);
    setDisconnecting(false);
    setResult(undefined);
    const res = await session.strava.connectUrl(uid);
    if (res.ok) setWaiting(true);
    const problem = res.ok ? await authorize(res.value) : res.problem;
    if (problem) {
      setWaiting(false);
      setError(problem);
    }
    setBusy(false);
  }
  async function disconnect() {
    if (
      !uid ||
      busy ||
      !(await sheets.showGlassConfirm({
        title: 'Disconnect Strava?',
        message:
          'LazyTax is removed from your Strava account and your Strava data is deleted from LazyTax. Habits that used Strava go back to manual check-in. Days already completed stay completed.',
        confirmLabel: 'Disconnect',
      }))
    )
      return;
    setBusy(true);
    setError(undefined);
    setDisconnecting(true);
    setResult(undefined);
    const res = await session.strava.disconnect(uid);
    setBusy(false);
    if (!res.ok) return setError(res.problem);
    sheets.showGlassToast('Strava disconnected');
    void load();
  }
  const connected = status && !(status instanceof Problem) && status.connected;
  const allowed = tierMeets(tier, 'pro');
  return (
    <GlassPage title="Strava" onRefresh={load}>
      {!status ? (
        <View style={{ height: 320 }}>
          <AppLoader />
        </View>
      ) : status instanceof Problem ? (
        status.status === 404 ? (
          <View style={{ paddingTop: 8 }}>
            <GlassBanner
              icon={<Icon name="run" color={p.muted} size={24} />}
              title="Strava isn’t available yet"
              body="Check back soon."
            />
          </View>
        ) : (
          <ErrorPage problem={status} screen="strava" doing="open Strava" onRetry={load} />
        )
      ) : (
        <>
          {result && (
            <GlassBanner
              title={messages[result]}
              error={result !== 'connected'}
              action={<GlassTextButton label="Dismiss" onPressed={() => setResult(undefined)} />}
            />
          )}
          {error && (
            <ErrorCard
              problem={error}
              screen="strava"
              doing={disconnecting ? 'disconnect Strava' : 'connect Strava'}
              thing="Strava"
              onRetry={disconnecting ? disconnect : connect}
              onDismiss={() => setError(undefined)}
            />
          )}
          <Glass padding={18} style={{ marginTop: 4 }}>
            <StravaGlyph />
            <Text style={[textTheme.labelLarge, { fontWeight: '600', color: connected ? p.accent : p.muted }]}>
              {connected ? 'Connected' : 'Not connected'}
              {connected && status.connectedAtUtc
                ? ` · Since ${status.connectedAtUtc.toLocaleDateString(undefined, { dateStyle: 'medium' })}`
                : ''}
            </Text>
            <Text style={[textTheme.headlineSmall, { fontWeight: '700', color: p.ink, marginTop: 4 }]}>
              {connected ? 'Habits check themselves off' : 'Complete habits with Strava'}
            </Text>
            <Text style={[textTheme.bodyMedium, { color: p.muted, marginTop: 6 }]}>
              {connected
                ? 'Choose which habits use Strava in each habit’s settings. You can still check in by hand.'
                : 'Bind a habit to Strava and it checks itself off when you record a matching activity. You can still check in by hand.'}
            </Text>
            {!connected && allowed && (
              <View style={{ marginTop: 16 }}>
                <ConnectWithStrava connect={busy ? undefined : connect} />
              </View>
            )}
            {waiting && <GlassFooter text="Finish in Strava, then come back here." />}
            {busy && <LoadingRing size={20} stroke={2} style={{ marginTop: 12 }} />}
          </Glass>
          {!connected && !allowed && (
            <GlassSection title="Plan">
              <GlassRow
                leading={<Icon name="lock" size={24} color={p.ink} />}
                title="Part of Pro and Ultimate"
                subtitle="You’re on the Free plan. Upgrade to complete habits with Strava."
                onTap={async () => {
                  await nav.open('subscription');
                  void load();
                }}
              />
            </GlassSection>
          )}
          <GlassFooter text="LazyTax reads the sport, start time, title, distance and moving time of your Strava activities and never shows Strava details to your friends. Disconnecting deletes your Strava data from LazyTax." />
          {connected && (
            <Glass style={{ marginTop: 20 }}>
              <GlassRow
                leading={<Icon name="unlink" size={24} color={p.ink} />}
                title="Disconnect Strava"
                destructive
                chevron={false}
                onTap={busy ? undefined : disconnect}
              />
            </Glass>
          )}
        </>
      )}
    </GlassPage>
  );
}
