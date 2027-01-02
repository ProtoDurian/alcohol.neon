import { useState } from 'react';
import { TextInput, View } from 'react-native';
import type { CharityPrincipalRes } from '../../api/zinc';
import { usePaper } from '../../theme';
import { GlassButton, GlassFooter, GlassPill, GlassRow, GlassTextButton } from '../../ui';
import { CharityFinder } from '../charity/charityFinder';
import type { CharitySearch } from '../charity/charitySearch';
import { centsOf, type HabitDraft, maxStakeCents } from './habitDraft';
import { usePanelClose } from './PanelHost';

export function CharityPanel({
  draft,
  last,
  search,
  change,
}: {
  draft: HabitDraft;
  last?: CharityPrincipalRes;
  search: CharitySearch;
  change: () => void;
}) {
  const p = usePaper();
  const close = usePanelClose();
  const [charity, setCharity] = useState<CharityPrincipalRes | undefined>(
    draft.charityId ? { id: draft.charityId, name: draft.charityName } : last,
  );
  const [finding, setFinding] = useState(!charity);
  const [cents, setCents] = useState(draft.stakeCents);
  const [text, setText] = useState(cents ? String(cents / 100) : '');
  const [error, setError] = useState(false);
  function type(value: string) {
    const amount = value ? centsOf(value) : 0;
    if (amount === null || amount > maxStakeCents) return setError(true);
    setText(value);
    setCents(amount);
    setError(false);
  }
  function save(amount: number) {
    draft.stakeCents = amount;
    draft.charityId = amount ? (charity?.id ?? null) : null;
    draft.charityName = amount ? (charity?.name ?? null) : null;
    change();
    close();
  }
  return (
    <View style={{ padding: 16, gap: 12 }}>
      <GlassRow
        title={finding ? 'Find a charity' : 'Charity'}
        trailing={
          <GlassTextButton
            label="Cancel"
            scale={0.97}
            onPressed={() => (finding && charity ? setFinding(false) : close())}
          />
        }
      />
      {finding ? (
        <CharityFinder
          search={search}
          onPick={picked => {
            setCharity(picked);
            setFinding(false);
          }}
        />
      ) : (
        <>
          <GlassRow
            title={charity?.name ?? 'Your charity'}
            subtitle={charity?.id === last?.id ? 'Last one you used' : undefined}
            trailing={<GlassTextButton label="Change charity" scale={0.97} onPressed={() => setFinding(true)} />}
          />
          <GlassFooter text="Donation per miss in US dollars" />
          <View style={{ flexDirection: 'row', gap: 8 }}>
            {[1, 5, 10, 20].map(value => (
              <GlassPill key={value} label={`$${value}`} on={cents === value * 100} onTap={() => type(String(value))} />
            ))}
          </View>
          <TextInput
            accessibilityLabel="Amount in US dollars"
            keyboardType="decimal-pad"
            placeholder="Other amount"
            placeholderTextColor={p.muted}
            value={text}
            onChangeText={type}
            style={{ color: p.ink, fontSize: 18, minHeight: 48 }}
          />
          <GlassFooter
            text={error ? 'Use up to US$10,000 and 2 decimal places.' : 'US$0.01 to US$10,000. Up to 2 decimal places.'}
          />
          <GlassButton label="Done" onPressed={cents && charity?.id ? () => save(cents) : undefined} />
        </>
      )}
      {draft.staked && <GlassTextButton label="Remove charity" scale={0.97} destructive onPressed={() => save(0)} />}
    </View>
  );
}
