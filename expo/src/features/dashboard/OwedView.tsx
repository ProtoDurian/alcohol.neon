import { useFocusEffect } from 'expo-router';
import { useCallback, useRef, useState } from 'react';
import { AppState, Text, View } from 'react-native';
import type { Problem } from '../../core/problem';
import { useSession } from '../../session/hooks';
import { appColors, textTheme, usePaper } from '../../theme';
import {
  AppLoader,
  ErrorCard,
  ErrorPage,
  Glass,
  GlassButton,
  GlassPage,
  GlassRow,
  GlassSection,
  useNavigation,
  useSheets,
} from '../../ui';
import { ConsentService, useConsentService } from '../payment/consentService';
import { Icon } from '../profile/icons';
import { formatMoney, owedFromRes } from './owed';

export function OwedView() {
  const card = useConsentService();
  const session = useSession(),
    nav = useNavigation(),
    sheets = useSheets(),
    p = usePaper();
  const [owed, setOwed] = useState<ReturnType<typeof owedFromRes>>();
  const [error, setError] = useState<Problem>();
  const [busy, setBusy] = useState(false);
  const changed = useRef(false),
    request = useRef(0);
  const load = useCallback(async () => {
    if (!session.userId) return;
    const id = ++request.current;
    const result = await session.penalties.owed(session.userId);
    if (request.current !== id) return;
    if (result.ok) {
      setOwed(owedFromRes(result.value));
      setError(undefined);
    } else setError(result.problem);
  }, [session]);
  useFocusEffect(
    useCallback(() => {
      void load();
      const sub = AppState.addEventListener('change', state => {
        if (state === 'active') void load();
      });
      return () => {
        request.current++;
        sub.remove();
      };
    }, [load]),
  );
  async function fix() {
    if (busy) return;
    setBusy(true);
    const saved = await card.ensureConsent({ replace: session.hasPaymentConsent });
    if (!card.current) return;
    setBusy(false);
    if (saved.ok) {
      changed.current = true;
      sheets.showGlassToast('Card saved. We’ll try again soon.');
      await load();
    } else if (saved.problem !== ConsentService.cancelled) {
      await sheets.showErrorSheet({
        screen: 'owed',
        problem: saved.problem,
        doing: 'save your card',
        onRetry: fix,
        actions: { changeCard: fix, addCard: fix },
      });
    }
  }
  const count = owed?.items.length ?? 0,
    failed = owed?.couldntCharge.length ?? 0;
  const failure = { screen: 'owed', doing: 'load what you owe', onRetry: load };
  return (
    <GlassPage title="Owed" onRefresh={load} onBack={() => nav.pop(changed.current)}>
      {!owed ? (
        error ? (
          <View style={{ marginTop: 40 }}>
            <ErrorPage {...failure} problem={error} />
          </View>
        ) : (
          <View style={{ height: 240 }}>
            <AppLoader />
          </View>
        )
      ) : (
        <>
          {error && <ErrorCard {...failure} problem={error} />}
          <Glass padding={20} style={{ marginTop: 8 }}>
            <View style={{ gap: 4 }}>
              <Text style={[textTheme.labelLarge, { color: p.muted, fontWeight: '600' }]}>Total</Text>
              <Text style={[textTheme.displaySmall, { color: count ? appColors.fail : p.ink, fontWeight: '700' }]}>
                {formatMoney(owed.total, owed.currency, true)}
              </Text>
              <Text style={[textTheme.bodyMedium, { color: p.muted }]}>
                {count === 0
                  ? 'Nothing owed. Nice work.'
                  : count === 1
                    ? 'From 1 missed day. It goes to the charity you picked for that habit.'
                    : `From ${count} missed days. It goes to the charity you picked for each habit.`}
              </Text>
            </View>
          </Glass>
          {failed > 0 && (
            <Glass padding={18} style={{ gap: 10, marginTop: 12 }}>
              <Text style={{ color: p.raisedError, fontSize: 18, fontWeight: '600' }}>Couldn’t charge</Text>
              <Text style={{ color: p.ink }}>
                {owed.needsCard
                  ? 'Add a card so we can pay your charities.'
                  : `Your card was declined for ${failed} ${failed === 1 ? 'penalty' : 'penalties'}. Fix your card and we’ll try again.`}
              </Text>
              <GlassButton label={owed.needsCard ? 'Add a card' : 'Fix card'} busy={busy} onPressed={fix} />
            </Glass>
          )}
          {count > 0 && (
            <GlassSection title="Missed habits">
              {owed.items.map(i => {
                const date = i.date
                  ?.toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short' })
                  .replace(',', '');
                return (
                  <GlassRow
                    key={`${i.habitId}-${i.date?.getTime()}`}
                    leading={<Icon name="closeRound" size={24} color={p.ink} />}
                    title={`${i.habitName} · ${formatMoney(i.amount, i.currency, true)}`}
                    subtitle={[date, `to ${i.charityName ?? 'charity'}`].filter(Boolean).join(' · ')}
                    trailing={
                      <Text
                        style={[
                          textTheme.labelMedium,
                          {
                            backgroundColor: p.track,
                            borderRadius: 999,
                            paddingVertical: 4,
                            paddingHorizontal: 10,
                            fontWeight: '600',
                            color: i.state === 'couldntCharge' ? appColors.fail : p.muted,
                          },
                        ]}
                      >
                        {i.state === 'couldntCharge' ? 'Couldn’t charge' : 'Charging'}
                      </Text>
                    }
                  />
                );
              })}
            </GlassSection>
          )}
        </>
      )}
      {card.overlay}
    </GlassPage>
  );
}
