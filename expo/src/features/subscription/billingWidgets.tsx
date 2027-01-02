import type { ReactNode } from 'react';
import { ActivityIndicator, Image, Linking, ScrollView, Text, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { useSession } from '../../session/hooks';
import { hand, usePaper } from '../../theme';
import {
  AmbientBackdrop,
  Glass,
  GlassBanner,
  GlassIconButton,
  GlassTextButton,
  PaperCard,
  useNavigation,
  useSheets,
} from '../../ui';
import { wispPicture } from '../../ui/art';
export type WispPose = 'cheer' | 'hello' | 'nap' | 'puzzled' | 'search' | 'sit' | 'wave';
export function WispPicture({ pose, height = 200 }: { pose: WispPose; height?: number }) {
  return <Image accessible={false} source={wispPicture(pose)} resizeMode="contain" style={{ width: '100%', height }} />;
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
    nav = useNavigation();
  return (
    <AmbientBackdrop>
      <SafeAreaView style={{ flex: 1 }}>
        {back && (
          <View style={{ padding: 16, alignItems: 'flex-start' }}>
            <GlassIconButton
              label="Back"
              icon={<Text style={{ fontSize: 24, color: p.ink }}>‹</Text>}
              onTap={() => nav.pop()}
            />
          </View>
        )}
        <ScrollView
          contentContainerStyle={{ flexGrow: 1, justifyContent: 'center', paddingHorizontal: 16, paddingBottom: 24 }}
        >
          <View style={{ marginBottom: wisp === 'nap' ? -20 : -14, zIndex: 1 }}>
            <WispPicture pose={wisp} height={wisp === 'nap' ? 150 : 200} />
          </View>
          <Glass radius={28} padding={20}>
            <View style={{ gap: 10, paddingTop: 10 }}>
              <Text
                style={[
                  { fontSize: 23, textAlign: 'center', fontWeight: '700', color: p.ink },
                  happy && { ...hand, fontSize: 36 },
                ]}
              >
                {title}
              </Text>
              <Text style={{ fontSize: 17, textAlign: 'center', color: p.muted }}>{body}</Text>
              {busy && <ActivityIndicator color={p.accent} />}
              {ticks.map(tick => (
                <Text key={tick} style={{ color: p.ink, fontSize: 16, paddingVertical: 5 }}>
                  <Text style={{ color: p.accent }}>✓ </Text>
                  {tick}
                </Text>
              ))}
              {note && <Text style={{ textAlign: 'center', color: p.ink }}>{note}</Text>}
              {actions && <View style={{ marginTop: 8 }}>{actions}</View>}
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
            style={{ color: p.muted, padding: 12, fontSize: 14 }}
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
