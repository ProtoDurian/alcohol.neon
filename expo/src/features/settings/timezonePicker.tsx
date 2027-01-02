import { useState } from 'react';
import { Text, View } from 'react-native';
import { usePaper } from '../../theme';
import { GlassPage, GlassRow, GlassSearchField, GlassSection, useNavigation, useScreenParams } from '../../ui';
import { Icon } from '../profile/icons';
import { bundledTimezones, timezoneCity, timezoneGroups } from './timezoneList';

export { bundledTimezones, timezoneDiscoveryNotice } from './timezoneList';

/** Searchable IANA timezone list, grouped by region with the city as each row. Pops the chosen id. */
export function TimezonePicker() {
  const p = usePaper();
  const nav = useNavigation();
  const { timezones = bundledTimezones(), selected } = useScreenParams<{
    timezones?: string[];
    selected?: string | null;
  }>();
  const [query, setQuery] = useState('');
  const groups = timezoneGroups(timezones, query);
  return (
    <GlassPage title="Timezone">
      <View style={{ height: 4 }} />
      <GlassSearchField hint="Search cities" autofocus value={query} onChanged={setQuery} />
      {groups.length === 0 && (
        <Text style={{ paddingTop: 48, textAlign: 'center', color: p.muted }}>No timezones found</Text>
      )}
      {groups.map(([region, ids]) => (
        <GlassSection key={region} title={region.replaceAll('_', ' ')} dividerIndent={16}>
          {ids.map(id => (
            <GlassRow
              key={id}
              title={timezoneCity(id)}
              subtitle={id.split('/').slice(1, -1).join(', ').replaceAll('_', ' ') || undefined}
              chevron={false}
              trailing={id === selected ? <Icon name="check" color={p.accent} /> : undefined}
              onTap={() => nav.pop(id)}
            />
          ))}
        </GlassSection>
      ))}
    </GlassPage>
  );
}
