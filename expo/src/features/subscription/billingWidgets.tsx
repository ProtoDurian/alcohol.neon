import type { ReactNode } from 'react';
import { Linking, ScrollView, Text, View } from 'react-native';
import { SafeAreaView, useSafeAreaInsets } from 'react-native-safe-area-context';
import { useSession } from '../../session/hooks';
import { hand, textTheme, usePaper } from '../../theme';
import {
  AmbientBackdrop,
  Glass,
  GlassBanner,
  GlassIconButton,
  GlassTextButton,
  isCupertino,
  LoadingRing,
  PageBack,
  PaperCard,
  useNavigation,
  useSheets,
  WispPicture,
} from '../../ui';
import { Icon } from '../profile/icons';
export type WispPose = 'cheer' | 'hello' | 'nap' | 'puzzled' | 'search' | 'sit' | 'wave';
/** A small sheet: Wisp's picture, the words, then the buttons. */
export function BillingSheet({
  pose,
  title,
  body,
  more = [],
  children,
}: {
  pose: WispPose;
  title: string;
  body: string;
  more?: { text: string; size?: number; strong?: boolean }[];
  children: ReactNode;
}) {
  const p = usePaper();
  return (
    <View style={{ paddingHorizontal: 22, paddingBottom: 8 }}>
      <WispPicture pose={pose} height={172} />
      <Text
        style={{
          marginTop: 8,
          fontSize: 22,
          lineHeight: 28,
          letterSpacing: -0.4,
          fontWeight: '700',
          color: p.ink,
          textAlign: 'center',
        }}
      >
        {title}
      </Text>
      {[{ text: body, size: 17, strong: false }, ...more].map(({ text, size = 14, strong }, i) => (
        <Text
          key={text}
          style={{
            marginTop: 8,
            fontSize: size,
            lineHeight: (size * 10) / 7,
            letterSpacing: -0.1,
            fontWeight: strong ? '600' : '400',
            color: strong ? p.accent : i ? p.ink : p.muted,
            textAlign: 'center',
          }}
        >
          {text}
        </Text>
      ))}
      <View style={{ marginTop: 16 }}>{children}</View>
    </View>
  );
}
export function BillingTextButton({
  label,
  muted = true,
  onPressed,
}: {
  label: string;
  muted?: boolean;
  onPressed?: () => void;
}) {
  return <GlassTextButton label={label} muted={muted} onPressed={onPressed} />;
}
export function BillingMessagePage({
  wisp,
  title,
  body,
  happy = false,
  busy = false,
  back = true,
  ticks = [],
  note,
  actions,
}: {
  wisp: WispPose;
  title: string;
  body: string;
  happy?: boolean;
  busy?: boolean;
  back?: boolean;
  ticks?: string[];
  note?: string | null;
  actions?: ReactNode;
}) {
  const p = usePaper(),
    nav = useNavigation(),
    { top } = useSafeAreaInsets();
  return (
    <AmbientBackdrop>
      <SafeAreaView style={{ flex: 1 }}>
        {back && (
          <View
            style={{ position: 'absolute', top, left: isCupertino() ? 16 : 4, height: 56, justifyContent: 'center' }}
          >
            <PageBack onTap={() => nav.pop()} />
          </View>
        )}
        <ScrollView
          style={{ marginTop: 56 }}
          contentContainerStyle={{ flexGrow: 1, justifyContent: 'center', paddingHorizontal: 16, paddingBottom: 24 }}
        >
          {/* He stands behind the card's top edge. The move takes no room, or the whole block sits 7 too high. */}
          <View style={{ transform: [{ translateY: wisp === 'nap' ? 20 : 14 }] }}>
            <WispPicture pose={wisp} height={wisp === 'nap' ? 150 : 200} />
          </View>
          <Glass radius={28}>
            <View style={{ gap: 8, paddingHorizontal: 20, paddingTop: 30, paddingBottom: 14 }}>
              <Text
                style={[
                  {
                    fontSize: 23,
                    lineHeight: 27.6,
                    letterSpacing: -0.4,
                    textAlign: 'center',
                    fontWeight: '700',
                    color: p.ink,
                  },
                  happy && { ...hand, fontSize: 36, lineHeight: 37.8 },
                ]}
              >
                {title}
              </Text>
              <Text
                style={{ fontSize: 17, lineHeight: 25.5, letterSpacing: -0.2, textAlign: 'center', color: p.muted }}
              >
                {body}
              </Text>
              {busy && (
                <View style={{ height: 26, marginTop: 4, marginBottom: 8, justifyContent: 'center' }}>
                  <LoadingRing size={26} stroke={2.5} color={p.accent} />
                </View>
              )}
              {ticks.length > 0 && (
                <View style={{ marginTop: 6 }}>
                  {ticks.map(tick => (
                    <View
                      key={tick}
                      style={{
                        flexDirection: 'row',
                        alignItems: 'center',
                        gap: 12,
                        paddingHorizontal: 6,
                        paddingVertical: 9,
                      }}
                    >
                      <Icon name="checkRound" size={22} color={p.accent} />
                      <Text style={[textTheme.bodyMedium, { flex: 1, color: p.ink }]}>{tick}</Text>
                    </View>
                  ))}
                </View>
              )}
              {note && (
                <Text style={[textTheme.bodyMedium, { marginTop: 2, textAlign: 'center', color: p.ink }]}>{note}</Text>
              )}
              {actions && <View style={{ marginTop: 10 }}>{actions}</View>}
            </View>
          </Glass>
        </ScrollView>
      </SafeAreaView>
    </AmbientBackdrop>
  );
}
export function StatusCard({
  title,
  body,
  wisp,
  warn,
  action,
  onClose,
}: {
  title: string;
  body: string;
  wisp?: WispPose;
  warn?: boolean;
  action?: ReactNode;
  onClose?: () => void;
}) {
  const p = usePaper();
  return (
    <PaperCard padding={16} gradient={[p.sheet, p.sheet, warn ? '#ff9a4d3d' : p.pop]}>
      <View style={{ flexDirection: 'row', gap: 8, alignItems: 'center' }}>
        <View style={{ flex: 1, gap: 4 }}>
          <Text style={{ fontSize: 18, color: p.ink, fontWeight: '700' }}>{title}</Text>
          <Text style={{ fontSize: 16, color: p.ink }}>{body}</Text>
        </View>
        {wisp && (
          <View style={{ width: 104 }}>
            <WispPicture pose={wisp} height={104} />
          </View>
        )}
        {onClose && (
          <GlassIconButton label="Close" icon={<Text style={{ fontSize: 20, color: p.ink }}>×</Text>} onTap={onClose} />
        )}
      </View>
      {action && <View style={{ marginTop: 14 }}>{action}</View>}
    </PaperCard>
  );
}
export function BillingBanner({
  title,
  body,
  error,
  onClose,
}: {
  title: string;
  body?: string;
  error?: boolean;
  onClose?: () => void;
}) {
  return (
    <GlassBanner
      title={title}
      body={body}
      error={error}
      action={onClose ? <GlassTextButton label="Close" onPressed={onClose} /> : undefined}
    />
  );
}
export async function openOutside(url: string) {
  try {
    await Linking.openURL(url);
  } catch {
    return false;
  }
  return true;
}
export function LegalLinks({ onRestore }: { onRestore?: () => void }) {
  const p = usePaper();
  const links = [
    ...(onRestore ? [{ label: 'Restore', hint: 'Restore purchases', onTap: onRestore }] : []),
    { label: 'Terms', hint: 'Terms of Use', onTap: () => openOutside('https://lazytax.club/legal/terms') },
    { label: 'Privacy', hint: 'Privacy Policy', onTap: () => openOutside('https://lazytax.club/legal/privacy') },
  ];
  return (
    <View style={{ flexDirection: 'row', alignItems: 'center', justifyContent: 'center', flexWrap: 'wrap' }}>
      {links.map(({ label, hint, onTap }, i) => (
        <View key={label} style={{ flexDirection: 'row', alignItems: 'center' }}>
          {i > 0 && <Text style={{ color: p.muted }}>·</Text>}
          <Text
            accessibilityRole="link"
            accessibilityLabel={hint}
            onPress={onTap}
            style={{ color: p.muted, paddingVertical: 12, paddingHorizontal: 10, fontSize: 14, lineHeight: 20 }}
          >
            {label}
          </Text>
        </View>
      ))}
    </View>
  );
}
export function useSwitchAccount() {
  const session = useSession(),
    sheets = useSheets(),
    nav = useNavigation();
  return async () => {
    const ok = await sheets.showGlassConfirm({
      title: 'Switch account?',
      message: 'You will be signed out. Then sign in to the other account.',
      confirmLabel: 'Sign out',
      destructive: false,
    });
    if (ok) {
      nav.selectTab('today');
      await session.auth.signOut();
    }
  };
}
