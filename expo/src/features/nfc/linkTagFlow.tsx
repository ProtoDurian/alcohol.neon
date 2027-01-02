import type { Problem } from '../../core/problem';
import { useSession } from '../../session/hooks';
import { usePaper } from '../../theme';
import { ErrorCard, GlassButton, GlassMessage, LoadingRing, useSheets } from '../../ui';
import { cancelScan, scanTag } from './nfcService';

export function useLinkTag() {
  const session = useSession();
  const sheets = useSheets();
  const p = usePaper();
  return async function runLinkTagFlow({
    habitId,
    habitName,
  }: {
    habitId: string;
    habitName: string;
  }): Promise<boolean> {
    const uid = session.userId;
    if (!uid) {
      sheets.showGlassToast('Sign in again to link a tag.');
      return false;
    }
    async function scan(overwrite: boolean) {
      const sheet = sheets.showGlassSheet(
        <GlassMessage
          title={`Link a tag to "${habitName}"`}
          body="Hold your phone near the NFC tag…"
          actions={
            <>
              <LoadingRing size={22} stroke={2.5} color={p.accent} />
              <GlassButton label="Cancel" secondary onPressed={cancelScan} />
            </>
          }
        />,
        { dismissible: false },
      );
      const result = await scanTag(true, overwrite);
      sheets.close();
      await sheet;
      return result;
    }
    function ask(problem: Problem, doing: string) {
      return sheets.showGlassSheet<string>(
        <ErrorCard
          problem={problem}
          screen="link_tag"
          thing="tag"
          doing={doing}
          onRetry={() => sheets.close('retry')}
          actions={{ chooseAnother: () => sheets.close('another') }}
          onDismiss={() => sheets.close()}
        />,
      );
    }
    let result = await scan(false);
    if (result.ok && result.value.kind === 'foreignWritable') {
      const confirmed = await sheets.showGlassConfirm({
        title: 'Tag has other data',
        message: 'This tag already contains something else. Overwrite it? This erases the old content permanently.',
        confirmLabel: 'Overwrite',
      });
      if (!confirmed) return false;
      result = await scan(true);
    }
    if (!result.ok) {
      sheets.showErrorToast({ problem: result.problem, screen: 'link_tag', doing: 'read the tag' });
      return false;
    }
    const tag = result.value;
    if (tag.kind !== 'lazytax') {
      sheets.showToast(
        tag.kind === 'unusable'
          ? "This tag can't be used. It's locked by another app. Use a blank NFC sticker instead."
          : 'Could not prepare the tag. Try again.',
        { scenario: 'device' },
      );
      return false;
    }
    while (!tag.provisioned) {
      const resolved = await session.nfcTags.resolve(uid, tag.tagId);
      if (!resolved.ok) {
        if (resolved.problem.status === 404) break;
        if ((await ask(resolved.problem, 'check the tag')) !== 'retry') return false;
        continue;
      }
      if (resolved.value.tag.habitId === habitId) {
        sheets.showGlassToast(`This tag already completes "${habitName}".`);
        return true;
      }
      const relink = await sheets.showGlassConfirm({
        title: 'Tag already linked',
        destructive: false,
        message: `This tag currently completes "${resolved.value.habitVersion.task ?? 'another habit'}". Re-link it to "${habitName}" instead?`,
        confirmLabel: 'Re-link',
      });
      if (!relink) return false;
      break;
    }
    while (true) {
      const linked = await session.nfcTags.link(uid, tag.tagId, habitId);
      if (linked.ok) {
        sheets.showGlassToast(`✅ Tag linked to "${habitName}". Tap it any day to complete.`);
        return true;
      }
      const action = await ask(linked.problem, 'link the tag');
      if (action === 'another') return runLinkTagFlow({ habitId, habitName });
      if (action !== 'retry') return false;
    }
  };
}
