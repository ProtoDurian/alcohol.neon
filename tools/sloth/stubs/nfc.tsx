// The phone is ready, but nobody has put a sticker near it yet.
export const NfcTech = { Ndef: 'Ndef' };
export const NfcAdapter = {
  FLAG_READER_NFC_A: 1,
  FLAG_READER_NFC_B: 2,
  FLAG_READER_NFC_V: 8,
};
export default {
  isSupported: async () => true,
  isEnabled: async () => true,
  start: async () => {},
  requestTechnology: () => new Promise(() => {}),
  cancelTechnologyRequest: async () => {},
};
