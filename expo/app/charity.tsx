import { CharityDetailView } from '../src/features/charity/charityDetailView';
import { useSession } from '../src/session/hooks';
import { useScreenParams } from '../src/ui';
export default function Charity() {
  const session = useSession();
  const {
    repository = session.charities,
    charityId,
    choosable,
  } = useScreenParams<{ repository?: typeof session.charities; charityId: string; choosable?: boolean }>();
  return charityId ? <CharityDetailView repository={repository} charityId={charityId} choosable={choosable} /> : null;
}
