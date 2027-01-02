import { createContext } from 'react';
import type { PaperRowsProps } from './types';

export const raised = createContext(false);
export function PaperRows({ children }: PaperRowsProps) {
  return <raised.Provider value>{children}</raised.Provider>;
}
