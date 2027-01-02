import { useEffect, useState } from 'react';
import { Text, View } from 'react-native';
import { useSession } from '../../session/hooks';
import { usePaper } from '../../theme';
import { GlassButton, GlassFooter, GlassRow, GlassTextButton, LoadingRing, useNavigation } from '../../ui';
import { cancelScan } from '../nfc/nfcService';
import { type NfcState, TagScanner } from '../nfc/tagScanner';
import { ActivityList } from '../strava/ActivityChooser';
import type { loadProof } from '../strava/proof';
import { tierMeets } from '../subscription/tier';
import type { HabitDraft } from './habitDraft';
import { usePanelClose } from './PanelHost';

const scanner = new TagScanner();
type Sticker = Awaited<ReturnType<TagScanner['scan']>>;
export function StickerPanel({ draft, state, change }: { draft: HabitDraft; state: NfcState; change: () => void }) {
  const session = useSession();
  const p = usePaper();
  const close = usePanelClose();
  const [scan, setScan] = useState<Sticker>();
  const [busy, setBusy] = useState(false);
  const [id, setId] = useState(draft.tagId);
  const [moves, setMoves] = useState(draft.tagMovesFrom);
  const prior = !!draft.tagId;
  useEffect(() => () => cancelScan(), []);
  async function read(overwrite = false) {
    setBusy(true);
    setScan(undefined);
    const result = await scanner.scan(session, { overwrite });
    setBusy(false);
    if (result.kind === 'cancelled') return;
    if (result.kind === 'found') {
      setId(result.tagId);
      setMoves(null);
      draft.tagWritten ||= result.written;
    } else {
      setId(null);
      setScan(result);
    }
  }
  function save(tagId: string | null) {
    draft.tagId = tagId;
    draft.tagMovesFrom = tagId ? moves : null;
    change();
    close();
  }
  return (
    <View style={{ padding: 16, gap: 10 }}>
      <GlassRow title="NFC tag" trailing={<GlassTextButton label="Cancel" onPressed={close} />} />
      {busy ? (
        <>
          <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, paddingVertical: 12 }}>
            <LoadingRing size={22} stroke={3} color={p.accent} track={p.edge} />
            <Text style={{ flexShrink: 1, color: p.ink, fontWeight: '600' }}>Hold your phone near the sticker.</Text>
          </View>
          <GlassTextButton label="Cancel scan" onPressed={cancelScan} />
        </>
      ) : id ? (
        <>
          <GlassRow
            title={draft.tagWritten ? 'Sticker set up' : 'Sticker ready'}
            subtitle={moves ? `It moves from “${moves}” when you create this habit.` : 'Scan this sticker to check in.'}
          />
          <GlassButton label="Scan a different tag" secondary onPressed={() => read()} />
          {prior && <GlassFooter text="Removing the tag leaves the sticker set up." />}
          <GlassButton label="Done" onPressed={() => save(id)} />
        </>
      ) : state === 'off' ? (
        <>
          <GlassFooter text="NFC is off. Turn it on in Settings to scan." />
          <GlassButton label="Open NFC settings" onPressed={() => scanner.openSettings()} />
        </>
      ) : (
        <>
          {scan?.kind === 'used' && (
            <>
              <GlassFooter text={`This sticker checks in “${scan.usedBy}”. Move it to this habit when you save?`} />
              <GlassButton
                label="Move here"
                onPressed={() => {
                  setId(scan.tagId);
                  setMoves(scan.usedBy);
                }}
              />
            </>
          )}
          {scan?.kind === 'locked' && <GlassFooter text="Another app locked this sticker. It can’t be changed." />}
          {scan?.kind === 'data' && (
            <>
              <GlassFooter text="This sticker has other data. Replacing it erases the data and locks the sticker forever." />
              <GlassTextButton label="Erase and scan again" destructive onPressed={() => read(true)} />
            </>
          )}
          {scan?.kind === 'error' && (
            <GlassFooter text="We couldn’t read that sticker. Hold your phone still and try again." />
          )}
          {!scan && <GlassRow title="Not set up" subtitle="Scan this sticker to check in." />}
          <GlassButton
            label={!scan ? 'Scan tag' : scan.kind === 'error' ? 'Try again' : 'Use another sticker'}
            onPressed={() => read()}
          />
          {!scan && <GlassFooter text="Blank stickers are set up permanently. This can’t be undone." />}
        </>
      )}
      {prior && !busy && <GlassTextButton label="Remove tag" destructive onPressed={() => save(null)} />}
    </View>
  );
}

type Proof = Awaited<ReturnType<typeof loadProof>>;
export function StravaPanel({
  draft,
  proof,
  load,
  change,
}: {
  draft: HabitDraft;
  proof: Proof;
  load: () => Promise<Proof>;
  change: () => void;
}) {
  const close = usePanelClose();
  const nav = useNavigation();
  const [status, setStatus] = useState(proof);
  const [selected, setSelected] = useState(draft.strava);
  const ready = status && !status.problem ? status : null;
  const allowed = ready && tierMeets(ready.tier, ready.minTier);
  async function reload() {
    setStatus(await load());
  }
  async function open() {
    close();
    await nav.open(allowed ? 'strava' : 'subscription');
    await load();
  }
  function save(types: string[]) {
    draft.strava = types;
    change();
    close();
  }
  return (
    <View style={{ padding: 16, gap: 10 }}>
      <GlassRow title="Strava" trailing={<GlassTextButton label="Cancel" onPressed={close} />} />
      {!ready ? (
        <GlassButton label="Try again" onPressed={reload} />
      ) : !allowed ? (
        <>
          <GlassFooter text="Strava needs Pro or Ultimate." />
          <GlassButton label="See Pro and Ultimate" onPressed={open} />
        </>
      ) : !ready.connected ? (
        <>
          <GlassFooter text="Connect to choose activities that count." />
          <GlassButton label="Connect Strava" onPressed={open} />
        </>
      ) : (
        <>
          <GlassFooter
            text={
              'Connected. Recorded activities count at any length. Manual Strava entries don’t.' +
              (draft.strava.length ? ' Removing Strava keeps your account connected.' : '')
            }
          />
          <ActivityList
            selected={selected}
            types={ready.types}
            change={types => setSelected(ready.types.filter(type => types.includes(type)))}
            retry={reload}
          />
          <GlassButton
            label={selected.length ? `Done · ${selected.length} selected` : 'Done'}
            onPressed={selected.length ? () => save(selected) : undefined}
          />
        </>
      )}
      {!!draft.strava.length && <GlassTextButton label="Remove Strava" destructive onPressed={() => save([])} />}
    </View>
  );
}
