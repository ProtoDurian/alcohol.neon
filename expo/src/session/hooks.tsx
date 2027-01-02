// fallow-ignore-file unused-file
import { createContext, type ReactNode, useContext, useEffect, useState, useSyncExternalStore } from 'react';
import { AppState } from 'react-native';
import type { useAuth } from '../auth/SignIn';
import { QuestsFeature, StakesFeature } from '../config/features';
import { LaunchTimeline } from '../core/launchTimeline';
import { SessionController } from './controller';

const SessionContext = createContext<SessionController | null>(null);
const features = [StakesFeature, QuestsFeature];
function observeFeatures(listener: () => void) {
  const stop = features.map(feature => feature.subscribe(listener));
  return () => {
    for (const unsubscribe of stop) unsubscribe();
  };
}
function featureSnapshot() {
  return features.map(feature => (feature.known ? String(feature.value) : 'unknown')).join(',');
}
export function useFeatures() {
  useSyncExternalStore(observeFeatures, featureSnapshot);
  return {
    stakes: StakesFeature.value,
    quests: QuestsFeature.value,
    stakesKnown: StakesFeature.known,
    questsKnown: QuestsFeature.known,
  };
}
export function SessionProvider({ login, children }: { login: ReturnType<typeof useAuth>; children: ReactNode }) {
  const [session] = useState(() => new SessionController(login.auth));
  useEffect(() => {
    LaunchTimeline.start();
    session.start();
    let active = true;
    const refresh = async () => {
      await Promise.all(features.map(feature => feature.load()));
      if (active) await Promise.all(features.map(feature => feature.refresh(session.api)));
    };
    void refresh();
    const subscription = AppState.addEventListener('change', state => {
      if (state !== 'active') return;
      void session.api.warmUp();
      void refresh();
      if (session.phase === 'ready') void session.syncDeviceTimezone();
    });
    return () => {
      active = false;
      subscription.remove();
      session.dispose();
    };
  }, [session]);
  return <SessionContext.Provider value={session}>{children}</SessionContext.Provider>;
}
export function useSession() {
  const session = useContext(SessionContext);
  if (!session) throw new Error('SessionProvider is required');
  useSyncExternalStore(session.subscribe, session.snapshot);
  return session;
}
