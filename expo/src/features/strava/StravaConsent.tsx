import { Linking, Text, View } from 'react-native';
import { usePaper } from '../../theme';
import { Glass, GlassFooter, GlassPage, GlassPill, GlassRow, GlassSection, Pressable, useNavigation } from '../../ui';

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
      <Text style={{ fontWeight: '700', fontSize: 16, color: 'white' }}>Connect with Strava</Text>
    </Pressable>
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
      <Glass padding={18}>
        <Text style={{ fontSize: 24, fontWeight: '700', color: p.ink }}>Before you connect</Text>
        <Text style={{ color: p.muted, marginTop: 6 }}>
          LazyTax uses Strava only to check off the habits you bind to it.
        </Text>
      </Glass>
      <GlassSection>
        <GlassRow
          title="What we read"
          subtitle="The sport, start time, title, distance and moving time of each activity. Not routes, maps or photos. Activities typed in by hand don’t count."
        />
        <GlassRow
          title="What friends see"
          subtitle="Nothing from Strava. Friends you tell about a habit only hear that you missed it. In a quest they see only Done or Not yet, and only if you say yes."
        />
        <GlassRow
          title="Disconnect any time"
          subtitle="In Profile → Strava, or remove LazyTax in Strava under Settings → My Apps. Your Strava habits go back to manual check-in."
        />
        <GlassRow
          title="Deleting your data"
          subtitle="Disconnecting deletes your Strava data from LazyTax straight away, and so does deleting your LazyTax account. To ask for deletion any other way, email support@lazytax.club."
        />
      </GlassSection>
      <GlassFooter text="Strava’s own terms and privacy policy apply to your Strava account." />
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8, marginTop: 12 }}>
        <GlassPill label="Email support" on={false} onTap={() => open('mailto:support@lazytax.club')} />
        <GlassPill label="Strava terms" on={false} onTap={() => open('https://www.strava.com/legal/terms')} />
        <GlassPill label="Strava privacy" on={false} onTap={() => open('https://www.strava.com/legal/privacy')} />
      </View>
    </GlassPage>
  );
}
