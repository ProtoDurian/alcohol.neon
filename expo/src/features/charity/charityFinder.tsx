// STUB S4
import type { ReactNode } from 'react';
import type { CharityPrincipalRes } from '../../api/zinc';
import type { CharitySearch } from './charitySearch';
export function CharityFinder(_props: {
  search: CharitySearch;
  onPick: (charity: CharityPrincipalRes) => void;
  page?: boolean;
  trailing?: (charity: CharityPrincipalRes) => ReactNode;
  note?: (charity: CharityPrincipalRes) => string | null;
}) {
  return null;
}
