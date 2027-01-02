import type { NdefRecord } from 'react-native-nfc-manager';
import { decodeNdefUriPayload, tagIdFromUrl } from './ndefUri';

export type Scan =
  | { kind: 'lazytax'; tagId: string; provisioned: boolean }
  | { kind: 'blank' }
  | { kind: 'foreignWritable' }
  | { kind: 'unusable' };
export function inspectRecords(
  records: NdefRecord[],
  base: string,
  writable: boolean,
  candidate?: string,
  overwrite = false,
): Scan {
  for (const record of records) {
    if (record.tnf !== 1 || record.type.length !== 1 || (record.type[0] !== 85 && record.type !== 'U')) continue;
    const url = decodeNdefUriPayload(Uint8Array.from(record.payload));
    const tagId = url && tagIdFromUrl(url, base);
    if (tagId) return { kind: 'lazytax', tagId, provisioned: false };
  }
  const blank = records.every(record => record.tnf === 0 || record.payload.length === 0);
  if (blank && !candidate) return { kind: 'blank' };
  if (!writable) return { kind: 'unusable' };
  if (!candidate || (!blank && !overwrite)) return { kind: 'foreignWritable' };
  return { kind: 'lazytax', tagId: candidate, provisioned: true };
}
