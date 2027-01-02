import type { OwedRes } from '../../api/zinc';

export function parseMoney(s?: string | null) {
  return s && /^[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?$/.test(s.trim()) ? Number(s) : 0;
}
export function owedFromRes(res: OwedRes) {
  const items = (res.items ?? []).map(i => {
    const date = new Date(
      /^\d{4}-\d\d-\d\d$/.test(i.localDate ?? '') ? `${i.localDate}T00:00:00` : (i.localDate ?? ''),
    );
    return {
      habitId: i.habitId,
      habitName: i.habitName ?? 'Habit',
      date: Number.isNaN(date.getTime()) ? null : date,
      amount: parseMoney(i.amount),
      currency: i.currency ?? res.currency,
      charityName: i.charityName,
      state: i.state === 'couldNotCharge' ? 'couldntCharge' : 'charging',
      reason: i.reason === 'noCard' || i.reason === 'chargeFailed' ? i.reason : null,
    };
  });
  const couldntCharge = items.filter(i => i.state === 'couldntCharge');
  return {
    items,
    couldntCharge,
    needsCard: couldntCharge.some(i => i.reason === 'noCard'),
    total: parseMoney(res.total),
    currency: res.currency,
  };
}
export function formatMoney(amount: number, currency?: string | null, cents = false) {
  const text = amount.toFixed(!cents && Number.isInteger(amount) ? 0 : 2);
  return currency == null || currency === 'USD' ? `$${text}` : `${currency} ${text}`;
}
