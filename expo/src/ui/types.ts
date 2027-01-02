import type { ComponentRef, ReactNode as Node, RefObject } from 'react';
import type { StyleProp, View, ViewStyle } from 'react-native';
import type { SharedValue } from 'react-native-reanimated';
import type { paperTints } from '../theme';

export type Tap = () => void;
export type Glow = { at: [number, number]; size: [number, number]; color: string };
export type GlassTab = { icon: Node; label: string; badge?: boolean; badgeLabel?: string };
export type PaperButtonKind = 'primary' | 'secondary' | 'danger' | 'apple' | 'google' | 'email';
export type WispClip =
  | 'daydream'
  | 'butterflyFlight'
  | 'wave'
  | 'sway'
  | 'cheer'
  | 'sleepy'
  | 'crawl'
  | 'lookAround'
  | 'crawlNap'
  | 'climb'
  | 'swing'
  | 'hangNap';
export type Problem = {
  title: string;
  detail?: string | null;
  status?: number | null;
  type?: string | null;
  code?: string | null;
};
export type Screen =
  | 'today'
  | 'owed'
  | 'day'
  | 'visit'
  | 'tag-check-in'
  | 'vacations'
  | 'new-vacation'
  | 'new-habit'
  | 'edit-habit'
  | 'habit-picture'
  | 'stake'
  | 'tap-complete'
  | 'tag-inspector'
  | 'strava'
  | 'strava-consent'
  | 'activity-chooser'
  | 'friends'
  | 'friend-watchers'
  | 'quests'
  | 'all-quests'
  | 'quest'
  | 'quest-settings'
  | 'start-quest'
  | 'type-habit'
  | 'quest-draft'
  | 'quest-ready'
  | 'join-quest'
  | 'invite'
  | 'invite-code'
  | 'charity'
  | 'charity-picker'
  | 'charity-finder'
  | 'subscription'
  | 'change-plan'
  | 'plan-picker'
  | 'web-plans'
  | 'keep-habits'
  | 'delete-warning'
  | 'upgrade'
  | 'billing-success'
  | 'checking-purchase'
  | 'status-check'
  | 'other-account'
  | 'restore'
  | 'me'
  | 'settings'
  | 'timezone'
  | 'inbox'
  | 'dev-config'
  | 'flight-demo'
  | 'wisp-gallery';
export type Params = Record<string, unknown>;
export type Navigation = {
  push: (screen: Screen, params?: Params) => void;
  pop: (value?: unknown) => void;
  open: <T = unknown>(screen: Screen, params?: Params) => Promise<T | undefined>;
  selectTab: (tab: 'today' | 'friends' | 'me') => void;
};
export type Confirm = {
  title: string;
  message: string;
  confirmLabel: string;
  cancelLabel?: string;
  destructive?: boolean;
};
export type Sheets = {
  showGlassModal: <T = unknown>(child: Node) => Promise<T | undefined>;
  showGlassSheet: <T = unknown>(
    child: Node,
    options?: { dismissible?: boolean; radius?: number },
  ) => Promise<T | undefined>;
  showGlassConfirm: (options: Confirm) => Promise<boolean>;
  showGlassToast: (text: string, duration?: number) => void;
  showToast: (text: string, options?: { action?: Tap; actionLabel?: string; scenario?: string }) => void;
  showErrorSheet: (options: ErrorCardProps) => Promise<void>;
  showErrorToast: (options: ErrorCardProps) => void;
  close: (value?: unknown) => void;
};

