import type { Problem } from '../../core/problem';

const order = ['free', 'pro', 'ultimate'];
export function tierMeets(tier?: string | null, minTier?: string | null) {
  const have = order.indexOf(tier?.toLowerCase() ?? '');
  const need = order.indexOf(minTier?.toLowerCase() ?? '');
  return have < 0 || need < 0 || have >= need;
}
export function tierLabel(tier: string) {
  return tier.charAt(0).toUpperCase() + tier.slice(1);
}
export function isTierProblem(problem: Problem) {
  return problem.code === 'tier_insufficient';
}
