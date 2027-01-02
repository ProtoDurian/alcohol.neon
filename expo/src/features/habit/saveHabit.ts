import type { HabitVersionRes, UpdateHabitReq } from '../../api/zinc';
import type { Problem } from '../../core/problem';
import type { SessionController } from '../../session/controller';
import { encodeStravaSettings, stravaPluginKey } from '../strava/activities';
import { type HabitDraft, weekDays, wire } from './habitDraft';
import { pictureByKey, shownPicture } from './habitPicture';

export function requestFor(
  draft: HabitDraft,
  timezone: string,
  stake = draft.staked ? (draft.stakeCents / 100).toFixed(2) : '0',
) {
  return {
    task: draft.name.trim(),
    daysOfWeek: weekDays.filter(day => draft.days.has(day)),
    habitTime: wire(draft.habitTime),
    notificationTime: wire(draft.reminder, true),
    stake,
    charityId: Number(stake) > 0 ? draft.charityId : null,
    timezone,
    pictureKey: draft.picture && !pictureByKey(draft.picture) ? null : shownPicture(draft.picture, draft.name),
  };
}
export function fieldLine(problem: Problem) {
  const fields: Record<string, string> = {
    task: 'Give the habit a name',
    daysofweek: 'Choose at least one day',
    charityid: 'Choose a charity',
    stake: 'Stake must be a number',
  };
  for (const key of Object.keys(problem.errors ?? {})) {
    const line = fields[key.toLowerCase()];
    if (line) return line;
  }
  return null;
}
export function holds(habit: HabitVersionRes, req: UpdateHabitReq) {
  const days = habit.daysOfWeek ?? [];
  const sent = req.daysOfWeek ?? [];
  return (
    habit.task === req.task &&
    days.length === sent.length &&
    sent.every(day => days.includes(day)) &&
    habit.habitTime?.slice(0, 5) === req.habitTime?.slice(0, 5) &&
    habit.notificationTime?.slice(0, 5) === req.notificationTime?.slice(0, 5) &&
    Number(habit.stake ?? 0) === Number(req.stake ?? 0) &&
    (habit.charityId ?? '') === (req.charityId ?? '') &&
    habit.timezone === req.timezone &&
    (req.pictureKey == null || habit.pictureKey === req.pictureKey)
  );
}
export async function updateHabit(session: SessionController, uid: string, id: string, req: UpdateHabitReq) {
  const result = await session.habits.update(uid, id, req);
  if (!result.ok && (result.problem.noAnswer || result.problem.status >= 500)) {
    const again = await session.habits.byId(uid, id);
    if (again.ok && holds(again.value, req)) return again;
  }
  return result;
}
export async function checkLimit(session: SessionController, uid: string) {
  const [overview, sub, plans] = await Promise.all([
    session.habits.overview(uid),
    session.subscriptions.current(uid),
    session.subscriptions.plans(),
  ]);
  const active = new Set<string>();
  if (!overview.ok) return { active };
  for (const habit of overview.value.habits ?? []) if (habit.enabled && habit.id) active.add(habit.id);
  const tier = sub.ok ? sub.value.tier : undefined;
  const plan = plans.ok ? plans.value.find(p => p.key?.toLowerCase() === tier?.toLowerCase()) : null;
  if (!plan || plan.habitsUnlimited || plan.habitsMax == null || active.size < plan.habitsMax) return { active };
  const name = tier ?? 'free';
  return {
    active,
    limit: {
      limit: 'habits' as const,
      title: `You have ${plan.habitsMax} habits`,
      message: `That is the most on ${name.slice(0, 1).toUpperCase()}${name.slice(1)}.`,
      note: 'Your new habit is saved. Come back to it any time.',
    },
  };
}
export async function createHabit(session: SessionController, uid: string, draft: HabitDraft, active: Set<string>) {
  const req = requestFor(draft, session.config?.timezone ?? 'UTC');
  const result = await session.habits.create(uid, req);
  if (result.ok) return { id: result.value.habitId, version: result.value.id };
  if (result.problem.noAnswer || result.problem.status >= 500) {
    const overview = await session.habits.overview(uid);
    if (overview.ok) {
      for (const h of overview.value.habits ?? []) {
        if (h.name === req.task && h.id && !active.has(h.id)) return { id: h.id, version: h.version.id };
      }
    }
  }
  return { problem: result.problem };
}
export async function finishHabit(session: SessionController, uid: string, id: string, draft: HabitDraft) {
  const failed: string[] = [];
  if (draft.staked && draft.charityId) await session.rememberCharity(draft.charityId);
  if (draft.friends.length) {
    const result = await session.friendStakes.set(
      uid,
      id,
      draft.friends.flatMap(f => (f.userId ? [f.userId] : [])),
    );
    if (!result.ok) failed.push('Your friends weren’t added. Add them in Edit.');
  }
  if (draft.strava.length) {
    const result = await session.proofs.bind(uid, id, {
      pluginKey: stravaPluginKey,
      settings: encodeStravaSettings(draft.strava),
    });
    if (!result.ok) failed.push('Strava didn’t connect. Connect it in Edit.');
  }
  let link: 'none' | 'linked' | 'failed' | 'otherAccount' = 'none';
  if (draft.tagId) {
    const result = await session.nfcTags.link(uid, draft.tagId, id);
    link = result.ok ? 'linked' : result.problem.status === 409 ? 'otherAccount' : 'failed';
  }
  return { failed, link };
}
export async function firstCheckIn(session: SessionController, uid: string, id: string, version: string) {
  const result = await session.executions.complete(uid, version);
  if (result.ok) return null;
  const overview = await session.habits.overview(uid);
  if (overview.ok && overview.value.habits?.find(h => h.id === id)?.status.isCompleteToday) return null;
  return result.problem;
}
