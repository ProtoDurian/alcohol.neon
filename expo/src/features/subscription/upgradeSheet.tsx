// STUB S4
import type { Navigation } from '../../ui';

type PlanLimit = 'habits' | 'skips' | 'vacations' | 'vacationLength' | 'strava';
export async function showUpgradeSheet(
  _nav: Navigation,
  _options: {
    limit: PlanLimit;
    title: string;
    message: string;
    note?: string;
  },
): Promise<void> {}
