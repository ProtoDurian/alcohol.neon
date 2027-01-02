import { Linking, Text, View } from 'react-native';
import { textTheme, usePaper } from '../../theme';
import { Glass, GlassFooter, GlassPage, GlassPill, Pressable, useNavigation } from '../../ui';
import { Icon, type IconName } from '../profile/icons';

export function StravaGlyph() {
  return (
    <View
      style={{
        width: 52,
        height: 52,
        borderRadius: 26,
        backgroundColor: '#fc4c0226',
        alignItems: 'center',
        justifyContent: 'center',
        marginBottom: 14,
      }}
    >
      <Icon name="run" size={26} color="#fc4c02" />
    </View>
  );
}

export function ConnectWithStrava({ connect }: { connect?: () => void }) {
  return (
    <Pressable
      label="Connect with Strava"
      onTap={connect}
      style={{
        height: 48,
        backgroundColor: connect ? '#fc4c02' : '#fc4c0280',
        borderRadius: 6,
        alignItems: 'center',
        justifyContent: 'center',
      }}
    >
      <Text style={{ fontWeight: '700', fontSize: 16, lineHeight: 16, color: connect ? 'white' : '#ffffffb3' }}>
        Connect with Strava
      </Text>
    </Pressable>
  );
}
function ConsentPoint({ icon, title, subtitle }: { icon: IconName; title: string; subtitle: string }) {
  const p = usePaper();
  return (
    <View style={{ flexDirection: 'row', paddingHorizontal: 16, paddingTop: 14, gap: 14 }}>
      <Icon name={icon} size={22} color={p.muted} />
      <View style={{ flex: 1, gap: 2 }}>
        <Text style={[textTheme.bodyLarge, { color: p.ink, fontWeight: '600' }]}>{title}</Text>
        <Text style={[textTheme.bodyMedium, { color: p.muted, minHeight: 56 }]}>{subtitle}</Text>
      </View>
    </View>
  );
}

export default function StravaConsent() {
  const nav = useNavigation();
  const p = usePaper();
  function open(url: string) {
    Linking.openURL(url).catch(() => {});
  }
  return (
    <GlassPage title="Connect Strava" dock={<ConnectWithStrava connect={() => nav.pop(true)} />}>
      <Glass padding={18} style={{ marginTop: 4 }}>
        <StravaGlyph />
        <Text style={[textTheme.headlineSmall, { fontWeight: '700', color: p.ink }]}>Before you connect</Text>
        <Text style={[textTheme.bodyMedium, { color: p.muted, marginTop: 6 }]}>
          LazyTax uses Strava only to check off the habits you bind to it.
        </Text>
      </Glass>
      <Glass style={{ marginTop: 8 }}>
        <View style={{ paddingBottom: 16 }}>
          <ConsentPoint
            icon="eye"
            title="What we read"
            subtitle="The sport, start time, title, distance and moving time of each activity. Not routes, maps or photos. Activities typed in by hand don’t count."
          />
          <ConsentPoint
            icon="friends"
            title="What friends see"
            subtitle="Nothing from Strava. Friends you tell about a habit only hear that you missed it."
          />
          <ConsentPoint
            icon="unlink"
            title="Disconnect any time"
            subtitle="In Profile → Strava, or remove LazyTax in Strava under Settings → My Apps. Your Strava habits go back to manual check-in."
          />
          <ConsentPoint
            icon="trash"
            title="Deleting your data"
            subtitle="Disconnecting deletes your Strava data from LazyTax straight away, and so does deleting your LazyTax account. To ask for deletion any other way, email support@lazytax.club."
          />
        </View>
      </Glass>
      <GlassFooter text="Strava’s own terms and privacy policy apply to your Strava account." />
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8, marginTop: 12, paddingHorizontal: 4 }}>
        <GlassPill
          label="Email support"
          icon={<Icon name="mailOutline" size={18} />}
          on={false}
          onTap={() => open('mailto:support@lazytax.club')}
        />
        <GlassPill
          label="Strava terms"
          icon={<Icon name="openInNew" size={18} />}
          on={false}
          onTap={() => open('https://www.strava.com/legal/terms')}
        />
        <GlassPill
          label="Strava privacy"
          icon={<Icon name="openInNew" size={18} />}
          on={false}
          onTap={() => open('https://www.strava.com/legal/privacy')}
        />
      </View>
    </GlassPage>
  );
}
