import { applicationId, nativeApplicationVersion, nativeBuildVersion } from 'expo-application';
import * as Clipboard from 'expo-clipboard';
import Constants from 'expo-constants';
import { useEffect, useState } from 'react';
import { BackHandler, Pressable, Text, TextInput, View } from 'react-native';
import { AppConfig } from '../../config/appConfig';
import { DevOverrides } from '../../config/devOverrides';
import { landscapes } from '../../config/landscapes';
import { NotificationService } from '../../services/notificationService';
import { textTheme, usePaper } from '../../theme';
import {
  Glass,
  GlassBanner,
  GlassButton,
  GlassLoadingScreen,
  GlassPage,
  GlassRow,
  GlassSection,
  GlassTextButton,
  type Navigation,
  type Sheets,
  useNavigation,
  useSheets,
} from '../../ui';
import { Icon } from '../profile/icons';
import { buildRows, buildText } from './buildInfo';

/** Asks for the dev password, then opens the developer page. */
export async function openDevConfig(nav: Navigation, sheets: Sheets) {
  if (await sheets.showGlassSheet<boolean>(<PasswordSheet />)) nav.push('dev-config');
}

function PasswordSheet() {
  const p = usePaper();
  const sheets = useSheets();
  const [text, setText] = useState('');
  const submit = () => sheets.close(text === 'iitm');
  return (
    <View style={{ paddingHorizontal: 20, paddingBottom: 16, gap: 14 }}>
      <Text style={[textTheme.titleLarge, { fontWeight: '700', color: p.ink }]}>Developer access</Text>
      <Glass radius={14} padding={0}>
        <TextInput
          value={text}
          onChangeText={setText}
          placeholder="Password"
          placeholderTextColor={p.muted}
          secureTextEntry
          autoFocus
          autoCorrect={false}
          onSubmitEditing={submit}
          style={{ paddingHorizontal: 14, paddingVertical: 12, color: p.ink }}
        />
      </Glass>
      <GlassButton label="Enter" onPressed={submit} />
    </View>
  );
}

// Override key -> label. A blank field means the landscape's own value.
const fields = {
  logtoEndpoint: 'Logto endpoint',
  logtoAppId: 'Logto app id',
  zincBaseUrl: 'Zinc base URL',
  zincResource: 'Zinc API resource',
  airwallexEnv: 'Airwallex env',
  redirectUri: 'Redirect URI',
} as const;

function LandscapeSheet({ selected }: { selected: string | null }) {
  const p = usePaper();
  const sheets = useSheets();
  return (
    <View style={{ paddingHorizontal: 16, paddingBottom: 16 }}>
      <Text style={[textTheme.titleLarge, { fontWeight: '700', color: p.ink, paddingHorizontal: 4 }]}>Landscape</Text>
      <GlassSection dividerIndent={16}>
        {[null, ...Object.keys(landscapes)].map(l => (
          <GlassRow
            key={l ?? 'auto'}
            title={l ?? 'Auto (bundle id)'}
            chevron={false}
            trailing={l === selected ? <Icon name="check" color={p.accent} /> : undefined}
            onTap={() => sheets.close({ picked: l })}
          />
        ))}
      </GlassSection>
    </View>
  );
}

/** Which build is installed. A tap copies it. */
function Build() {
  const p = usePaper();
  const sheets = useSheets();
  const rows = buildRows(
    { version: nativeApplicationVersion, build: nativeBuildVersion, id: applicationId },
    Constants.expoConfig?.extra?.build,
  );
  async function copy() {
    await Clipboard.setStringAsync(buildText(rows));
    sheets.showGlassToast('Build copied');
  }
  return (
    <GlassSection title="Build" footer="Tap to copy.">
      <Pressable
        accessibilityRole="button"
        accessibilityHint="Copies all of it"
        onPress={() => void copy()}
        style={{ paddingHorizontal: 16, paddingVertical: 10, gap: 6 }}
      >
        {rows.map(({ label, value }) => (
          <View key={label} style={{ flexDirection: 'row', gap: 12 }}>
            <Text style={[textTheme.bodyMedium, { color: p.muted }]}>{label}</Text>
            <Text style={[textTheme.bodyMedium, { flex: 1, color: p.ink, textAlign: 'right' }]}>{value}</Text>
          </View>
        ))}
      </Pressable>
    </GlassSection>
  );
}

/**
 * The hidden developer page: the build, the active config, and overrides that apply on the
 * next start.
 */
