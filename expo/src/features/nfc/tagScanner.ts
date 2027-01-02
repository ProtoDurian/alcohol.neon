import type { SessionController } from '../../session/controller';
import { nfcState, openNfcSettings, scanSticker, scanTag } from './nfcService';
export type NfcState = 'on' | 'off' | 'none';
export class TagScanner {
  state() {
    return nfcState();
  }
  openSettings() {
    return openNfcSettings();
  }
  scan(session: SessionController, { overwrite = false } = {}) {
    return scanSticker(session, overwrite);
  }
  async read() {
    const result = await scanTag();
    return result.ok && result.value.kind === 'lazytax' ? result.value.tagId : null;
  }
}
