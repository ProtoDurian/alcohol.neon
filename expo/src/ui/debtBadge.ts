import { createContext, useContext, useEffect } from 'react';
import { parseMoney } from '../features/dashboard/owed';
import { useFeatures } from '../session/hooks';

export const DebtBadge = createContext<(show: boolean) => void>(() => {});
export function useDebtBadge(totalDebt?: string | null) {
  const setBadge = useContext(DebtBadge);
  const { stakes } = useFeatures();
  const show = stakes && parseMoney(totalDebt) > 0;
  useEffect(() => {
    setBadge(show);
    return () => setBadge(false);
  }, [show, setBadge]);
}
