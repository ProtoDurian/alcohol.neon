import type { CauseRepository, CharityRepository } from '../../data/contracts';

type Props = { repository: CharityRepository; causeRepository?: CauseRepository | null; selectedId?: string | null };
export function CharityBrowse(_props: Props & { selectionMode?: boolean }) {
  return null;
}
export function CharityPicker(props: Props) {
  return <CharityBrowse {...props} selectionMode />;
}
