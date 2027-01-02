import { requireNativeModule } from 'expo';
import { useCallback, useEffect, useState } from 'react';
import { Image, Text, View } from 'react-native';
import type { ConfigurationPrincipalRes, PaymentConsentRes } from '../../api/zinc';
import type { Problem } from '../../core/problem';
import { useFeatures, useSession } from '../../session/hooks';
import { deviceTimezone, timezoneSettledMessage } from '../../session/timezone';
import { textTheme, usePaper } from '../../theme';
import {
  ErrorCard,
  ErrorPage,
  GlassBanner,
  GlassButton,
  GlassLoadingScreen,
  GlassPage,
  GlassRow,
  GlassSection,
  GlassSwitch,
  LoadingRing,
  Pressable,
  useNavigation,
  useSheets,
} from '../../ui';
import { ConsentService, useConsentService } from '../payment/consentService';
import { Icon, Tile } from '../profile/icons';
import { bundledTimezones, timezoneCity, timezoneDiscoveryNotice } from './timezoneList';

type Failure = { problem: Problem; doing: string; retry: () => void };

async function platformTimezones() {
  const all = requireNativeModule<{ timezones(): string[] }>('NeonDevice').timezones();
  if (!all.length) throw new Error('No platform timezones');
  return [...all].sort();
}

/**
 * Account settings: "Follow phone" and the timezone, the payment card and the
 * plan. Each change saves as soon as it is made. Only a hand-picked timezone
 * asks first, because it can settle days that already ended in the new zone.
 */
