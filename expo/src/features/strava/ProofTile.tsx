import { useCallback, useEffect, useState } from 'react';
import type { Problem } from '../../core/problem';
import { useSession } from '../../session/hooks';
import { usePaper } from '../../theme';
import { ErrorCard, Glass, GlassRow, Pressable, useNavigation } from '../../ui';
import { Icon } from '../profile/icons';
import { tierLabel, tierMeets } from '../subscription/tier';
import { activityLabel } from './activities';
import { loadProof, saveProof } from './proof';

export function ProofTile({ habitId }: { habitId: string }) {
  const p = usePaper();
  const session = useSession();
  const uid = session.userId;
  const nav = useNavigation();
  const [proof, setProof] = useState<Awaited<ReturnType<typeof loadProof>>>();
  const [saving, setSaving] = useState(false);
  const [failed, setFailed] = useState<{ problem: Problem; types: string[] }>();
  const [disconnected, setDisconnected] = useState(false);
  const load = useCallback(async () => {
    if (uid) setProof(await loadProof(session, uid, habitId));
  }, [session, uid, habitId]);
  useEffect(() => {
    void load();
  }, [load]);
  if (proof === null) return null;
  if (!proof)
    return (
      <Glass>
        <GlassRow title="Complete with Strava" subtitle="Loading…" />
      </Glass>
    );
  if (proof.problem)
    return (
      <ErrorCard problem={proof.problem} screen="strava_proof" doing="load Strava" thing="Strava" onRetry={load} />
    );
  const bound = proof.selected.length > 0;
  const allowed = tierMeets(proof.tier, proof.minTier);
  async function save(types: string[]) {
    if (!uid || !proof || proof.problem || saving) return;
    setSaving(true);
    setFailed(undefined);
    setDisconnected(false);
    const res = await saveProof(session, uid, habitId, types);
    if (res.ok) setProof({ ...proof, selected: types });
    else {
      const problem = res.problem;
      const tier = problem.code === 'tier_insufficient' || problem.code === 'strava_not_allowed';
      const status = problem.status === 400 && !tier ? await session.strava.status(uid) : null;
      if (status?.ok && !status.value.connected) {
        setProof({ ...proof, connected: false });
        setDisconnected(true);
      } else setFailed({ problem, types });
    }
    setSaving(false);
  }
  async function open() {
    if (!proof || proof.problem) return;
    if (!bound && (!allowed || !proof.connected)) {
      await nav.open(allowed ? 'strava' : 'subscription');
      void load();
      return;
    }
    const selection = await nav.open<string[]>('activity-chooser', {
      types: proof.types,
      selected: proof.selected,
      retry: load,
    });
    if (selection) void save(selection);
  }
  const subtitle = bound
    ? `Checks off when you record: ${proof.selected.map(activityLabel).join(', ')}`
    : !allowed
      ? `Part of ${tierLabel(proof.minTier ?? 'pro')} and Ultimate. Tap to see plans.`
      : !proof.connected
        ? 'Connect Strava to check this habit off from your activities'
        : 'Off. Tap to pick the activities that count.';
  return (
    <Glass style={{ marginBottom: 8 }}>
      <GlassRow
        leading={<Icon name={allowed ? 'run' : 'lock'} size={24} color="#fc4c02" />}
        title="Complete with Strava"
        subtitle={subtitle}
        onTap={saving ? undefined : open}
        trailing={
          bound && !saving ? (
            <Pressable label="Stop using Strava" onTap={() => save([])} scale={0.9} style={{ padding: 6 }}>
              <Icon name="closeRound" size={20} color={p.muted} />
            </Pressable>
          ) : undefined
        }
      />
      {disconnected && <GlassRow title="Connect Strava first, then choose it for this habit." onTap={open} />}
      {failed && (
        <ErrorCard
          problem={failed.problem}
          screen="strava_proof"
          doing="save Strava"
          thing="Strava"
          onRetry={() => save(failed.types)}
          onDismiss={() => setFailed(undefined)}
          actions={{ seePlans: () => nav.push('subscription') }}
        />
      )}
    </Glass>
  );
}
