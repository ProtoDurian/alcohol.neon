import { randomUUID } from 'expo-crypto';
import { Platform } from 'react-native';
import NfcManager, { Ndef, NfcAdapter, NfcTech } from 'react-native-nfc-manager';
import { AppConfig } from '../../config/appConfig';
import { Err, Ok, Problem, type Result } from '../../core/problem';
import type { SessionController } from '../../session/controller';
import { inspectRecords, type Scan } from './scan';

let started: Promise<void> | undefined;
export async function nfcState() {
  try {
    if (!(await NfcManager.isSupported())) return 'none';
    started ??= NfcManager.start();
    await started;
    return Platform.OS === 'android' && !(await NfcManager.isEnabled()) ? 'off' : 'on';
  } catch {
    started = undefined;
    return 'none';
  }
}
export async function openNfcSettings() {
  try {
    await NfcManager.goToNfcSetting();
  } catch {
    /* The user can still skip. */
  }
}
function failure(title: string, detail?: string, reason?: string) {
  return new Err(Problem.local(title, { type: 'neon:nfc', detail, data: reason ? { reason } : null }));
}
let cancel: (() => void) | undefined;
export function cancelScan() {
  cancel?.();
}
export async function scanTag(
  provision = false,
  overwrite = false,
  base = AppConfig.current.nfcTagBaseUrl,
  candidateTagId?: string,
  timeout = 60000,
): Promise<Result<Scan>> {
  if (cancel) return failure('Scan cancelled', undefined, 'cancelled');
  let stopped = false;
  let stop: (result: Err) => void = () => {};
  const interrupted = new Promise<Err>(resolve => {
    stop = resolve;
  });
  cancel = () => {
    stopped = true;
    stop(failure('Scan cancelled', undefined, 'cancelled'));
  };
  const timer = setTimeout(() => {
    stopped = true;
    stop(failure('No tag detected', 'No tag was tapped in time. Try again.'));
  }, timeout);
  let requested = false;
  let reading = false;
  async function read(): Promise<Result<Scan>> {
    if (!(await new NfcService().isAvailable()))
      return failure(
        'NFC is not available',
        'This device cannot scan NFC tags (or NFC is turned off in system settings).',
        'off',
      );
    if (stopped) return failure('Scan cancelled', undefined, 'cancelled');
    requested = true;
    const tech = await NfcManager.requestTechnology(NfcTech.Ndef, {
      isReaderModeEnabled: true,
      readerModeFlags: NfcAdapter.FLAG_READER_NFC_A | NfcAdapter.FLAG_READER_NFC_B | NfcAdapter.FLAG_READER_NFC_V,
      alertMessage: 'Hold your iPhone near the tag',
    });
    if (!tech) return new Ok({ kind: 'unusable' });
    reading = true;
    const tag = await NfcManager.getTag();
    if (!tag) return new Ok({ kind: 'unusable' });
    let records = tag.ndefMessage ?? [];
    if (records.every(r => !r.payload.length)) {
      try {
        records = (await NfcManager.ndefHandler.getNdefMessage())?.ndefMessage ?? records;
      } catch {
        /* Empty NDEF tags can throw on a zero-length read. */
      }
    }

    const scan = inspectRecords(
      records,
      base,
      tag.isWritable === true,
      provision ? (candidateTagId ?? NfcService.newTagId()) : undefined,
      overwrite,
    );
    if (scan.kind === 'lazytax' && scan.provisioned && !stopped) {
      const url = base.replace(/\/?$/, '/') + scan.tagId;
      await NfcManager.ndefHandler.writeNdefMessage(Ndef.encodeMessage([Ndef.uriRecord(url)]));
      // Flutter treats a false makeReadOnly result as best effort on Android.
      await NfcManager.ndefHandler.makeReadOnly();
    }
    return new Ok(scan);
  }
  try {
    return await Promise.race([read(), interrupted]);
  } catch (error) {
    return reading
      ? failure('Tag read failed', `Keep the phone still on the tag and try again. (${error})`)
      : failure('Could not start NFC scan', String(error));
  } finally {
    clearTimeout(timer);
    if (requested) await NfcManager.cancelTechnologyRequest({ delayMsAndroid: 0 });
    cancel = undefined;
  }
}
export async function scanSticker(session: SessionController, overwrite = false) {
  const result = await scanTag(true, overwrite);
  if (!result.ok) return { kind: result.problem.data?.reason === 'cancelled' ? 'cancelled' : 'error' } as const;
  const scan = result.value;
  if (scan.kind !== 'lazytax')
    return { kind: scan.kind === 'foreignWritable' ? 'data' : scan.kind === 'unusable' ? 'locked' : 'error' } as const;
  const { tagId, provisioned: written } = scan;
  if (written) return { kind: 'found', tagId, written } as const;
  if (!session.userId) return { kind: 'error' } as const;
  const resolved = await session.nfcTags.resolve(session.userId, tagId);
  if (resolved.ok) return { kind: 'used', tagId, usedBy: resolved.value.habitVersion.task ?? 'another habit' } as const;
  if (resolved.problem.status === 404) return { kind: 'found', tagId, written } as const;
  return { kind: 'error' } as const;
}

type NfcScanResult = Scan;
export class NfcService {
  static newTagId() {
    return randomUUID();
  }
  static async cancel() {
    cancelScan();
  }
  async isAvailable() {
    return (await nfcState()) === 'on';
  }
  scan(options: {
    base: string;
    provision?: boolean;
    candidateTagId?: string;
    overwriteForeign?: boolean;
    timeout?: number;
  }): Promise<Result<NfcScanResult>> {
    return scanTag(options.provision, options.overwriteForeign, options.base, options.candidateTagId, options.timeout);
  }
}
