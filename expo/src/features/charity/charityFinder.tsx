import { type ReactNode, useEffect, useReducer, useState } from 'react';
import { Pressable, ScrollView, Text, TextInput, View } from 'react-native';
import Animated, { Easing, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import Svg, { Circle, Path } from 'react-native-svg';
import type { CharityPrincipalRes } from '../../api/zinc';
import { glassMotion, usePaper } from '../../theme';
import { ErrorCard, LoadingRing, usePressScale, useReducedMotion } from '../../ui';
import { CharityCause, type CharitySearch, countryName } from './charitySearch';

function SearchField({ hint, value, onChanged }: { hint: string; value: string; onChanged: (value: string) => void }) {
  const p = usePaper();
  const [focused, setFocused] = useState(false);
  return (
    <View
      style={{
        flexDirection: 'row',
        alignItems: 'center',
        minHeight: 48,
        paddingLeft: 11,
        gap: 8,
        borderRadius: 16,
        backgroundColor: p.glass,
        borderWidth: focused ? 2 : 1,
        borderColor: focused ? p.accent : p.separator,
      }}
    >
      <Svg width={20} height={20} stroke={p.muted} strokeWidth={2}>
        <Circle cx={8} cy={8} r={6} fill="none" />
        <Path d="M12 12L18 18" strokeLinecap="round" />
      </Svg>
      <TextInput
        accessibilityLabel={hint}
        placeholder={hint}
        placeholderTextColor={p.flowMuted}
        value={value}
        onChangeText={onChanged}
        returnKeyType="search"
        style={{ flex: 1, fontSize: 16, color: p.ink, paddingVertical: 13, lineHeight: 22 }}
        onFocus={() => setFocused(true)}
        onBlur={() => setFocused(false)}
      />
      {!!value && (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Clear search"
          onPress={() => onChanged('')}
          style={{ width: 48, height: 48, alignItems: 'center', justifyContent: 'center' }}
        >
          <Svg width={20} height={20}>
            <Path d="M4 4L16 16M4 16L16 4" strokeWidth={2} stroke={p.ink} strokeLinecap="round" />
          </Svg>
        </Pressable>
      )}
    </View>
  );
}

function FilterChip({ label, open, on, onTap }: { label: string; open: boolean; on: boolean; onTap: () => void }) {
  const p = usePaper();
  const color = open || on ? p.accent : p.ink;
  const { motion, ...handlers } = usePressScale(0.96);
  return (
    <Pressable accessibilityRole="button" accessibilityState={{ expanded: open }} onPress={onTap} {...handlers}>
      <Animated.View
        style={[
          {
            flexDirection: 'row',
            alignItems: 'center',
            minHeight: 48,
            paddingHorizontal: 11,
            paddingVertical: 8,
            borderRadius: 16,
            borderColor: open || on ? p.accent : p.edge,
            backgroundColor: p.glass,
            borderWidth: open || on ? 1.5 : 1,
            gap: 5,
          },
          motion,
        ]}
      >
        <Text style={{ color, fontSize: 14, lineHeight: 20, fontWeight: '600', flexShrink: 1 }}>{label}</Text>
        <Svg width={16} height={16}>
          <Path
            d={open ? 'M4 10L8 6L12 10' : 'M4 6L8 10L12 6'}
            stroke={color}
            strokeWidth={2}
            fill="none"
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        </Svg>
      </Animated.View>
    </Pressable>
  );
}

// The last answer stays, dimmed and locked, until the new one comes.
function Results({ busy, children }: { busy: boolean; children: ReactNode }) {
  const still = useReducedMotion();
  const level = useSharedValue(busy ? 0.45 : 1);
  useEffect(() => {
    level.value = withTiming(busy ? 0.45 : 1, { duration: still ? 0 : glassMotion.fast, easing: Easing.linear });
  }, [busy, level, still]);
  const style = useAnimatedStyle(() => ({ opacity: level.value }));
  return (
    <Animated.View pointerEvents={busy ? 'none' : 'auto'} style={style}>
      {children}
    </Animated.View>
  );
}

function Item({
  title,
  subtitle,
  selected,
  trailing,
  onTap,
  twoLines,
  first,
}: {
  title: string;
  subtitle?: string;
  selected?: boolean;
  trailing?: ReactNode;
  onTap?: () => void;
  twoLines?: boolean;
  first: boolean;
}) {
  const p = usePaper();
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={subtitle ? `${title}, ${subtitle}` : title}
      accessibilityState={{ selected }}
      onPress={onTap}
      style={{
        flexDirection: 'row',
        alignItems: 'center',
        minHeight: 58,
        paddingHorizontal: 12,
        paddingVertical: 10,
        gap: 10,
        borderTopWidth: first ? 0 : 0.5,
        borderColor: p.separator,
      }}
    >
      <View style={{ flex: 1 }}>
        <Text
          numberOfLines={twoLines ? 2 : undefined}
          style={{
            fontWeight: twoLines ? '600' : '500',
            fontSize: twoLines ? 16 : 14,
            lineHeight: twoLines ? 21 : undefined,
            color: p.ink,
          }}
        >
          {title}
        </Text>
        {!!subtitle && (
          <Text style={{ fontSize: 13, lineHeight: 18, marginTop: 3, color: p.flowMuted }}>{subtitle}</Text>
        )}
      </View>
      {trailing ??
        ((selected || twoLines) && (
          <Svg width={20} height={20}>
            <Path
              d={selected ? 'M3 10L8 15L17 5' : 'M8 5L13 10L8 15'}
              fill="none"
              stroke={p.muted}
              strokeWidth={2}
              strokeLinecap="round"
              strokeLinejoin="round"
            />
          </Svg>
        ))}
    </Pressable>
  );
}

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
  const box = {
    borderRadius: 22,
    borderWidth: 0.5,
    borderColor: p.edge,
    backgroundColor: p.fill,
    overflow: 'hidden' as const,
  };
  const rows = results?.map((c, i) => (
    <Item
      key={c.id ?? i}
      first={i === 0}
      twoLines
      title={c.name ?? 'Unnamed charity'}
      subtitle={[note?.(c), c.countries?.map(countryName).join(', ')].filter(Boolean).join(' · ')}
      trailing={trailing?.(c)}
      onTap={c.id ? () => onPick(c) : undefined}
    />
  ));
  return (
    <View>
      <SearchField hint="Search charities" value={s.name} onChanged={v => s.setName(v)} />
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 6, marginTop: 10 }}>
        <FilterChip
          label={`Country: ${s.country ? countryName(s.country) : 'Any'}`}
          open={country}
          on={!!s.country}
          onTap={() => toggle('country')}
        />
        {s.causeRepository && (
          <FilterChip
            label={`Cause: ${s.cause ? (s.causes?.find(c => c.key === s.cause)?.label ?? s.cause) : 'Any'}`}
            open={open === 'cause'}
            on={!!s.cause}
            onTap={() => toggle('cause')}
          />
        )}
      </View>
      {open && (
        <View style={{ ...box, padding: 10, marginTop: 10 }}>
          <SearchField hint={country ? 'Search countries' : 'Search causes'} value={query} onChanged={setQuery} />
          {failed && filterProblem ? (
            <ErrorCard
              problem={filterProblem}
              screen="charity_finder"
              doing={country ? 'load countries' : 'load causes'}
              onRetry={() => (country ? s.loadCountries() : s.loadCauses())}
            />
          ) : (
            <ScrollView nestedScrollEnabled keyboardShouldPersistTaps="handled" style={{ maxHeight: 238 }}>
              {shown.map((o, i) => (
                <Item
                  key={o.key}
                  title={o.label}
                  subtitle={o.parent ?? undefined}
                  first={i === 0}
                  selected={o.key === (country ? s.country : s.cause)}
                  onTap={() => {
                    setOpen(null);
                    if (country) s.setCountry(o.key);
                    else s.setCause(o.key);
                  }}
                />
              ))}
              {loading && <LoadingRing size={20} stroke={2.4} color={p.muted} />}
            </ScrollView>
          )}
        </View>
      )}
      <View style={{ flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', marginTop: 4 }}>
        <Text style={{ color: p.ink, fontWeight: '600' }}>Results</Text>
        <Pressable
          accessibilityRole="button"
          style={{ minHeight: 48, justifyContent: 'center' }}
          onPress={() => {
            setOpen(null);
            s.clearAll();
          }}
        >
          <Text style={{ color: p.accent, fontWeight: '700', textDecorationLine: 'underline' }}>Clear all</Text>
        </Pressable>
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
              <LoadingRing size={20} stroke={2.5} color={p.accent} track={p.edge} />
              <Text style={{ color: p.muted }}>Searching…</Text>
            </View>
          )}
          {results && (
            <Results busy={s.busy}>
              {s.more && results.length > 0 && (
                <Text style={{ color: p.muted, marginBottom: 12 }}>Showing 50. Add a name or filter.</Text>
              )}
              {!results.length ? (
                <View style={{ paddingVertical: 22, gap: 8 }}>
                  <Text style={{ textAlign: 'center', color: p.ink }}>No charities found.</Text>
                  <Text style={{ textAlign: 'center', color: p.muted }}>Try another name or clear filters.</Text>
                </View>
              ) : (
                <View style={box}>
                  {page ? (
                    rows
                  ) : (
                    <ScrollView nestedScrollEnabled style={{ maxHeight: 335 }} keyboardShouldPersistTaps="handled">
                      {rows}
                    </ScrollView>
                  )}
                </View>
              )}
            </Results>
          )}
        </>
      )}
    </View>
  );
}
