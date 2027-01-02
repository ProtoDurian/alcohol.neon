import { tryParseStandardDate } from '../../core/dateFormat';
import { Problem } from '../../core/problem';
import type { SessionController } from '../../session/controller';
import { weekday } from '../habit/habitDraft';

export function scheduledOnDate(days: string[], date?: string | null) {
  const parsed = tryParseStandardDate(date);
  return !!parsed && days.some(day => day.toLowerCase() === weekday(parsed).toLowerCase());
}
export async function completeTag(session: SessionController, tagId: string) {
  const uid = session.userId;
  if (!uid) return { problem: Problem.unauthenticated };
  const result = await session.nfcTags.resolve(uid, tagId);
  if (!result.ok) return { problem: result.problem };
  const { habitVersion: version, todayExecution: today } = result.value;
  const name = version.task ?? 'your habit';
  const already = { title: 'Already done today', body: `"${name}" was already completed. Nothing more to do.` };
  if (today) {
    if (today.status === 'succeeded') return already;
    const labels: Record<string, string> = {
      skip: 'Skipped today. No action needed.',
      vacation: "You're on vacation. The habit is paused.",
      frozen: 'A freeze already covered today.',
    };
    return {
      title: 'Nothing to do',
      body: labels[today.status ?? ''] ?? `Today is already settled (${today.status}).`,
    };
  }
  if (!scheduledOnDate(version.daysOfWeek ?? [], result.value.today))
    return { title: 'Rest day', body: `"${name}" isn't scheduled today. Enjoy the break!` };
  const completed = await session.executions.complete(uid, version.id);
  if (!completed.ok) {
    if (completed.problem.status === 409) return already;
    const again = await session.nfcTags.resolve(uid, tagId);
    if (!again.ok || again.value.todayExecution?.status !== 'succeeded') return { problem: completed.problem, name };
  }
  return { title: 'Done!', body: `"${name}" is completed for today. See you tomorrow 👋` };
}