export type AmbientBackdropProps = { children: Node; accent?: string; glows?: Glow[] };
export type PaperProps = { children?: Node };
export type GlassProps = {
  children: Node;
  radius?: number;
  padding?: number;
  blur?: boolean;
  strong?: boolean;
  soft?: boolean;
  style?: StyleProp<ViewStyle>;
};
export type PaperCardProps = {
  children: Node;
  radius?: number;
  padding?: number;
  gradient?: string[];
  color?: string;
  style?: StyleProp<ViewStyle>;
};
export type PaperTileProps = { icon: Node; tint: keyof typeof paperTints };
export type ProgressRingProps = {
  value: number;
  size?: number;
  stroke?: number;
  track?: string;
  child?: Node;
  children?: Node;
};
export type AppearProps = { index?: number; sliver?: boolean; children: Node };
export type PressableProps = {
  children: Node;
  onTap?: Tap;
  scale?: number;
  label?: string;
  onLongPress?: Tap;
  style?: StyleProp<ViewStyle>;
};
export type GlassPageProps = {
  title: string;
  children: Node;
  modal?: boolean;
  tab?: boolean;
  dock?: Node;
  floatingActionButton?: Node;
  actions?: Node;
  footer?: Node;
  onRefresh?: () => Promise<void>;
  onBack?: Tap;
  onTitleLongPress?: Tap;
};
export type GlassIconButtonProps = { icon: Node; label: string; onTap: Tap; size?: number; dimension?: number };
export type GlassTabBarProps = { tabs: GlassTab[]; index: number; onTap: (index: number) => void };
export type GlassSectionProps = {
  title?: string;
  children: Node;
  footer?: string;
  dividerIndent?: number;
  raised?: boolean;
  card?: (card: Node) => Node;
};
export type PaperRowsProps = { children: Node };
export type GlassHeadingProps = { text: string; link?: boolean };
export type GlassFooterProps = { text: string; large?: boolean };
export type GlassRowProps = {
  title: string;
  leading?: Node;
  subtitle?: string;
  value?: string;
  trailing?: Node;
  onTap?: Tap;
  destructive?: boolean;
  accent?: boolean;
  valueOwed?: boolean;
  centered?: boolean;
  chevron?: boolean;
  badgeLabel?: string;
};
export type BadgeDotProps = { label?: string };
export type GlassCardProps = { children: Node };
export type IconTileProps = { icon: Node; color: string };
export type GlassSwitchProps = { value: boolean; onChanged?: (value: boolean) => void };
export type GlassButtonProps = {
  label: string;
  onPressed?: Tap;
  busy?: boolean;
  compact?: boolean;
  secondary?: boolean;
};
export type GlassTextButtonProps = { label: string; onPressed?: Tap; muted?: boolean; destructive?: boolean };
export type GlassMessageProps = {
  icon?: Node;
  tint?: string;
  visual?: Node;
  title: string;
  body?: string;
  actions?: Node;
};
export type GlassMessageScreenProps = { message: Node };
export type GlassBannerProps = { icon?: Node; title: string; body?: string; action?: Node; error?: boolean };
export type GlassSearchFieldProps = {
  hint: string;
  onChanged: (value: string) => void;
  autofocus?: boolean;
  value?: string;
};
export type GlassPillProps = { label: string; on: boolean; icon?: Node; onTap: Tap };
export type PaperButtonProps = {
  label: string;
  onPressed?: Tap;
  busy?: boolean;
  kind?: PaperButtonKind;
  small?: boolean;
  external?: boolean;
  icon?: Node;
  leading?: Node;
  semanticLabel?: string;
  expand?: boolean;
  offInk?: string;
};
export type ErrorCardProps = {
  problem: Problem;
  screen: string;
  doing?: string;
  thing?: string;
  name?: string;
  onRetry?: Tap;
  onDismiss?: Tap;
  actions?: Record<string, Tap>;
  actionLabel?: string;
};
export type ErrorPageProps = {
  problem: Problem;
  screen: string;
  doing?: string;
  thing?: string;
  name?: string;
  onRetry?: Tap;
  actions?: Record<string, Tap>;
  actionLabel?: string;
};
export type BrandMarkProps = { wisp?: number; wordmark?: number };
export type AppLoaderProps = { size?: number };
export type GlassLoadingScreenProps = { launch?: boolean };
export type WispProps = {
  clip: WispClip;
  width?: number;
  onLoop?: Tap;
  semanticLabel?: string;
  hide?: readonly string[];
  still?: boolean;
};
export type WispBranchProps = { wispLeft: number; wispWidth: number };
export type LandingProps = { width: number; still: boolean };
export type SheetFlightProps = { clock: SharedValue<number>; width: number; x: number; y: number };
export type PencilTickProps = { name: string; done: boolean; still: boolean; dark: boolean; onPress: Tap };
export type DaySheetProps = {
  page: 'day' | 'circle' | 'visit';
  done: number;
  total: number;
  still: boolean;
  close: Tap;
  target: RefObject<ComponentRef<typeof View> | null>;
};
export type FacesProps = { open: Tap };
export type HabitArtProps = { asset: number; size?: number };