export function DevConfigView() {
  const p = usePaper();
  const nav = useNavigation();
  const sheets = useSheets();
  const [landscape, setLandscape] = useState<string | null>(null);
  const [values, setValues] = useState<Record<string, string>>({});
  const [loaded, setLoaded] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  useEffect(() => {
    void DevOverrides.load().then(saved => {
      setLandscape(saved.landscape ?? null);
      setValues(saved.fields);
      setLoaded(true);
    });
  }, []);
  if (!loaded) return <GlassLoadingScreen />;
  const c = AppConfig.current;

  async function save() {
    const kept = Object.fromEntries(
      Object.entries(values)
        .map(([k, v]) => [k, v.trim()])
        .filter(([, v]) => v),
    );
    await new DevOverrides(landscape, kept).save();
    setNotice('Saved. Restart the app to apply.');
  }
  async function reset() {
    const ok = await sheets.showGlassConfirm({
      title: 'Reset overrides?',
      message: 'Every override is cleared, and the app goes back to the config from its bundle id after a restart.',
      confirmLabel: 'Reset',
    });
    if (!ok) return;
    await DevOverrides.clear();
    setValues({});
    setLandscape(null);
    setNotice('Overrides cleared. Restart the app to apply.');
  }
  async function pick() {
    const answer = await sheets.showGlassSheet<{ picked: string | null }>(<LandscapeSheet selected={landscape} />);
    if (answer) setLandscape(answer.picked);
  }
  async function testNotification() {
    await NotificationService.instance.showNow();
    sheets.showGlassToast('Test notification sent');
  }

  const active = [
    ['Landscape', c.landscape],
    ['Logto endpoint', c.logtoEndpoint],
    ['Logto app id', c.logtoAppId],
    ['Zinc base URL', c.zincBaseUrl],
    ['Zinc resource', c.zincResource || '(none)'],
    ['Airwallex env', c.airwallexEnv],
    ['Redirect URI', c.redirectUri],
    ['Scopes', c.scopes.join(' ')],
  ];
  return (
    <GlassPage title="Developer" dock={<GlassButton label="Save" onPressed={() => void save()} />}>
      {notice && (
        <GlassBanner
          title={notice}
          action={<GlassTextButton label="Close app" onPressed={() => BackHandler.exitApp()} />}
        />
      )}
      <Build />
      <GlassSection title="Active" dividerIndent={16}>
        {active.map(([label, value]) => (
          <View key={label} style={{ paddingHorizontal: 16, paddingVertical: 10 }}>
            <Text style={[textTheme.labelMedium, { color: p.muted }]}>{label}</Text>
            <Text selectable style={[textTheme.bodyMedium, { color: p.ink, marginTop: 2 }]}>
              {value}
            </Text>
          </View>
        ))}
      </GlassSection>
      <GlassSection
        title="Overrides"
        footer="Restart the app to apply. A blank field uses the landscape default, shown greyed out."
        dividerIndent={16}
      >
        <GlassRow title="Landscape" value={landscape ?? 'Auto (bundle id)'} chevron onTap={() => void pick()} />
        {Object.entries(fields).map(([key, label]) => (
          <View key={key} style={{ paddingHorizontal: 16, paddingTop: 10 }}>
            <Text style={[textTheme.labelMedium, { color: p.muted }]}>{label}</Text>
            <TextInput
              accessibilityLabel={label}
              value={values[key] ?? ''}
              onChangeText={v => setValues(old => ({ ...old, [key]: v }))}
              placeholder={String(c[key as keyof typeof fields])}
              placeholderTextColor={p.muted}
              autoCorrect={false}
              autoCapitalize="none"
              style={{ paddingVertical: 10, color: p.ink }}
            />
          </View>
        ))}
      </GlassSection>
      <GlassSection title="Tools">
        <GlassRow title="Send test notification" onTap={() => void testNotification()} />
        <GlassRow title="Wisp animations" onTap={() => nav.push('wisp-gallery')} />
        <GlassRow title="Play butterfly flight" onTap={() => nav.push('flight-demo', { landing: false })} />
        <GlassRow title="Play streak landing" onTap={() => nav.push('flight-demo', { landing: true })} />
      </GlassSection>
      <GlassSection>
        <GlassRow title="Reset overrides" destructive centered onTap={() => void reset()} />
      </GlassSection>
    </GlassPage>
  );
}
