import { CharityBrowse } from '../src/features/charity/charityPicker';
import { useSession } from '../src/session/hooks';
import { useScreenParams } from '../src/ui';
export default function Finder() {
  const session = useSession();
  const {
    repository = session.charities,
    causeRepository = session.causes,
    selectedId,
    selectionMode = false,
  } = useScreenParams<{
    repository?: typeof session.charities;
    causeRepository?: typeof session.causes;
    selectedId?: string;
    selectionMode?: boolean;
  }>();
  return (
    <CharityBrowse
      repository={repository}
      causeRepository={causeRepository}
      selectedId={selectedId}
      selectionMode={selectionMode}
    />
  );
}
