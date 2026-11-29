import '../../generated/zinc/models/plan_res.dart';
import '../../generated/zinc/models/protection_balance_res.dart';
import 'tier.dart';

/// zinc's freeze policy: start with a plan's freezes once per account, then
/// earn 1 per perfect Sunday–Saturday week, up to the cap. The app states
/// these rules only when zinc says this policy is on. No policy (null) is
/// zinc's old one, whose streak-grown caps keep their old text; a policy this
/// build doesn't know gets the numbers and a generic line only.
const starterWeeklyPolicy = 'starter-weekly-v1';

bool isStarterWeekly(String? policy) => policy == starterWeeklyPolicy;

/// The Freezes box: its value and what a screen reader says. A failed or
/// unfinished load never shows as 0.
({String value, String label}) freezeSummary(
  ProtectionBalanceRes? balance, {
  required bool loading,
}) => switch (balance) {
  null when loading => (value: '…', label: 'Loading freeze balance'),
  null => (value: '—', label: 'Freeze balance unavailable'),
  ProtectionBalanceRes(cap: <= 0) => (
    value: 'None',
    label: 'No freezes on your plan',
  ),
  final b => (
    value: '${b.balance}/${b.cap}',
    label: '${b.balance} of ${b.cap} freezes available',
  ),
};

/// Paid plans with freezes, cheapest first.
List<PlanRes> _freezePlans(List<PlanRes> plans) =>
    plans.where((p) => p.freezeBase > 0).toList()
      ..sort((a, b) => a.priceCents.compareTo(b.priceCents));

String _freezes(int n) => '$n freeze${n == 1 ? '' : 's'}';

/// Each step up between paid plans that starts with more freezes, such as
/// (Pro, Ultimate, 2): the first such upgrade adds the difference.
List<({String from, String to, int adds})> _upgradeSteps(List<PlanRes> paid) =>
    [
      for (var i = 1; i < paid.length; i++)
        if (paid[i].freezeBase > paid[i - 1].freezeBase)
          (
            from: tierLabel(paid[i - 1].key ?? ''),
            to: tierLabel(paid[i].key ?? ''),
            adds: paid[i].freezeBase - paid[i - 1].freezeBase,
          ),
    ];

/// The freeze rules in the safety-net sheet. The numbers come from [plans];
/// [policy] is the user's balance policy.
String freezeRules(String? policy, List<PlanRes> plans) {
  if (policy == null) {
    return 'Automatic. If you miss a scheduled day, a freeze is spent for '
        'you — your streak survives and you’re not charged. You earn them '
        'over time, and the cap grows as your streak grows.';
  }
  if (!isStarterWeekly(policy)) {
    return 'Automatic protection for missed days. Availability depends on '
        'your plan.';
  }
  final paid = _freezePlans(plans);
  final starts = paid.isEmpty
      ? 'Paid plans start with a set of freezes.'
      : '${paid.map((p) => '${tierLabel(p.key ?? '')} starts with ${p.freezeBase}').join('; ')}.';
  final upgrades = [
    for (final s in _upgradeSteps(paid))
      'Your first upgrade from ${s.from} to ${s.to} adds ${s.adds}.',
  ];
  return [
    'One freeze automatically covers all missed habits on the same day.',
    starts,
    ...upgrades,
    'Starter freezes are once per account, not every renewal.',
    'Earn 1 for a perfect Sunday–Saturday week, up to your cap.',
    'Complete every due habit; vacation days are excused, but skips, frozen '
        'days and misses do not qualify.',
    'A week with nothing completed earns nothing.',
    'Earning starts with your first full week.',
    'Downgrading cuts any freezes above your new cap.',
  ].join(' ');
}

/// The plan perk line: "Start with 3 freezes · hold up to 3", or for an
/// unknown policy only "Up to 3 freezes". Null under zinc's old policy, whose
/// cap grows with the streak, so a number would mislead.
String? freezePerk(PlanRes p) {
  if (p.freezePolicy == null) return null;
  final n = p.freezeBase;
  if (n <= 0) return 'No freezes';
  return isStarterWeekly(p.freezePolicy)
      ? 'Start with ${_freezes(n)} · hold up to $n'
      : 'Up to ${_freezes(n)}';
}

/// The note under the plan perks when the policy is on: "Once per account.
/// Earn 1 per perfect week. First Pro→Ultimate upgrade adds 2."
String? freezeNote(PlanRes plan, List<PlanRes> plans) {
  if (!isStarterWeekly(plan.freezePolicy) || plan.freezeBase <= 0) return null;
  return [
    'Freezes: once per account. Earn 1 per perfect week.',
    for (final s in _upgradeSteps(_freezePlans(plans)))
      'First ${s.from}→${s.to} upgrade adds ${s.adds}.',
  ].join(' ');
}
