import { useCallback, useEffect, useState } from 'react';
import { Image, Linking, Text, View } from 'react-native';
import type { CharityPrincipalRes } from '../../api/zinc';
import { Problem } from '../../core/problem';
import type { CharityRepository } from '../../data/contracts';
import { textTheme, usePaper } from '../../theme';
import {
  AppLoader,
  ErrorPage,
  Glass,
  GlassButton,
  GlassPage,
  GlassRow,
  GlassSection,
  useNavigation,
  useSheets,
} from '../../ui';
import { Icon } from '../profile/icons';

function CharityLogo({ url, size = 40 }: { url?: string | null; size?: number }) {
  const p = usePaper();
  const [failed, setFailed] = useState(false);
  useEffect(() => setFailed(false), []);
  const style = { width: size, height: size, borderRadius: size / 2 };
  if (!url || failed)
    return (
      <View style={[style, { backgroundColor: p.track, alignItems: 'center', justifyContent: 'center' }]}>
        <Text style={{ color: p.muted, fontSize: size / 2 }}>♥</Text>
      </View>
    );
  return (
    <Image
      style={[style, { backgroundColor: 'white' }]}
      source={{ uri: url }}
      resizeMode="contain"
      onError={() => setFailed(true)}
    />
  );
}
function safeWebsite(raw?: string | null) {
  if (!raw) return null;
  try {
    const url = new URL(raw);
    return url.protocol === 'http:' || url.protocol === 'https:' ? raw : null;
  } catch {
    return null;
  }
}
export function CharityDetailView({
  repository,
  charityId,
  choosable = false,
}: {
  repository: CharityRepository;
  charityId: string;
  choosable?: boolean;
}) {
  const p = usePaper(),
    nav = useNavigation(),
    sheets = useSheets();
  const [c, setCharity] = useState<CharityPrincipalRes | null>(null);
  const [error, setError] = useState<Problem | null>(null);
  const load = useCallback(async () => {
    setCharity(null);
    setError(null);
    const result = await repository.byId(charityId);
    if (result.ok) setCharity(result.value.principal);
    else setError(result.problem);
  }, [repository, charityId]);
  useEffect(() => {
    void load();
  }, [load]);
  const website = safeWebsite(c?.websiteUrl);
  async function openWebsite() {
    if (!website) return;
    try {
      await Linking.openURL(website);
    } catch {
      sheets.showErrorToast({
        problem: Problem.local('Could not open the website', { type: 'neon:handoff' }),
        screen: 'charity_detail',
        doing: 'open the website',
        onRetry: openWebsite,
      });
    }
  }
  const facts = [
    ['globe', 'Countries', c?.countries?.join(', ')],
    ['badge', 'Registration number', c?.primaryRegistrationNumber],
    ['flag', 'Registered in', c?.primaryRegistrationCountry],
  ] as const;
  return (
    <GlassPage
      title="Charity"
      dock={choosable && c ? <GlassButton label="Choose this charity" onPressed={() => nav.pop(true)} /> : undefined}
    >
      {error ? (
        <ErrorPage problem={error} screen="charity_detail" doing="open this charity" thing="charity" onRetry={load} />
      ) : !c ? (
        <View style={{ height: 320 }}>
          <AppLoader />
        </View>
      ) : (
        <>
          <Glass padding={18}>
            <CharityLogo url={c.logoUrl} size={56} />
            <Text style={[textTheme.headlineSmall, { fontWeight: '700', color: p.ink, marginTop: 14 }]}>
              {c.name ?? 'Unnamed charity'}
            </Text>
            {!!c.mission && <Text style={[textTheme.bodyMedium, { color: p.ink, marginTop: 8 }]}>{c.mission}</Text>}
          </Glass>
          {facts.some(([, , value]) => value) && (
            <GlassSection title="About">
              {facts
                .filter(([, , value]) => value)
                .map(([name, label, value]) => (
                  <GlassRow key={label} leading={<Icon name={name} />} title={label} subtitle={value ?? ''} />
                ))}
            </GlassSection>
          )}
          {website && (
            <Glass>
              <GlassRow
                leading={<Icon name="openInNew" color={p.accent} />}
                title="Visit website"
                accent
                chevron={false}
                onTap={openWebsite}
              />
            </Glass>
          )}
        </>
      )}
    </GlassPage>
  );
}
