import { useState } from 'react';
import { Keyboard, ScrollView, Text, View } from 'react-native';
import { usePaper } from '../../theme';
import {
  GlassButton,
  GlassPage,
  GlassRow,
  GlassSearchField,
  GlassSwitch,
  GlassTextButton,
  HabitArt,
  sportArt,
  useNavigation,
  useScreenParams,
} from '../../ui';
import { activityFamily, activityLabel, activityMatches } from './activities';

export function ActivityList({
  types,
  selected,
  change,
  retry,
  done,
}: {
  types: string[];
  selected: string[];
  change: (types: string[]) => void;
  retry?: () => void;
  done?: () => void;
}) {
  const p = usePaper();
  const [search, setSearch] = useState('');
  const [review, setReview] = useState(false);
  const rows = types.filter(type => (review ? selected.includes(type) : activityMatches(type, search)));
  function toggle(type: string) {
    change(selected.includes(type) ? selected.filter(t => t !== type) : [...selected, type]);
  }
  return (
    <View style={{ gap: 8 }}>
      <GlassSearchField
        hint="Search activities"
        value={search}
        onChanged={text => {
          setSearch(text);
          setReview(false);
        }}
      />
      <View style={{ flexDirection: 'row', justifyContent: 'space-between' }}>
        <GlassTextButton
          label={review ? 'All activities' : `${selected.length} selected`}
          onPressed={() => setReview(!review)}
        />
        <GlassTextButton label={done ? 'Done' : 'Hide keys'} onPressed={done ?? Keyboard.dismiss} />
      </View>
      {!types.length ? (
        <>
          <Text style={{ color: p.ink }}>Couldn’t load activities.</Text>
          {retry && <GlassTextButton label="Retry" onPressed={retry} />}
        </>
      ) : !rows.length ? (
        <>
          <Text style={{ color: p.ink }}>{review ? 'Nothing selected.' : `No activities match “${search}”.`}</Text>
          <GlassTextButton
            label={review ? 'All activities' : 'Clear search'}
            onPressed={() => {
              setSearch('');
              setReview(false);
            }}
          />
        </>
      ) : (
        <ScrollView style={{ maxHeight: 335 }} nestedScrollEnabled keyboardShouldPersistTaps="handled">
          {rows.map(type => {
            const asset = sportArt(activityFamily(type) ?? '');
            return (
              <GlassRow
                key={type}
                title={activityLabel(type)}
                leading={asset ? <HabitArt asset={asset} size={40} /> : undefined}
                trailing={<GlassSwitch value={selected.includes(type)} onChanged={() => toggle(type)} />}
                onTap={() => toggle(type)}
              />
            );
          })}
        </ScrollView>
      )}
    </View>
  );
}
export default function ActivityChooser() {
  const nav = useNavigation();
  const {
    types = [],
    selected: initial = [],
    retry,
  } = useScreenParams<{ types: string[]; selected: string[]; retry?: () => void }>();
  const [selected, setSelected] = useState(initial);
  return (
    <GlassPage
      title="Activities that count"
      modal
      dock={
        <GlassButton
          label="Use Strava"
          onPressed={selected.length ? () => nav.pop(types.filter(type => selected.includes(type))) : undefined}
        />
      }
    >
      <GlassTextButton label="Cancel" onPressed={() => nav.pop()} />
      <ActivityList types={types} selected={selected} change={setSelected} retry={retry} />
    </GlassPage>
  );
}
