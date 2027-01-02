import { useEffect, useState } from 'react';
import { View } from 'react-native';
import type { NfcTagResolutionRes } from '../../api/zinc';
import { AppConfig } from '../../config/appConfig';
import { ErrorWords } from '../../core/errorWords';
import { Problem } from '../../core/problem';
import { useSession } from '../../session/hooks';
import { usePaper } from '../../theme';
import {
  ErrorCard,
  ErrorPage,
  GlassBanner,
  GlassButton,
  GlassMessage,
  GlassPage,
  GlassRow,
  GlassSection,
  useNavigation,
  useSheets,
} from '../../ui';
import { Icon } from '../profile/icons';
import { NfcService } from './nfcService';

type Phase = 'idle' | 'scanning' | 'blank' | 'unusable' | 'notYours' | Problem | NfcTagResolutionRes;
const subtitles: Record<string, string> = {
  succeeded: 'Completed today ✅',
  skip: 'Skipped today',
  vacation: 'On vacation',
  frozen: 'Covered by a freeze today',
};
export default function TagInspectorView() {
  const p = usePaper();
  const session = useSession();
  const nav = useNavigation();
  const sheets = useSheets();
  const [phase, setPhase] = useState<Phase>('idle');
  const [acting, setActing] = useState(false);
  const [tagId, setTagId] = useState<string>();
  const [error, setError] = useState<Problem>();
  const uid = session.userId;
  const resolution = typeof phase === 'object' && !(phase instanceof Problem) ? phase : null;
  const today = resolution?.todayExecution;
  useEffect(
    () => () => {
      void NfcService.cancel();
    },
    [],
  );
  async function scan() {
    setPhase('scanning');
    setError(undefined);
    const result = await new NfcService().scan({ base: AppConfig.current.nfcTagBaseUrl });
    if (!result.ok)
      return setPhase(
        result.problem.data?.reason === 'cancelled' || ErrorWords.of(result.problem).silent ? 'idle' : result.problem,
      );
    if (result.value.kind !== 'lazytax') return setPhase(result.value.kind === 'unusable' ? 'unusable' : 'blank');
    if (!uid) return setPhase(Problem.local('Scan failed', { type: 'neon:nfc' }));
    setTagId(result.value.tagId);
    const resolved = await session.nfcTags.resolve(uid, result.value.tagId);
    setPhase(resolved.ok ? resolved.value : resolved.problem.status === 404 ? 'notYours' : resolved.problem);
  }
  async function unlink() {
    if (!tagId || !uid || acting) return;
    const ok = await sheets.showGlassConfirm({
      title: 'Unlink this tag?',
      message: `Tapping it will no longer complete "${resolution?.habitVersion.task ?? 'this habit'}". You can link it to any habit afterwards.`,
      confirmLabel: 'Unlink',
    });
    if (!ok) return;
    setActing(true);
    setError(undefined);
    const result = await session.nfcTags.unlink(uid, tagId);
    let unlinked = result.ok;
    if (!result.ok && (result.problem.noAnswer || result.problem.status >= 500)) {
      const check = await session.nfcTags.resolve(uid, tagId);
      unlinked = !check.ok && check.problem.status === 404;
    }
    setActing(false);
    if (unlinked) {
      sheets.showGlassToast('Tag unlinked. It can be reused.');
      setPhase('notYours');
    } else if (!result.ok) setError(result.problem);
  }
  async function complete() {
    if (!uid || !tagId) return;
    await nav.open('tap-complete', { tagId });
    const result = await session.nfcTags.resolve(uid, tagId);
    if (result.ok) setPhase(result.value);
  }
  const scanning = phase === 'scanning';
  return (
    <GlassPage
      title="NFC tags"
      dock={
        <GlassButton
          label={scanning ? 'Scanning…' : phase === 'idle' ? 'Scan a tag' : 'Scan another tag'}
          busy={scanning}
          secondary={!!resolution && !today}
          onPressed={scanning || acting ? undefined : scan}
        />
      }
    >
      {error && (
        <ErrorCard
          problem={error}
          screen="tag_inspector"
          doing="unlink the tag"
          thing="tag"
          onRetry={unlink}
          onDismiss={() => setError(undefined)}
        />
      )}
      {(phase === 'idle' || scanning) && (
        <View style={{ marginTop: 16 }}>
          <GlassMessage
            tint={p.accent}
            icon={<Icon name="nfc" color={p.accent} size={36} />}
            title={scanning ? 'Hold your phone near the tag' : 'What does this tag do?'}
            body="Scan a tag to see which habit it completes. Scanning here never completes the habit."
          />
        </View>
      )}
      {resolution && (
        <>
          <GlassSection
            title="This tag completes"
            footer={'To point this tag at a different habit, open that habit and choose "Link NFC tag".'}
          >
            <GlassRow
              title={resolution.habitVersion.task ?? 'Habit'}
              subtitle={today ? (subtitles[today.status ?? ''] ?? `Today: ${today.status}`) : 'Not completed today yet'}
            />
          </GlassSection>
          <GlassSection dividerIndent={16}>
            {!today && <GlassRow title="Complete now" accent centered onTap={complete} />}
            <GlassRow title="Unlink tag" destructive centered onTap={acting ? undefined : unlink} />
          </GlassSection>
        </>
      )}
      {phase === 'notYours' && (
        <GlassBanner
          title="Not linked to your habits"
          body={
            'This tag is either unclaimed or belongs to another account. To use it, open a habit and choose "Link NFC tag".'
          }
        />
      )}
      {phase === 'blank' && (
        <GlassBanner
          title="Unlinked tag"
          body={'This tag is empty. Open a habit and choose "Link NFC tag" to set it up.'}
        />
      )}
      {phase === 'unusable' && (
        <GlassBanner
          title="Can't use this tag"
          body="It's locked by another app or not NFC-writable. Use a blank NTAG sticker instead."
          error
        />
      )}
      {phase instanceof Problem && (
        <ErrorPage
          problem={phase}
          screen="tag_inspector"
          doing="check the tag"
          thing="tag"
          onRetry={scan}
          actions={{ scan }}
        />
      )}
    </GlassPage>
  );
}
