import { useEffect, useState } from 'react';
import { Text, View } from 'react-native';
import type { DowngradePreviewRes, PlanRes } from '../../api/zinc';
import { usePaper } from '../../theme';
import { GlassPage, type Navigation, PaperButton, useNavigation } from '../../ui';
import { dayMonth, openRestore, showBillingEnd } from './billingPages';
import { BillingTextButton, LegalLinks } from './billingWidgets';
import { isStarterWeekly } from './freezePolicy';
import { CompareCard, PlanCards, PlanFact, PlanPanel } from './planLooks';
import { type SubscriptionController, useSubscriptionController } from './subscriptionController';
import { tierLabel } from './tier';

function otherPlan(c: SubscriptionController) {
  return c.paidPlans.find(p => p.key !== c.status?.planTier) ?? null;
}
export async function openChangePlan(nav: Navigation, controller: SubscriptionController) {
  const to = otherPlan(controller),
    from = controller.planFor(controller.status?.planTier);
  if (from && to) await nav.open('change-plan', { controller, from, to });
}
export function ChangePlanView({
  controller: c,
  from,
  to,
}: {
  controller: SubscriptionController;
  from: PlanRes;
  to: PlanRes;
}) {
  useSubscriptionController(c);
  const nav = useNavigation(),
    p = usePaper();
  const [preview, setPreview] = useState<DowngradePreviewRes | null>(null),
    [freezes, setFreezes] = useState<number | null>(null);
  const up = to.priceCents > from.priceCents;
  useEffect(() => {
    if (!up) {
      void c.previewFor(to.key ?? '').then(setPreview);
      void c.freezesHeld().then(setFreezes);
    }
  }, [c, to, up]);
  const next = tierLabel(to.key ?? ''),
    old = tierLabel(from.key ?? ''),
    price = c.priceOf(to);
  const day = c.status?.renewsAt ?? c.status?.accessEndsAt;
  const when = day ? dayMonth(day) : 'your next renewal';
  const over = preview?.habitsMax != null && (preview.habits?.length ?? 0) > preview.habitsMax;
  const cap = to.freezeBase,
    lose = !up && freezes != null && freezes > cap;
  const bonus = up && isStarterWeekly(to.freezePolicy) ? cap - from.freezeBase : 0;
  async function change() {
    if (c.busy) return;
    const tier = to.key ?? '';
    const retry = () => c.changePlan(tier, { shownPrice: c.priceOf(to) });
    const banner = await showBillingEnd(nav, c, await retry(), { tier, retry });
    if (banner === null) {
      await c.load();
      nav.pop();
    }
  }
  return (
    <GlassPage
      title="Change plan"
      dock={
        <View>
          <Text style={{ marginBottom: 10, textAlign: 'center', fontSize: 15, lineHeight: 21, color: p.ink }}>
            {up ? `${next} costs ` : `${next} starts on ${when}. It costs `}
            <Text style={{ fontWeight: '700' }}>{price ?? '…'} a month</Text>
            {up ? '. It' : ' and'} renews each month until you cancel. Cancel in {c.ios ? 'App Store' : 'Google Play'}{' '}
            subscriptions.
          </Text>
          <PaperButton
            label={c.busy ? `Opening ${c.storeName}…` : `${up ? 'Upgrade' : 'Switch'} to ${next}`}
            busy={c.busy}
            onPressed={price && c.actions.changePlan ? change : undefined}
          />
          <BillingTextButton label={`Keep ${old}`} onPressed={() => nav.pop()} />
          <LegalLinks onRestore={() => openRestore(nav, c)} />
        </View>
      }
    >
      <PlanCards
        plans={c.paidPlans}
        lit={to.key}
        mine={from.key}
        lead={up ? 'More room. Same streaks.' : `You keep ${old} until ${when}.`}
        price={item => c.priceOf(item)}
      />
      <CompareCard plans={c.paidPlans} lit={to.key} />
      {(up || over || lose) && (
        <View style={{ marginTop: 12 }}>
          <PlanPanel>
            {up && (
              <PlanFact
                icon="clockRound"
                title="Starts right away"
                subtitle={`${c.company} shows today’s charge before you pay`}
              />
            )}
            {bonus > 0 && (
              <PlanFact icon="snowRound" title={`+${bonus} freeze${bonus === 1 ? '' : 's'} on your first upgrade`} />
            )}
            {over && (
              <PlanFact
                icon="taskRound"
                title={`You can keep ${preview.habitsMax} habits`}
                subtitle={`You have ${preview.habits?.length}. You choose which ones.`}
              />
            )}
            {lose && (
              <PlanFact
                icon="snowRound"
                title={`You can hold ${cap} freeze${cap === 1 ? '' : 's'}`}
                subtitle={`You have ${freezes}. You lose ${freezes - cap}.`}
              />
            )}
          </PlanPanel>
        </View>
      )}
    </GlassPage>
  );
}
