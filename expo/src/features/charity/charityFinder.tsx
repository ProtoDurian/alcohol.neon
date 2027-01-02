import { type ReactNode, useEffect, useReducer, useState } from 'react';
import { ActivityIndicator, ScrollView, Text, View } from 'react-native';
import type { CharityPrincipalRes } from '../../api/zinc';
import { usePaper } from '../../theme';
import { ErrorCard, Glass, GlassPill, GlassRow, GlassSearchField, GlassSection, GlassTextButton } from '../../ui';
import { CharityCause, type CharitySearch, countryName } from './charitySearch';

type Props = {
  search: CharitySearch;
  onPick: (c: CharityPrincipalRes) => void;
  page?: boolean;
  trailing?: (c: CharityPrincipalRes) => ReactNode;
  note?: (c: CharityPrincipalRes) => string | null;
};
export function CharityFinder({ search: s, onPick, page = false, trailing, note }: Props) {
  const p = usePaper();
  const [, redraw] = useReducer(n => n + 1, 0);
  useEffect(() => s.subscribe(redraw), [s]);
  const [open, setOpen] = useState<'country' | 'cause' | null>(null);
  const [query, setQuery] = useState('');
  function toggle(f: 'country' | 'cause') {
    setQuery('');
    setOpen(open === f ? null : f);
  }
  const country = open === 'country';
  const failed = country ? s.countriesFailed : s.causesFailed;
  const filterProblem = country ? s.countriesError : s.causesError;
  const loading = country ? !s.countries : !s.causes;
  const options = [
    new CharityCause('', 'Any', null),
    ...(country ? (s.countries ?? []).map(code => new CharityCause(code, countryName(code), null)) : (s.causes ?? [])),
  ];
  const shown = options.filter(
    o => !o.key || `${o.parent ?? ''} ${o.label}`.toLowerCase().includes(query.trim().toLowerCase()),
  );
  const results = s.results;
  const rows = results?.map((c, i) => (
    <GlassRow
      key={c.id ?? i}
      title={c.name ?? 'Unnamed charity'}
      subtitle={[note?.(c), c.countries?.map(countryName).join(', ')].filter(Boolean).join(' · ')}
      trailing={trailing?.(c)}
      onTap={c.id ? () => onPick(c) : undefined}
    />
  ));
  return (
    <View style={{ gap: 10 }}>
      <GlassSearchField hint="Search charities" value={s.name} onChanged={v => s.setName(v)} />
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 6 }}>
        <GlassPill
          label={`Country: ${s.country ? countryName(s.country) : 'Any'}`}
          on={country || !!s.country}
          onTap={() => toggle('country')}
        />
        {s.causeRepository && (
          <GlassPill
            label={`Cause: ${s.cause ? (s.causes?.find(c => c.key === s.cause)?.label ?? s.cause) : 'Any'}`}
            on={open === 'cause' || !!s.cause}
            onTap={() => toggle('cause')}
          />
        )}
      </View>
      {open && (
        <Glass padding={10}>
          <GlassSearchField hint={country ? 'Search countries' : 'Search causes'} value={query} onChanged={setQuery} />
          {failed && filterProblem ? (
            <ErrorCard
              problem={filterProblem}
              screen="charity_finder"
              doing={country ? 'load countries' : 'load causes'}
              onRetry={() => (country ? s.loadCountries() : s.loadCauses())}
            />
          ) : (
            <ScrollView nestedScrollEnabled keyboardShouldPersistTaps="handled" style={{ maxHeight: 238 }}>
              {shown.map(o => (
                <GlassRow
                  key={o.key}
                  title={o.label}
                  subtitle={o.parent ?? undefined}
                  chevron={false}
                  value={o.key === (country ? s.country : s.cause) ? '✓' : undefined}
                  onTap={() => {
                    setOpen(null);
                    if (country) s.setCountry(o.key);
                    else s.setCause(o.key);
                  }}
                />
              ))}
              {loading && <ActivityIndicator color={p.accent} />}
            </ScrollView>
          )}
        </Glass>
      )}
      <View style={{ flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' }}>
        <Text style={{ color: p.ink, fontWeight: '600' }}>Results</Text>
        <GlassTextButton
          label="Clear all"
          onPressed={() => {
            setOpen(null);
            s.clearAll();
          }}
        />
      </View>
      {s.error && !s.busy ? (
        <ErrorCard
          problem={s.error}
          screen="charity_finder"
          doing="load charities"
          thing="charity"
          onRetry={() => s.search()}
        />
      ) : (
        <>
          {(s.busy || !results) && (
            <View style={{ flexDirection: 'row', gap: 10 }}>
              <ActivityIndicator color={p.accent} />
              <Text style={{ color: p.muted }}>Searching…</Text>
            </View>
          )}
          {results && (
            <View pointerEvents={s.busy ? 'none' : 'auto'} style={{ opacity: s.busy ? 0.45 : 1 }}>
              {s.more && results.length > 0 && (
                <Text style={{ color: p.muted, marginBottom: 12 }}>Showing 50. Add a name or filter.</Text>
              )}
              {!results.length ? (
                <View style={{ paddingVertical: 22, gap: 8 }}>
                  <Text style={{ textAlign: 'center', color: p.ink }}>No charities found.</Text>
                  <Text style={{ textAlign: 'center', color: p.muted }}>Try another name or clear filters.</Text>
                </View>
              ) : (
                <GlassSection>
                  {page ? (
                    rows
                  ) : (
                    <ScrollView nestedScrollEnabled style={{ maxHeight: 335 }} keyboardShouldPersistTaps="handled">
                      {rows}
                    </ScrollView>
                  )}
                </GlassSection>
              )}
            </View>
          )}
        </>
      )}
    </View>
  );
}
