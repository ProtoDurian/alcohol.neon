import type { SessionController } from '../../session/controller';
import { encodeStravaSettings, sportTypesFromSchema, sportTypesFromSettings, stravaPluginKey } from './activities';

export async function loadProof(session: SessionController, uid: string, id?: string) {
  const [plugins, status, sub, binding] = await Promise.all([
    session.proofs.plugins(),
    session.strava.status(uid),
    session.subscriptions.current(uid),
    id ? session.proofs.binding(uid, id) : null,
  ]);
  if (!status.ok && status.problem.status === 404) return null;
  if (!plugins.ok) return { problem: plugins.problem };
  if (!status.ok) return { problem: status.problem };
  if (binding && !binding.ok) return { problem: binding.problem };
  const manifest = plugins.value.find(p => p.key === stravaPluginKey);
  if (!manifest) return null;
  const selected = binding?.value.pluginKey === stravaPluginKey ? sportTypesFromSettings(binding.value.settings) : [];
  return {
    connected: status.value.connected,
    types: sportTypesFromSchema(manifest.settingsSchema),
    tier: sub.ok ? sub.value.tier : null,
    minTier: manifest.minTier,
    selected,
  };
}
export async function saveProof(session: SessionController, uid: string, id: string, types: string[]) {
  return types.length
    ? session.proofs.bind(uid, id, { pluginKey: stravaPluginKey, settings: encodeStravaSettings(types) })
    : session.proofs.unbind(uid, id);
}
