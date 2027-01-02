// STUB S4
import type { Sheets } from '../../ui';

export function consentSheets(_sheets?: Sheets) {
  return {
    confirm: async () => false,
    showConfirming: () => () => {},
  };
}
