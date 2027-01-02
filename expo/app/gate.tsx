import { SafeAreaView } from 'react-native-safe-area-context';
import { ErrorWords } from '../src/core/errorWords';
import { Problem } from '../src/core/problem';
import { useFeatures, useSession } from '../src/session/hooks';
import { AmbientBackdrop, ErrorPage, GlassLoadingScreen, GlassTextButton } from '../src/ui';
import { useLogin } from '../src/ui/login';
import { SignInView } from '../src/ui/SignInView';

export default function Gate() {
  const { state, auth, cheering } = useLogin();
  const { stakes } = useFeatures();
  const session = useSession();
  if (state.status === 'loading') return <GlassLoadingScreen launch />;
  if (state.status !== 'signedIn' || cheering) return <SignInView stakes={stakes} />;
  if (session.phase !== 'error') return <GlassLoadingScreen launch />;
  const problem = session.error ?? Problem.local('Session bootstrap failed', { type: 'neon:bootstrap' });
  const signOut = () => void auth.signOut();
  return (
    <AmbientBackdrop>
      <SafeAreaView style={{ flex: 1 }}>
        <ErrorPage
          problem={problem}
          screen="app_start"
          doing="open LazyTax"
          onRetry={() => void session.bootstrap()}
          actions={{ signIn: signOut }}
        />
        {ErrorWords.of(problem).scenario !== 'signedOut' && (
          <GlassTextButton label="Sign out" muted onPressed={signOut} />
        )}
      </SafeAreaView>
    </AmbientBackdrop>
  );
}