export function SettingsView() {
  const p = usePaper();
  const card = useConsentService();
  const session = useSession();
  const { stakes } = useFeatures();
  const nav = useNavigation();
  const sheets = useSheets();
  const [config, setConfig] = useState<ConfigurationPrincipalRes | null>(null);
  const [cardRecord, setConsent] = useState<{ generation: number; value: PaymentConsentRes } | null>(null);
  const generation = session.generation;
  const consent = cardRecord?.generation === generation ? cardRecord.value : null;
  const [consentLoading, setConsentLoading] = useState(false);
  // While set, the card's status is unknown: Retry is the only action.
  const [consentError, setConsentError] = useState<Problem | null>(null);
  const [timezones, setTimezones] = useState<string[]>([]);
  const [timezone, setTimezone] = useState<string | null>(null);
  const [followPhone, setFollowPhone] = useState(true);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [consentBusy, setConsentBusy] = useState(false);
  const [discoveryFailed, setDiscoveryFailed] = useState(false);
  const [loadError, setLoadError] = useState<Problem | null>(null);
  // The last failed save or payment action: the one error on the page.
  const [failure, setFailure] = useState<Failure | null>(null);

  // Never provisions. Returns the consent, or null when the read failed.
  const loadConsent = useCallback(
    async (dropStale = false) => {
      setConsentLoading(true);
      if (dropStale) setConsent(null);
      const res = await session.refreshConsent();
      if (generation !== session.generation) return null;
      setConsentLoading(false);
      if (!res.ok) {
        setConsentError(res.problem);
        return null;
      }
      setConsent({ generation, value: res.value });
      setConsentError(null);
      return res.value;
    },
    [session, generation],
  );

  const loadTimezones = useCallback(async () => {
    const local = session.config?.timezone ?? (await deviceTimezone());
    try {
      setTimezones(await platformTimezones());
      setTimezone(old => old ?? local);
      setDiscoveryFailed(false);
    } catch {
      setTimezone(old => old ?? local ?? 'UTC');
      setTimezones(bundledTimezones());
      setDiscoveryFailed(true);
    }
  }, [session]);

  const load = useCallback(async () => {
    setLoading(true);
    setLoadError(null);
    setFollowPhone(session.followPhoneTimezone);
    await loadTimezones();
    const res = await session.configs.mine();
    setLoading(false);
    if (!res.ok) {
      setLoadError(res.problem);
      return;
    }
    const principal = res.value.principal;
    setConfig(principal);
    setTimezone(old => principal.timezone ?? old);
    // A failure here leaves only the Payment section unknown, with Retry.
    await loadConsent();
  }, [session, loadTimezones, loadConsent]);
  useEffect(() => void load(), [load]);

  // Saves the timezone picked by hand, keeping the default charity.
  async function savePicked(picked: string) {
    const id = config?.id;
    if (!id) return;
    setSaving(true);
    setFailure(null);
    const res = await session.configs.update(id, { timezone: picked, defaultCharityId: config.defaultCharityId });
    if (!res.ok) {
      setSaving(false);
      setFailure({ problem: res.problem, doing: 'change your timezone', retry: () => void savePicked(picked) });
      return;
    }
    // Best-effort: the dashboard and habit defaults read the cached config.
    await session.refreshConfig();
    setSaving(false);
    setTimezone(picked);
    setConfig(res.value.principal);
    const settled = timezoneSettledMessage(picked, res.value.settledChecks);
    sheets.showGlassToast(settled ?? `Timezone changed to ${timezoneCity(picked)}`, settled ? 8000 : 4000);
  }

  // "Follow phone" saves at once; turning it on also moves the timezone to the phone's.
  async function changeFollowPhone(follow: boolean) {
    setSaving(true);
    setFailure(null);
    const res = await session.setFollowPhoneTimezone(follow);
    setSaving(false);
    if (!res.ok) {
      setFailure({
        problem: res.problem,
        doing: follow ? 'follow your phone' : 'save your timezone',
        retry: () => void changeFollowPhone(follow),
      });
      return;
    }
    setFollowPhone(follow);
    // The sync may have moved the timezone: rebase on it.
    const principal = session.config;
    if (follow && principal && config) {
      setConfig(principal);
      setTimezone(old => principal.timezone ?? old);
    }
    sheets.showGlassToast(follow ? 'Following your phone’s timezone' : 'Saved');
  }

  async function pickTimezone() {
    const list = [...new Set(timezone ? [...timezones, timezone] : timezones)].sort();
    const picked = await nav.open<string>('timezone', { timezones: list, selected: timezone });
    if (!picked || picked === timezone) return;
    const city = timezoneCity(picked);
    const ok = await sheets.showGlassConfirm({
      title: `Change timezone to ${city}?`,
      message: `Each habit day will end at midnight ${city} time. Days that have already ended in ${city} are settled now.`,
      confirmLabel: 'Change',
      destructive: false,
    });
    if (ok) await savePicked(picked);
  }

  async function setUpConsent() {
    setConsentBusy(true);
    setFailure(null);
    const res = await card.ensureConsent();
    if (!card.current) return;
    setConsentBusy(false);
    // Not now, or closing the card form, returns quietly.
    if (!res.ok) {
      if (res.problem === ConsentService.cancelled) return;
      setFailure({ problem: res.problem, doing: 'add your card', retry: () => void setUpConsent() });
    }
    // Only zinc's answer decides what the row shows, and the toast.
    const confirmed = await loadConsent();
    if (!card.current) return;
    if (res.ok && confirmed?.hasPaymentConsent) sheets.showGlassToast('Card added');
  }

  async function removeConsent() {
    const userId = session.userId;
    if (!userId) return;
    const ok = await sheets.showGlassConfirm({
      title: 'Remove your card?',
      message: 'Staked habits stay as they are, but misses can’t be charged until you add a card again.',
      confirmLabel: 'Remove card',
    });
    if (!ok) return;
    setConsentBusy(true);
    setFailure(null);
    const res = await session.payments.revokeConsent(userId);
    if (!card.current) return;
    setConsentBusy(false);
    if (!res.ok) {
      setFailure({ problem: res.problem, doing: 'remove your card', retry: () => void removeConsent() });
      return;
    }
    // If the re-read fails the status is unknown until Retry.
    const after = await loadConsent(true);
    if (!card.current) return;
    if (after && !after.hasPaymentConsent) sheets.showGlassToast('Card removed');
  }

  if (loading) return <GlassLoadingScreen />;
  if (loadError)
    return (
      <GlassPage title="Settings">
        <ErrorPage problem={loadError} screen="settings" doing="open Settings" onRetry={() => void load()} />
      </GlassPage>
    );
  const busy = saving || consentBusy;

  // The money-stake card (penalty consent), never subscription billing.
  function paymentRows() {
    if (consentBusy || consentLoading)
      return (
        <GlassRow
          leading={<LoadingRing size={18} stroke={2} />}
          title={consentBusy ? 'Updating your card…' : 'Checking card status…'}
        />
      );
    if (consentError || !consent)
      return (
        <GlassRow
          leading={<Tile name="cardOff" tint="sand" />}
          title="Card status unavailable"
          subtitle={
            consent?.hasPaymentConsent
              ? 'Last time we checked, you had a card on file. Check your connection and try again.'
              : 'We couldn’t check your card. Check your connection and try again.'
          }
          trailing={<GlassButton label="Retry" compact onPressed={busy ? undefined : () => void loadConsent()} />}
        />
      );
    if (consent.hasPaymentConsent)
      return [
        <GlassRow
          key="card"
          leading={<Tile name="card" tint="sand" />}
          title="Card on file"
          subtitle="Held by Airwallex. Charged only when you miss a staked day."
        />,
        <GlassRow
          key="remove"
          leading={<Tile name="trash" tint="rose" />}
          title="Remove card"
          destructive
          chevron={false}
          onTap={busy ? undefined : () => void removeConsent()}
        />,
      ];
    // Not verified, but a consent exists: Airwallex still needs something.
    const incomplete = !!consent.status;
    return (
      <GlassRow
        leading={<Tile name="card" tint="sand" />}
        title={incomplete ? 'Card setup incomplete' : 'No card on file'}
        subtitle={incomplete ? 'Finish setup to use money stakes.' : 'Needed only if you choose a money stake.'}
        trailing={
          <GlassButton
            label={incomplete ? 'Finish setup' : 'Add card'}
            compact
            onPressed={busy ? undefined : () => void setUpConsent()}
          />
        }
      />
    );
  }

  return (
    <GlassPage title="Settings">
      {failure && (
        <ErrorCard
          problem={failure.problem}
          screen="settings"
          doing={failure.doing}
          onRetry={failure.retry}
          onDismiss={() => setFailure(null)}
          // A card problem here is the money-stake card: set it up here, not on the plan page.
          actions={{ changeCard: () => void setUpConsent(), addCard: () => void setUpConsent() }}
        />
      )}
      {discoveryFailed && (
        <GlassBanner
          icon={<Icon name="globeOff" />}
          title="Timezone list unavailable"
          body={timezoneDiscoveryNotice}
          action={
            <Pressable
              onTap={() => void loadTimezones()}
              style={{ minHeight: 44, minWidth: 44, justifyContent: 'center' }}
            >
              <Text style={[textTheme.labelLarge, { color: p.accent, textAlign: 'center' }]}>Retry</Text>
            </Pressable>
          }
        />
      )}
      <GlassSection
        title="Timezone"
        raised
        card={card => (
          <View>
            {card}
            {/* Wisp sits on the card's top edge, near the title. */}
            <Image
              source={require('../../../assets/brand/wisp/sit.webp')}
              resizeMode="contain"
              importantForAccessibility="no-hide-descendants"
              style={{ position: 'absolute', right: 26, top: -112, width: 106, height: 116 }}
            />
          </View>
        )}
        footer={
          followPhone
            ? 'Your timezone moves with your phone when you travel. Each habit day ends at midnight in it.'
            : 'Your timezone stays put when you travel. Tap it to pick a region.'
        }
      >
        <GlassRow
          leading={<Tile name="phone" tint="sky" />}
          title="Follow phone"
          trailing={
            <View style={{ minHeight: 40, justifyContent: 'center' }}>
              <GlassSwitch value={followPhone} onChanged={busy ? undefined : v => void changeFollowPhone(v)} />
            </View>
          }
        />
        <GlassRow
          leading={
            <View style={{ minHeight: 40, justifyContent: 'center' }}>
              <Tile name="globe" tint="sky" />
            </View>
          }
          title="Timezone"
          value={timezone ? timezoneCity(timezone) : 'Not set'}
          onTap={followPhone || busy ? undefined : () => void pickTimezone()}
        />
      </GlassSection>
      {/* The card is only for money stakes. */}
      {stakes && (
        <GlassSection title="Payment" raised>
          {paymentRows()}
        </GlassSection>
      )}
      <GlassSection title="Plan" raised>
        <GlassRow
          leading={<Tile name="premium" tint="amber" />}
          title="Subscription"
          onTap={() => nav.push('subscription')}
        />
      </GlassSection>
      {card.overlay}
    </GlassPage>
  );
}
