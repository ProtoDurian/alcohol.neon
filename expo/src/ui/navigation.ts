import { type Href, useLocalSearchParams, useRouter } from 'expo-router';
import { useEffect, useMemo } from 'react';
import type { Navigation, Params, Screen } from './types';

type Entry = { params: Params; settle?: (value: unknown) => void };
const entries = new Map<string, Entry>();
let next = 0;
export function useNavigation(): Navigation {
  const router = useRouter();
  const { entry } = useLocalSearchParams<{ entry?: string }>();
  return useMemo(() => {
    function push(screen: Screen, params: Params = {}, settle?: Entry['settle']) {
      const id = String(++next);
      entries.set(id, { params, settle });
      router.push({ pathname: screen === 'today' ? '/' : `/${screen}`, params: { entry: id } } as Href);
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
  const { entry } = useLocalSearchParams<{ entry?: string }>();
  return (entry ? (entries.get(entry)?.params ?? {}) : {}) as T;
}
export function useScreenLifetime() {
  const { entry } = useLocalSearchParams<{ entry?: string }>();
  useEffect(
    () => () => {
      if (!entry) return;
      entries.get(entry)?.settle?.(undefined);
      entries.delete(entry);
    },
    [entry],
  );
}
