import { type Href, useLocalSearchParams, useRootNavigationState, useRouter } from 'expo-router';
import { useEffect, useMemo } from 'react';
import type { Navigation, Params, Screen } from './types';

type Entry = { seen?: boolean; params: Params; settle?: (value: unknown) => void };
const entries = new Map<string, Entry>();
let next = 0;
export function useNavigation(): Navigation {
  const router = useRouter();
  const { entry } = useLocalSearchParams<{ entry?: string }>();
  return useMemo(() => {
    function push(screen: Screen, params: Params = {}, settle?: Entry['settle']) {
      if (screen === 'friends' && typeof params.inviteCode === 'string') {
        router.navigate({ pathname: '/friends', params: { inviteCode: params.inviteCode } } as Href);
        settle?.(undefined);
        return;
      }
      if (screen === 'today' || screen === 'friends' || screen === 'me') {
        router.navigate((screen === 'today' ? '/' : `/${screen}`) as Href);
        settle?.(undefined);
        return;
      }
      const id = String(++next);
      entries.set(id, { params, settle });
      router.push({ pathname: `/${screen}`, params: { entry: id } } as Href);
    }
    return {
      push,
      open: <T>(screen: Screen, params?: Params) =>
        new Promise<T | undefined>(resolve => push(screen, params, value => resolve(value as T | undefined))),
      pop(value?: unknown) {
        if (entry) {
          entries.get(entry)?.settle?.(value);
          entries.delete(entry);
        }
        if (router.canGoBack()) router.back();
      },
      selectTab(tab) {
        router.navigate((tab === 'today' ? '/' : `/${tab}`) as Href);
      },
    };
  }, [router, entry]);
}
export function useScreenParams<T extends Params = Params>(): T {
  const { entry, inviteCode } = useLocalSearchParams<{ entry?: string; inviteCode?: string }>();
  return (entry ? (entries.get(entry)?.params ?? {}) : inviteCode ? { inviteCode } : {}) as T;
}
export function useScreenLifetime() {
  const { routes } = useRootNavigationState();
  useEffect(() => {
    const active = new Set(routes.map(route => (route.params as { entry?: string })?.entry));
    for (const [id, entry] of entries) {
      if (!entry.seen && active.has(id)) entry.seen = true;
      if (entry.seen && !active.has(id)) {
        entries.delete(id);
        entry.settle?.(undefined);
      }
    }
  }, [routes]);
}
