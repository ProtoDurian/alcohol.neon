import { useEffect, useMemo } from 'react';
import { Text } from 'react-native';
import type { CharityPrincipalRes } from '../../api/zinc';
import type { CauseRepository, CharityRepository } from '../../data/contracts';
import { usePaper } from '../../theme';
import { GlassIconButton, GlassPage, useNavigation } from '../../ui';
import { CharityFinder } from './charityFinder';
import { CharitySearch } from './charitySearch';

type Props = { repository: CharityRepository; causeRepository?: CauseRepository | null; selectedId?: string | null };
export function CharityBrowse({
  repository,
  causeRepository,
  selectedId,
  selectionMode = true,
}: Props & { selectionMode?: boolean }) {
  const nav = useNavigation(),
    p = usePaper();
  const search = useMemo(
    () => new CharitySearch({ charities: repository, causeRepository, savedId: selectedId }),
    [repository, causeRepository, selectedId],
  );
  useEffect(() => {
    search.start();
    return () => search.dispose();
  }, [search]);
  async function detail(c: CharityPrincipalRes) {
    if (!c.id) return;
    const chosen = await nav.open<boolean>('charity', { repository, charityId: c.id, choosable: selectionMode });
    if (chosen) nav.pop(c);
  }
  return (
    <GlassPage title={selectionMode ? 'Find a charity' : 'Charities'}>
      <CharityFinder
        search={search}
        page
        onPick={c => (selectionMode ? nav.pop(c) : detail(c))}
        note={c => (c.id && c.id === selectedId ? 'Selected' : null)}
        trailing={
          selectionMode
            ? c =>
                c.id ? (
                  <GlassIconButton
                    label={`About ${c.name ?? 'this charity'}`}
                    icon={<Text style={{ color: p.muted, fontSize: 20 }}>ⓘ</Text>}
                    onTap={() => detail(c)}
                  />
                ) : null
            : undefined
        }
      />
    </GlassPage>
  );
}
export function CharityPicker(props: Props) {
  return <CharityBrowse {...props} selectionMode />;
}
