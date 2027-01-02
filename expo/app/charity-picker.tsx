import { CharityBrowse, CharityPicker } from '../src/features/charity/charityPicker';
import { useSession } from '../src/session/hooks';
import { useScreenParams } from '../src/ui';
export default function Picker() {
  const session = useSession();
  const {
    repository = session.charities,
    causeRepository,
    selectedId,
    selectionMode,
  } = useScreenParams<{
    repository?: typeof session.charities;
    causeRepository?: typeof session.causes;
    selectedId?: string;
    selectionMode?: boolean;
  }>();
  const props = { repository, causeRepository, selectedId };
  return selectionMode === false ? <CharityBrowse {...props} selectionMode={false} /> : <CharityPicker {...props} />;
}
