import { useCallback, useEffect, useState } from 'react';
import { useSession } from '../../session/hooks';
import { AppLoader, ErrorPage, GlassButton, GlassMessage, GlassPage, useNavigation, useScreenParams } from '../../ui';
import { completeTag } from './tapComplete';
export default function TapCompleteView() {
  const session = useSession();
  const nav = useNavigation();
  const { tagId } = useScreenParams<{ tagId: string }>();
  const [result, setResult] = useState<Awaited<ReturnType<typeof completeTag>>>();
  const run = useCallback(async () => {
    setResult(undefined);
    setResult(await completeTag(session, tagId));
  }, [session, tagId]);
  useEffect(() => {
    void run();
  }, [run]);
  return (
    <GlassPage title="NFC tag">
      {result && 'problem' in result ? (
        <ErrorPage
          problem={result.problem}
          screen="tap_complete"
          doing={result.name ? `tick ${result.name}` : 'check the tag'}
          thing="tag"
          onRetry={run}
        />
      ) : (
        <GlassMessage
          title={result?.title ?? 'Checking your tag…'}
          body={result?.body}
          visual={!result ? <AppLoader size={30} /> : undefined}
          actions={result ? <GlassButton label="Back to dashboard" onPressed={() => nav.pop()} /> : undefined}
        />
      )}
    </GlassPage>
  );
}
