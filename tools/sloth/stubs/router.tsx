import { createContext, type ReactNode, useContext, useEffect, useMemo, useSyncExternalStore } from 'react';

// A small stack in place of Expo Router: pushed screens are the app's own.
type Params = Record<string, string | undefined>;
type Route = { key: string; name: string; params: Params };
let routes: Route[] = [];
let next = 0;
const listeners = new Set<() => void>();
function set(value: Route[]) {
  routes = value;
  for (const listener of listeners) listener();
}
export const reset = () => set([]);
const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
};
export const useRoutes = () => useSyncExternalStore(subscribe, () => routes);
const Current = createContext<Route | null>(null);
const Focus = createContext(true);
export function RouteView({
  route,
  focused,
  children,
}: {
  route: Route | null;
  focused: boolean;
  children: ReactNode;
}) {
  return (
    <Current.Provider value={route}>
      <Focus.Provider value={focused}>{children}</Focus.Provider>
    </Current.Provider>
  );
}
export const router = {
  push(href: string | { pathname: string; params?: Params }) {
    const to = typeof href === 'string' ? { pathname: href } : href;
    set([
      ...routes,
      {
        key: String(++next),
        name: to.pathname.slice(1),
        params: ('params' in to && to.params) || {},
      },
    ]);
  },
  navigate() {},
  replace() {},
  canGoBack: () => routes.length > 0,
  back: () => set(routes.slice(0, -1)),
};
export const useRouter = () => router;
export const usePreventRemove = () => {};
export const useLocalSearchParams = () => useContext(Current)?.params ?? {};
export const useGlobalSearchParams = useLocalSearchParams;
export const useIsFocused = () => useContext(Focus);
export const usePathname = () => `/${useRoutes().at(-1)?.name ?? ''}`;
export const useSegments = () => [];
export const useNavigation = () => ({ addListener: () => () => {} });
export function useFocusEffect(effect: () => undefined | (() => void)) {
  const focused = useIsFocused();
  useEffect(() => (focused ? effect() : undefined), [effect, focused]);
}
export function useRootNavigationState() {
  const list = useRoutes();
  return useMemo(() => ({ routes: list }), [list]);
}
export const Stack = Object.assign(({ children }: { children?: ReactNode }) => children, { Screen: () => null });
export const Tabs = Stack;
