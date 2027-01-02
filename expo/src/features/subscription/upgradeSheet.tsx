// STUB S4
export type PlanLimit = 'habits' | 'skips' | 'vacations' | 'vacationLength' | 'strava';
export async function showUpgradeSheet(_options: {
  limit: PlanLimit;
  title: string;
  message: string;
  note?: string;
}): Promise<void> {}
